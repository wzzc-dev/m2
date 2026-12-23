/*
 * Minimal heap-object runtime for the frontend's Array[Int] / String subset.
 *
 * The object layout mirrors `moonbit-native-runtime` (Apache-2.0,
 * include/moonbit.h): an 8-byte header precedes the payload.
 *
 *   struct moonbit_object { int32_t rc; uint32_t meta; };
 *
 * `rc` low bits: bits 0..1 are the block kind (0 = REGULAR struct/enum,
 * 1 = VAL_ARRAY, 2 = REF_ARRAY, 3 = closure environment), bits 2..3
 * are reserved for cycle-collection bookkeeping (unused by the
 * counting collector below), bit 4 is the in-root flag, bits 5..31
 * are the reference count (count << 5). `meta` is the element length
 * for arrays; for REGULAR objects it encodes `(layout_id << 8) | tag`,
 * where the layout id selects a child-offset entry registered by the
 * frontend-generated `mb_register_layouts()` and the low byte is the
 * enum variant tag (0 for structs). For closure environments `meta`
 * encodes just the layout id (the child-offset table of counted
 * captures, registered with the same call plus a per-layout drop
 * helper via `mb_register_layout_drop`).
 *
 * Single-threaded: every global below (`mb_live_objects`,
 * `mb_cycle`, `mb_hash_table`, `mb_layouts`, `mb_collecting`) is
 * unsynchronized. Callers must not invoke any runtime entry point
 * concurrently; a future multi-threaded port needs a global lock
 * around incref/decref/collection and the handler stack.
 *
 * Reference counting (see frontend/object-model-design.md): the
 * frontend emits `mb_incref` / `mb_decref` at ownership-transfer
 * points. `mb_decref` to zero frees the object; REF_ARRAY objects
 * first decref each element recursively, so nested reference arrays
 * are released tree-wise. Pure reference cycles are reclaimed by a
 * trial-deletion collector (see the "Cycle collection" section at
 * the end of this file): a decref that leaves a cycle-capable object
 * shared records it as a possible root, and `mb_collect_cycles()`
 * counts internal edges of the candidate subgraph and frees the
 * nodes whose reference count is fully explained by internal edges.
 * Collection runs when the possible-root buffer grows past the
 * threshold at allocation safe points and via `mb_flush_cycles()`.
 * Closure environments are headed kind-3 objects whose counted
 * captures are dropped by a per-layout generated helper
 * (`mb_drop_closure_env`), so a discarded closure frees its
 * environment and every captured reference. Handler frames stay
 * `mb_alloc_raw` blocks (they hold only pointers, no counted
 * children); the frame's closure reference is owned by the frame and
 * released with `mb_drop_closure_env` when the handler scope ends.
 * No bounds checking.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <math.h>
#include <errno.h>
#include <unistd.h>

struct moonbit_object {
  int32_t rc;
  uint32_t meta;
};

#define MB_RC_COUNT_SHIFT 5
#define MB_BLOCK_KIND_REGULAR 0
#define MB_BLOCK_KIND_VAL_ARRAY 1
#define MB_BLOCK_KIND_REF_ARRAY 2
#define MB_BLOCK_KIND_CLOSURE 3
/* REGULAR payloads are structs and enums. Their counted children
 * are described by layout entries (see the cycle-collection
 * section); the drop path for them lives in the frontend-generated
 * `mb_drop_<Type>` helpers, not here. */

/* Headed-object balance: increments in `mb_alloc_with_kind`,
 * decrements when a `mb_decref` drops an object to zero. Raw
 * `mb_alloc_raw` blocks (handler frames only, after the closure
 * environment change) have no header and are not counted. Used by
 * the acceptance driver to verify that local bindings are actually
 * released. */
static int64_t mb_live_objects = 0;

#if defined(__aarch64__)
int64_t mb_live_count(void) __asm__("_mb_live_count");
#endif
int64_t mb_live_count(void) {
  return mb_live_objects;
}

/* Cycle-collection state. `mb_possible_root` records every
 * cycle-capable object whose reference count stays above one after a
 * decref; `mb_collect_cycles` consumes the buffer at safe points
 * (allocation entry and `mb_flush_cycles`). Declared here so the
 * allocation helpers below can poll the threshold. */
static void mb_possible_root(void *payload);
static void mb_unlink_root(void *payload);
static void mb_collect_cycles(void);
static int mb_cycle_collection_threshold(void);
static int mb_collecting = 0;
struct mb_hash_entry {
  struct moonbit_object *header;
  int32_t internal;
  int32_t remaining;
  int processed;
};
static struct mb_hash_entry *mb_hash_find(struct moonbit_object *header);

static struct moonbit_object *mb_alloc_with_kind(size_t payload_size,
                                                 int32_t len, int32_t kind) {
  if (mb_cycle_collection_threshold()) {
    mb_collect_cycles();
  }
  struct moonbit_object *header =
      (struct moonbit_object *)malloc(sizeof(struct moonbit_object) +
                                      payload_size);
  if (header == NULL) {
    abort();
  }
  header->rc = (1 << MB_RC_COUNT_SHIFT) | kind;
  header->meta = (uint32_t)len;
  mb_live_objects++;
  return header;
}

static struct moonbit_object *mb_alloc(size_t payload_size, int32_t len) {
  return mb_alloc_with_kind(payload_size, len, MB_BLOCK_KIND_VAL_ARRAY);
}

static void mb_drop_object(struct moonbit_object *header);

/* A child reachable from a cycle-capable object counts as
 * cycle-capable itself: a REF_ARRAY or a REGULAR struct/enum with a
 * registered layout. VAL_ARRAY objects (Int/Bool/String payloads)
 * hold no children, so their edges are never internal to a cycle
 * and they are excluded from the collector's bookkeeping. A
 * REGULAR object with `meta == 0` has no counted fields and is
 * never a cycle member. */
static int mb_is_cycle_capable(struct moonbit_object *header) {
  uint32_t kind = (uint32_t)header->rc & 3u;
  if (kind == MB_BLOCK_KIND_REF_ARRAY || kind == MB_BLOCK_KIND_CLOSURE) {
    return 1;
  }
  if (kind == MB_BLOCK_KIND_REGULAR) {
    return header->meta != 0;
  }
  return 0;
}

void mb_incref(void *payload) {
  if (payload == NULL) {
    return;
  }
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (header->rc < 0) {
    return; /* static / immortal sentinel */
  }
  header->rc += 1 << MB_RC_COUNT_SHIFT;
  /* A new external reference revives a candidate: drop any pending
   * root entry so the next collection does not mistake it for
   * garbage. The stale buffer entry, if any, is discarded by the
   * collection's capability check. */
  if (mb_is_cycle_capable(header)) {
    header->rc &= ~(1 << 4);
  }
}

void mb_decref(void *payload) {
  if (payload == NULL) {
    return;
  }
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (header->rc < 0) {
    return; /* static / immortal sentinel */
  }
  header->rc -= 1 << MB_RC_COUNT_SHIFT;
  if ((header->rc >> MB_RC_COUNT_SHIFT) == 0) {
    if (mb_collecting && mb_hash_find(header)->header == header) {
      return;
    }
    if ((header->rc & 3) == MB_BLOCK_KIND_CLOSURE) {
      /* Captured references must be released through the generated
       * per-layout helper; `mb_drop_object` does not know the
       * environment's capture layout. The helper's rc guard drops
       * fields only when the count is exactly 1, so restore the
       * count to 1 (the decref above already consumed the last
       * reference) and let the helper drop captures and shell. */
      extern void mb_drop_closure_env(void *);
      header->rc = (1 << MB_RC_COUNT_SHIFT) | (header->rc & 31u);
      mb_drop_closure_env(payload);
    } else {
      mb_drop_object(header);
    }
  } else if (mb_is_cycle_capable(header)) {
    mb_possible_root(payload);
  }
}

/* Decrement the refcount of a headed object whose children have
 * already been released (or which has none), and free the header
 * when the count reaches zero. Unlike `mb_decref`, this never
 * recurses into REF_ARRAY elements: the frontend's generated
 * `mb_drop_array_*` helpers drop struct/enum elements through
 * their per-type helpers first, then call this to release the
 * array shell. Calling `mb_decref` there would decref the
 * elements a second time through `mb_drop_object`. */
void mb_decref_shell(void *payload) {
  if (payload == NULL) {
    return;
  }
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (header->rc < 0) {
    return; /* static / immortal sentinel */
  }
  header->rc -= 1 << MB_RC_COUNT_SHIFT;
  if ((header->rc >> MB_RC_COUNT_SHIFT) == 0) {
    if (header->rc & (1 << 4)) {
      mb_unlink_root(payload);
    }
    mb_live_objects--;
    free(header);
  } else if (mb_is_cycle_capable(header)) {
    mb_possible_root(payload);
  }
}

/* Free `header` after its reference count reached zero. REF_ARRAY
 * payloads are `void *` elements owned by the array, so each element
 * is decref'd first (recursively, for nested reference arrays).
 * VAL_ARRAY payloads (Int/Bool arrays and String code units) are
 * plain values with no children. */
static void mb_drop_object(struct moonbit_object *header) {
  if ((header->rc & 3) == MB_BLOCK_KIND_REF_ARRAY) {
    void **elements = (void **)(header + 1);
    for (uint32_t i = 0; i < header->meta; i++) {
      mb_decref(elements[i]);
    }
  }
  if (header->rc & (1 << 4)) {
    mb_unlink_root((void *)(header + 1));
  }
  mb_live_objects--;
  free(header);
}

#if defined(__aarch64__)
/* MoonMIR prefixes every AArch64 symbol (including external declarations
 * such as the runtime entry points below) with a leading underscore,
 * matching the C ABI convention used by the acceptance driver. */
extern int32_t *mb_array_make_raw(int32_t len) __asm__("_mb_array_make_raw");
extern void **mb_ref_array_make_raw(int32_t len)
    __asm__("_mb_ref_array_make_raw");
extern uint16_t *mb_string_make_raw(int32_t len) __asm__("_mb_string_make_raw");
extern uint16_t *mb_string_concat(const uint16_t *a, const uint16_t *b)
    __asm__("_mb_string_concat");
extern int32_t mb_string_compare(const uint16_t *a, const uint16_t *b)
    __asm__("_mb_string_compare");
extern uint8_t *mb_bytes_make_raw(int32_t len) __asm__("_mb_bytes_make_raw");
extern uint8_t *mb_bytes_concat(const uint8_t *a, const uint8_t *b)
    __asm__("_mb_bytes_concat");
extern void *mb_alloc_raw(int32_t size) __asm__("_mb_alloc_raw");
extern void mb_free_raw(void *block) __asm__("_mb_free_raw");
extern void *mb_closure_make_raw(int32_t layout_id, int32_t size)
    __asm__("_mb_closure_make_raw");
extern void mb_drop_closure_env(void *payload) __asm__("_mb_drop_closure_env");
extern void mb_abort(void) __asm__("_mb_abort");
extern void *mb_struct_make_raw(int32_t layout_id, int32_t size)
    __asm__("_mb_struct_make_raw");
extern void *mb_enum_make_raw(int32_t layout_id, int32_t tag, int32_t size)
    __asm__("_mb_enum_make_raw");
extern void mb_incref(void *payload) __asm__("_mb_incref");
extern void mb_decref(void *payload) __asm__("_mb_decref");
extern void mb_decref_shell(void *payload) __asm__("_mb_decref_shell");
extern void mb_print_string(const uint16_t *s) __asm__("_mb_print_string");
extern void mb_println_string(const uint16_t *s)
    __asm__("_mb_println_string");
extern uint16_t *mb_int_to_string(int32_t value)
    __asm__("_mb_int_to_string");
extern uint16_t *mb_int64_to_string(int64_t value)
    __asm__("_mb_int64_to_string");
extern uint16_t *mb_uint_to_string(int32_t value)
    __asm__("_mb_uint_to_string");
extern uint16_t *mb_uint64_to_string(int64_t value)
    __asm__("_mb_uint64_to_string");
extern int32_t mb_parse_int(const uint16_t *s) __asm__("_mb_parse_int");
extern int64_t mb_parse_int64(const uint16_t *s) __asm__("_mb_parse_int64");
extern int32_t mb_parse_uint(const uint16_t *s) __asm__("_mb_parse_uint");
extern int64_t mb_parse_uint64(const uint16_t *s) __asm__("_mb_parse_uint64");
extern double mb_parse_double(const uint16_t *s) __asm__("_mb_parse_double");
/* Fallible variants: return 1 and store the value in *out on
 * success; return 0 (and leave a fresh `Failure` message in
 * `mb_parse_error`) on a syntax/range error. The argument is
 * decref'd in both cases, as with the trapping entry points. */
extern int32_t mb_parse_int_try(const uint16_t *s, int32_t *out)
    __asm__("_mb_parse_int_try");
extern int32_t mb_parse_int64_try(const uint16_t *s, int64_t *out)
    __asm__("_mb_parse_int64_try");
extern int32_t mb_parse_uint_try(const uint16_t *s, int32_t *out)
    __asm__("_mb_parse_uint_try");
extern int32_t mb_parse_uint64_try(const uint16_t *s, int64_t *out)
    __asm__("_mb_parse_uint64_try");
extern int32_t mb_parse_double_try(const uint16_t *s, double *out)
    __asm__("_mb_parse_double_try");
extern uint16_t *mb_parse_error(void) __asm__("_mb_parse_error");
extern float mb_fmod32(float a, float b) __asm__("_mb_fmod32");
extern double mb_fmod64(double a, double b) __asm__("_mb_fmod64");
extern uint16_t *mb_float_to_string(float value) __asm__("_mb_float_to_string");
extern uint16_t *mb_double_to_string(double value)
    __asm__("_mb_double_to_string");
extern float *mb_array_make_raw_float(int32_t len)
    __asm__("_mb_array_make_raw_float");
extern double *mb_array_make_raw_double(int32_t len)
    __asm__("_mb_array_make_raw_double");
extern void *mb_array_push_float(float *payload, float value)
    __asm__("_mb_array_push_float");
extern void *mb_array_push_double(double *payload, double value)
    __asm__("_mb_array_push_double");
extern void *mb_array_append_float(float *dst, float *src)
    __asm__("_mb_array_append_float");
extern void *mb_array_append_double(double *dst, double *src)
    __asm__("_mb_array_append_double");
extern int32_t mb_udiv32(int32_t a, int32_t b) __asm__("_mb_udiv32");
extern int32_t mb_urem32(int32_t a, int32_t b) __asm__("_mb_urem32");
extern int64_t mb_udiv64(int64_t a, int64_t b) __asm__("_mb_udiv64");
extern int64_t mb_urem64(int64_t a, int64_t b) __asm__("_mb_urem64");
extern int64_t *mb_array_make_raw64(int32_t len)
    __asm__("_mb_array_make_raw64");
extern uint16_t *mb_bool_to_string(int32_t value)
    __asm__("_mb_bool_to_string");
extern void *mb_array_push_int(int32_t *payload, int32_t value)
    __asm__("_mb_array_push_int");
extern void *mb_array_push_int64(int64_t *payload, int64_t value)
    __asm__("_mb_array_push_int64");
extern void *mb_array_push_bool(uint8_t *payload, int32_t value)
    __asm__("_mb_array_push_bool");
extern void *mb_array_push_ref(void **payload, void *value)
    __asm__("_mb_array_push_ref");
extern void *mb_array_append_int(int32_t *dst, int32_t *src)
    __asm__("_mb_array_append_int");
extern void *mb_array_append_int64(int64_t *dst, int64_t *src)
    __asm__("_mb_array_append_int64");
extern void *mb_array_append_bool(uint8_t *dst, uint8_t *src)
    __asm__("_mb_array_append_bool");
extern void *mb_array_append_ref(void **dst, void **src)
    __asm__("_mb_array_append_ref");
extern int mb_string_range_equal(const uint16_t *a, int32_t a_start,
                                 const uint16_t *b, int32_t b_start,
                                 int32_t len)
    __asm__("_mb_string_range_equal");
extern uint16_t *mb_string_substring(const uint16_t *s, int32_t start,
                                     int32_t len)
    __asm__("_mb_string_substring");
extern int32_t mb_string_index_of(const uint16_t *haystack,
                                  const uint16_t *needle)
    __asm__("_mb_string_index_of");
extern void **mb_string_split(const uint16_t *s, const uint16_t *sep,
                              int32_t *count_out)
    __asm__("_mb_string_split");
extern uint16_t *mb_string_trim(const uint16_t *s, const uint16_t *chars,
                                int32_t chars_len)
    __asm__("_mb_string_trim");
extern uint16_t *mb_string_case_fold(const uint16_t *s, int32_t to_lower)
    __asm__("_mb_string_case_fold");
#endif

/* `void *mb_array_make_raw(int32_t len)` -> int32_t[len] payload. */
int32_t *mb_array_make_raw(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (int32_t *)(mb_alloc((size_t)len * sizeof(int32_t), len) + 1);
}

/* `void *mb_array_make_raw64(int32_t len)` -> int64_t[len] payload
 * (Int64 / UInt64 arrays). */
int64_t *mb_array_make_raw64(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (int64_t *)(mb_alloc((size_t)len * sizeof(int64_t), len) + 1);
}

/* `void *mb_array_make_raw_float(int32_t len)` -> float[len] payload
 * (Float arrays). */
float *mb_array_make_raw_float(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (float *)(mb_alloc((size_t)len * sizeof(float), len) + 1);
}

/* `void *mb_array_make_raw_double(int32_t len)` -> double[len]
 * payload (Double arrays). */
double *mb_array_make_raw_double(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (double *)(mb_alloc((size_t)len * sizeof(double), len) + 1);
}

/* `void *mb_ref_array_make_raw(int32_t len)` -> void *[len] payload
 * holding references to heap objects (String or nested arrays). */
void **mb_ref_array_make_raw(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (void **)(mb_alloc_with_kind((size_t)len * sizeof(void *), len,
                                      MB_BLOCK_KIND_REF_ARRAY) +
                   1);
}

/* `void *mb_struct_make_raw(int32_t layout_id, int32_t size)` ->
 * payload of a headed struct object (kind 0) whose `meta` encodes
 * `layout_id << 8` (the child-offset layout registered by
 * `mb_register_layouts()`); the low tag byte is 0. */
void *mb_struct_make_raw(int32_t layout_id, int32_t size) {
  if (size < 0 || layout_id < 0) {
    abort();
  }
  return (void *)(mb_alloc_with_kind((size_t)size,
                                     (layout_id << 8), MB_BLOCK_KIND_REGULAR) +
                   1);
}

/* `void *mb_enum_make_raw(int32_t layout_id, int32_t tag,
 * int32_t size)` -> payload of a headed enum object (kind 0) whose
 * `meta` encodes `(layout_id << 8) | tag`: the layout id selects
 * the enum's child-offset table and the low byte is the variant
 * tag. */
void *mb_enum_make_raw(int32_t layout_id, int32_t tag, int32_t size) {
  if (size < 0 || tag < 0 || layout_id < 0) {
    abort();
  }
  return (void *)(mb_alloc_with_kind((size_t)size,
                                     (layout_id << 8) | tag,
                                     MB_BLOCK_KIND_REGULAR) +
                   1);
}

/* `void *mb_string_make_raw(int32_t len)` -> uint16_t[len] payload,
 * with a terminating zero code unit at index `len`. */
uint16_t *mb_string_make_raw(int32_t len) {
  if (len < 0) {
    abort();
  }
  uint16_t *payload =
      (uint16_t *)(mb_alloc((size_t)(len + 1) * sizeof(uint16_t), len) + 1);
  payload[len] = 0;
  return payload;
}

static int32_t mb_length(const void *payload) {
  return (int32_t)((const struct moonbit_object *)payload - 1)->meta;
}

/* `void *mb_closure_make_raw(int32_t layout_id, int32_t size)` ->
 * headed kind-3 closure environment (rc = 1, `meta = layout_id`);
 * the frontend stores a function pointer and the captured values
 * into the payload. Unlike the old headerless `mb_alloc_raw`
 * environment, the object is reference counted: `mb_incref` /
 * `mb_decref` apply, and dropping to zero runs the generated
 * `mb_drop_closure_env` helper, which releases counted captures and
 * frees the shell. The layout id selects the child-offset table
 * (and drop helper) registered by `mb_register_layouts()`. */
void *mb_closure_make_raw(int32_t layout_id, int32_t size) {
  if (size < 0 || layout_id < 0) {
    abort();
  }
  return (void *)(mb_alloc_with_kind((size_t)size, layout_id,
                                     MB_BLOCK_KIND_CLOSURE) +
                  1);
}

/* `void *mb_alloc_raw(int32_t size)` -> `size` bytes of uninitialized
 * memory with no object header. Retained only for effect handler
 * frames (a `{ ptr next, i32, i32, ptr }` linked list): they hold no
 * counted children, so they are not reference counted. Closure
 * environments use `mb_closure_make_raw` instead. */
void *mb_alloc_raw(int32_t size) {
  if (size < 0) {
    abort();
  }
  void *block = malloc((size_t)size);
  if (block == NULL) {
    abort();
  }
  return block;
}

/* `void mb_free_raw(void *block)` — release a headerless block
 * from `mb_alloc_raw` (effect handler frames). Not counted in
 * `mb_live_count`, which tracks headed objects only. */
void mb_free_raw(void *block) {
  free(block);
}

/* `void *mb_string_concat(void *a, void *b)` -> fresh String holding
 * the code units of `a` followed by those of `b`. */
uint16_t *mb_string_concat(const uint16_t *a, const uint16_t *b) {
  int32_t len_a = mb_length(a);
  int32_t len_b = mb_length(b);
  uint16_t *payload = mb_string_make_raw(len_a + len_b);
  memcpy(payload, a, (size_t)len_a * sizeof(uint16_t));
  memcpy(payload + len_a, b, (size_t)len_b * sizeof(uint16_t));
  return payload;
}

/* `int32_t mb_string_compare(void *a, void *b)` -> -1/0/1 by core's
 * `Compare` for `String` (builtin/string.mbt): shortlex order on
 * UTF-16 code units — the shorter string is smaller first, then
 * the first differing code unit decides. (Not `lexical_compare`,
 * which compares code units up to the shorter length and only
 * then falls back to length.) */
int32_t mb_string_compare(const uint16_t *a, const uint16_t *b) {
  int32_t len_a = mb_length(a);
  int32_t len_b = mb_length(b);
  if (len_a != len_b) {
    return len_a < len_b ? -1 : 1;
  }
  for (int32_t i = 0; i < len_a; i++) {
    if (a[i] != b[i]) {
      return a[i] < b[i] ? -1 : 1;
    }
  }
  return 0;
}

/* `uint8_t *mb_bytes_make_raw(int32_t len)` -> uint8_t[len] payload
 * of a headed VAL_ARRAY-kind object (the `Bytes` representation),
 * zeroed, with `meta` = len. Negative `len` aborts: callers that
 * accept a negative length (e.g. `Bytes::make`) map it to 0 first. */
uint8_t *mb_bytes_make_raw(int32_t len) {
  if (len < 0) {
    abort();
  }
  /* One spare zero byte past the payload: C entry points that read
   * a Bytes as a NUL-terminated string (`getenv` / `setenv` /
   * `unsetenv` in the vendored env.c) rely on it, matching the
   * upstream `moonbit_make_bytes_raw` contract. */
  uint8_t *payload = (uint8_t *)(mb_alloc((size_t)len + 1, len) + 1);
  memset(payload, 0, (size_t)len + 1);
  return payload;
}

/* `uint8_t *mb_bytes_concat(const uint8_t *a, const uint8_t *b)` ->
 * fresh Bytes holding the bytes of `a` followed by those of `b`
 * (core `Bytes::add`). */
uint8_t *mb_bytes_concat(const uint8_t *a, const uint8_t *b) {
  int32_t len_a = mb_length(a);
  int32_t len_b = mb_length(b);
  uint8_t *payload = mb_bytes_make_raw(len_a + len_b);
  memcpy(payload, a, (size_t)len_a);
  memcpy(payload + len_a, b, (size_t)len_b);
  return payload;
}

/* `void mb_abort(void)` — trap for an effect operation raised with no
 * handler on the handler stack. Declared in the generated IR by the
 * frontend's effect lowering; never returns. */
void mb_abort(void) {
  abort();
}

/*
 * Core-compatibility layer (first step; see object-model-design.md 2.7).
 *
 * The native backend has no `%println` / `%print` intrinsic and no
 * MoonBit-level `Show` / `parse_int` implementation, so the frontend
 * lowers the core entry points (`println`, `print`, `Int::to_string`,
 * `Bool::to_string`, `String::to_string`, `parse_int`, `Array::push`,
 * `Array::append`) to the extern C entry points below, which operate
 * directly on the 8-byte-header objects of this runtime.
 *
 * Ownership (extern boundary): a caller that passes a counted object
 * to one of these functions hands over a fresh owned reference; the
 * callee decref's it after reading (println/print/parse_int). `push`
 * and `append` take ownership of the value/source reference they are
 * handed, and return a fresh owned reference to the (possibly grown)
 * destination array. `mb_int_to_string` / `mb_bool_to_string` return
 * a fresh owned String with rc = 1.
 */

/* Write one UTF-16 code unit as UTF-8 bytes (ASCII fast path; the
 * subset only promises ASCII-faithful output, but non-ASCII units are
 * encoded correctly rather than truncated). */
static void mb_write_utf16_unit(uint16_t unit) {
  if (unit < 0x80) {
    fputc((int)unit, stdout);
  } else if (unit < 0x800) {
    fputc(0xC0 | (unit >> 6), stdout);
    fputc(0x80 | (unit & 0x3F), stdout);
  } else {
    fputc(0xE0 | (unit >> 12), stdout);
    fputc(0x80 | ((unit >> 6) & 0x3F), stdout);
    fputc(0x80 | (unit & 0x3F), stdout);
  }
}

/* `void mb_print_string(uint16_t *s)` — write `s` (UTF-16 code
 * units, header `meta` = length) to stdout without a newline, then
 * decref `s`. The caller hands over its owned reference. */
void mb_print_string(const uint16_t *s) {
  if (s != NULL) {
    int32_t len = mb_length(s);
    for (int32_t i = 0; i < len; i++) {
      mb_write_utf16_unit(s[i]);
    }
  }
  mb_decref((void *)s);
}

/* `void mb_println_string(uint16_t *s)` — like `mb_print_string`,
 * plus a trailing newline. Flushes so a subsequent `mb_abort`
 * (e.g. a failing test assertion in `test_main`) still leaves the
 * printed test name visible on stdout. */
void mb_println_string(const uint16_t *s) {
  mb_print_string(s);
  fputc('\n', stdout);
  fflush(stdout);
}

/* `uint16_t *mb_int_to_string(int32_t value)` — fresh owned String
 * holding the decimal representation of `value` (core
 * `Int::to_string`, radix 10 only). */
uint16_t *mb_int_to_string(int32_t value) {
  char buf[16];
  int n = snprintf(buf, sizeof(buf), "%d", (int)value);
  if (n < 0) {
    abort();
  }
  uint16_t *payload = mb_string_make_raw(n);
  for (int i = 0; i < n; i++) {
    payload[i] = (uint16_t)(unsigned char)buf[i];
  }
  return payload;
}

/* `uint16_t *mb_int64_to_string(int64_t value)` — fresh owned
 * String holding the decimal representation of `value` (core
 * `Int64::to_string`, radix 10 only). */
uint16_t *mb_int64_to_string(int64_t value) {
  char buf[24];
  int n = snprintf(buf, sizeof(buf), "%lld", (long long)value);
  if (n < 0) {
    abort();
  }
  uint16_t *payload = mb_string_make_raw(n);
  for (int i = 0; i < n; i++) {
    payload[i] = (uint16_t)(unsigned char)buf[i];
  }
  return payload;
}

/* `uint16_t *mb_uint_to_string(int32_t value)` — fresh owned String
 * holding the unsigned decimal representation of `value` (core
 * `UInt::to_string`, radix 10 only). */
uint16_t *mb_uint_to_string(int32_t value) {
  char buf[16];
  int n = snprintf(buf, sizeof(buf), "%llu", (unsigned long long)(uint32_t)value);
  if (n < 0) {
    abort();
  }
  uint16_t *payload = mb_string_make_raw(n);
  for (int i = 0; i < n; i++) {
    payload[i] = (uint16_t)(unsigned char)buf[i];
  }
  return payload;
}

/* `uint16_t *mb_uint64_to_string(int64_t value)` — fresh owned
 * String holding the unsigned decimal representation of `value`
 * (core `UInt64::to_string`, radix 10 only). */
uint16_t *mb_uint64_to_string(int64_t value) {
  char buf[24];
  int n = snprintf(buf, sizeof(buf), "%llu", (unsigned long long)(uint64_t)value);
  if (n < 0) {
    abort();
  }
  uint16_t *payload = mb_string_make_raw(n);
  for (int i = 0; i < n; i++) {
    payload[i] = (uint16_t)(unsigned char)buf[i];
  }
  return payload;
}

/* `uint16_t *mb_bool_to_string(int32_t value)` — fresh owned String
 * holding "true" or "false" (core `Bool::to_string`). */
uint16_t *mb_bool_to_string(int32_t value) {
  const char *text = value ? "true" : "false";
  int32_t len = value ? 4 : 5;
  uint16_t *payload = mb_string_make_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(unsigned char)text[i];
  }
  return payload;
}

/* Shared: build a fresh owned String from an ASCII buffer. */
static uint16_t *mb_string_from_ascii(const char *text, int32_t len) {
  uint16_t *payload = mb_string_make_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(unsigned char)text[i];
  }
  return payload;
}

/* `uint16_t *mb_float_to_string(float value)` — fresh owned String
 * holding the shortest decimal that reads back as the same Float
 * (`%.9g` round-trips every Float; core's Ryu formatter may pick a
 * shorter spelling, e.g. `0.5` prints as `0.5` either way, but
 * values like `2^31` differ: core prints `2147483600` while `%.9g`
 * prints `2147483648` — both read back identically). */
uint16_t *mb_float_to_string(float value) {
  char buf[32];
  int n = snprintf(buf, sizeof(buf), "%.9g", (double)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

/* `uint16_t *mb_double_to_string(double value)` — fresh owned
 * String holding the shortest decimal that reads back as the same
 * Double (`%.17g` round-trips every Double; same spelling caveat
 * as `mb_float_to_string`). */
uint16_t *mb_double_to_string(double value) {
  char buf[32];
  int n = snprintf(buf, sizeof(buf), "%.17g", value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

/* Shared radix-0 integer parsing for the `mb_parse_*` entry points
 * below, mirroring core `internal/strconv` `parse_int` /
 * `parse_int64` / `parse_uint` / `parse_uint64` with the default
 * `radix~ = 0`: an optional leading '+'/'-' for the signed forms
 * (the unsigned forms reject any sign), a `0x`/`0X` (base 16),
 * `0o`/`0O` (base 8) or `0b`/`0B` (base 2) prefix inferred from the
 * text, otherwise base 10, and single '_' separators between digits
 * or between a base prefix and the first digit (never leading,
 * trailing, doubled, or before a sign/prefix). The magnitude is
 * accumulated as a `uint64_t` and checked against the target range
 * on every step; on any syntax or range error the owned reference
 * is decref'd and the process traps via `abort()` — core raises
 * `Failure` ("invalid syntax" / "value out of range"), but the
 * frontend has no user-level `raise` / `try` to catch it (see
 * README 4.6), so the trap is the subset's approximation of core's
 * unhandled-error behaviour. The caller hands over its owned
 * reference; `s` is decref'd after parsing. */
static int mb_parse_digit_value(uint16_t c) {
  if (c >= '0' && c <= '9') {
    return (int)(c - '0');
  }
  if (c >= 'a' && c <= 'z') {
    return (int)(c - 'a') + 10;
  }
  if (c >= 'A' && c <= 'Z') {
    return (int)(c - 'A') + 10;
  }
  return -1;
}

/* Parse the magnitude of `s` in the radix-0 form described above.
 * `signed_form` accepts a leading '+' or '-'; the unsigned forms
 * reject any sign. `limit` is the maximum magnitude: for signed
 * forms `INT64_MAX + 1` when negative and `INT64_MAX` otherwise;
 * for unsigned forms `UINT64_MAX`. On success returns 0 and stores
 * the magnitude in `*out` and the sign in `*out_neg`; on any syntax
 * or range error returns -1. The caller decrefs `s` and traps. */
static int mb_parse_int_radix0(const uint16_t *s, int32_t len,
                               int signed_form, uint64_t limit,
                               uint64_t *out, int *out_neg) {
  int32_t i = 0;
  int neg = 0;
  if (len > 0 && (s[0] == '+' || s[0] == '-')) {
    if (!signed_form) {
      return -1;
    }
    neg = (s[0] == '-');
    i = 1;
  }
  int base = 10;
  int allow_underscore = 0;
  if (i + 1 < len && s[i] == '0' &&
      (s[i + 1] == 'x' || s[i + 1] == 'X' || s[i + 1] == 'o' ||
       s[i + 1] == 'O' || s[i + 1] == 'b' || s[i + 1] == 'B')) {
    base = (s[i + 1] == 'x' || s[i + 1] == 'X') ? 16
            : (s[i + 1] == 'o' || s[i + 1] == 'O') ? 8
            : 2;
    i += 2;
    allow_underscore = 1;
  }
  if (i >= len) {
    return -1;
  }
  uint64_t acc = 0;
  for (; i < len; i++) {
    uint16_t c = s[i];
    if (c == '_') {
      if (!allow_underscore || i + 1 >= len) {
        return -1;
      }
      allow_underscore = 0;
      continue;
    }
    int digit = mb_parse_digit_value(c);
    if (digit < 0 || digit >= base) {
      return -1;
    }
    if (acc > (limit - (uint64_t)digit) / (uint64_t)base) {
      return -1;
    }
    acc = acc * (uint64_t)base + (uint64_t)digit;
    allow_underscore = 1;
  }
  *out = acc;
  *out_neg = neg;
  return 0;
}

/* The `mb_parse_int` family through the shared radix-0 parser:
 * the signed forms accept a leading '+'/'-' and use the i32/i64
 * magnitude limit, the unsigned forms reject any sign and use the
 * u32/u64 limit. */
static int32_t mb_parse_int32_radix0(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  uint64_t limit = (len > 0 && s[0] == '-')
                       ? (uint64_t)INT32_MAX + 1U
                       : (uint64_t)INT32_MAX;
  if (mb_parse_int_radix0(s, len, 1, limit, &acc, &neg) != 0) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  if (neg) {
    if (acc == (uint64_t)INT32_MAX + 1U) {
      return INT32_MIN;
    }
    return -(int32_t)acc;
  }
  return (int32_t)acc;
}

static int64_t mb_parse_int64_radix0(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  uint64_t limit = (len > 0 && s[0] == '-')
                       ? (uint64_t)INT64_MAX + 1U
                       : (uint64_t)INT64_MAX;
  if (mb_parse_int_radix0(s, len, 1, limit, &acc, &neg) != 0) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  if (neg) {
    if (acc == (uint64_t)INT64_MAX + 1U) {
      return INT64_MIN;
    }
    return -(int64_t)acc;
  }
  return (int64_t)acc;
}

static int32_t mb_parse_uint32_radix0(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  if (mb_parse_int_radix0(s, len, 0, (uint64_t)UINT32_MAX, &acc, &neg) != 0) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  return (int32_t)(uint32_t)acc;
}

static int64_t mb_parse_uint64_radix0(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  if (mb_parse_int_radix0(s, len, 0, UINT64_MAX, &acc, &neg) != 0) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  return (int64_t)acc;
}

/* `int32_t mb_parse_int(uint16_t *s)` — parse an Int from `s`
 * (core `String::parse_int`, default `radix~ = 0`: `0x`/`0o`/`0b`
 * prefix inference, single '_' separators between digits or after
 * a prefix, optional leading '+'/'-'). Traps via `abort()` on
 * empty input, a bad digit/prefix/underscore, or a value outside
 * the i32 range (core raises `Failure`; see the shared parser). */
int32_t mb_parse_int(const uint16_t *s) {
  return mb_parse_int32_radix0(s);
}

/* Fallible `mb_parse_*` variants for `try`-guarded calls: the same
 * radix-0 grammar as the trapping entry points, but a syntax/range
 * error is reported as 0 with a fresh `Failure` message left in
 * `mb_parse_error` (core raises `Failure("invalid syntax")` /
 * `Failure("value out of range")`; the frontend's `try` catches
 * that message). `mb_parse_error` is a single-threaded global
 * (see the file header): the frontend's `lower_try` consumes it
 * immediately after the call, before any further runtime entry
 * point runs. */
static uint16_t *mb_parse_error_msg = NULL;
uint16_t *mb_parse_error(void) { return mb_parse_error_msg; }

static int32_t mb_parse_int32_try_impl(const uint16_t *s, int32_t *out) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  uint64_t limit = (len > 0 && s[0] == '-')
                       ? (uint64_t)INT32_MAX + 1U
                       : (uint64_t)INT32_MAX;
  int rc = mb_parse_int_radix0(s, len, 1, limit, &acc, &neg);
  mb_decref((void *)s);
  if (rc != 0) {
    mb_parse_error_msg =
        mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  if (neg) {
    if (acc == (uint64_t)INT32_MAX + 1U) {
      *out = INT32_MIN;
    } else {
      *out = -(int32_t)acc;
    }
  } else {
    *out = (int32_t)acc;
  }
  return 1;
}

int32_t mb_parse_int_try(const uint16_t *s, int32_t *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  return mb_parse_int32_try_impl(s, out);
}

int32_t mb_parse_int64_try(const uint16_t *s, int64_t *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  uint64_t limit = (len > 0 && s[0] == '-')
                       ? (uint64_t)INT64_MAX + 1U
                       : (uint64_t)INT64_MAX;
  int rc = mb_parse_int_radix0(s, len, 1, limit, &acc, &neg);
  mb_decref((void *)s);
  if (rc != 0) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  if (neg) {
    if (acc == (uint64_t)INT64_MAX + 1U) {
      *out = INT64_MIN;
    } else {
      *out = -(int64_t)acc;
    }
  } else {
    *out = (int64_t)acc;
  }
  return 1;
}

int32_t mb_parse_uint_try(const uint16_t *s, int32_t *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  if (mb_parse_int_radix0(s, len, 0, (uint64_t)UINT32_MAX, &acc, &neg) != 0) {
    mb_decref((void *)s);
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  mb_decref((void *)s);
  *out = (int32_t)(uint32_t)acc;
  return 1;
}

int32_t mb_parse_uint64_try(const uint16_t *s, int64_t *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = 0;
  if (mb_parse_int_radix0(s, len, 0, UINT64_MAX, &acc, &neg) != 0) {
    mb_decref((void *)s);
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  mb_decref((void *)s);
  *out = (int64_t)acc;
  return 1;
}

/* Fallible `mb_parse_double`: same ASCII subset as the trapping
 * entry point, but a syntax error returns 0 with the message. */
int32_t mb_parse_double_try(const uint16_t *s, double *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  int32_t len = mb_length(s);
  if (len == 0 || len >= 256) {
    mb_decref((void *)s);
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  char buf[256];
  int32_t out_len = 0;
  int32_t prev_is_digit = 0;
  for (int32_t i = 0; i < len; i++) {
    if (s[i] > 0x7F) {
      mb_decref((void *)s);
      mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
      return 0;
    }
    if (s[i] == '_') {
      if (!prev_is_digit || i + 1 >= len ||
          s[i + 1] < '0' || s[i + 1] > '9') {
        mb_decref((void *)s);
        mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
        return 0;
      }
      continue;
    }
    buf[out_len++] = (char)s[i];
    prev_is_digit = (s[i] >= '0' && s[i] <= '9');
  }
  buf[out_len] = '\0';
  char *end = NULL;
  double value = strtod(buf, &end);
  mb_decref((void *)s);
  if (end != buf + out_len) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = value;
  return 1;
}

/* `int64_t mb_parse_int64(uint16_t *s)` — parse an Int64 from `s`
 * (core `String::parse_int64`, default `radix~ = 0`, same grammar
 * as `mb_parse_int`). Traps via `abort()` on bad input or a value
 * outside the i64 range. */
int64_t mb_parse_int64(const uint16_t *s) {
  return mb_parse_int64_radix0(s);
}

/* `int32_t mb_parse_uint(uint16_t *s)` — parse a UInt from `s`
 * (core `String::parse_uint`, default `radix~ = 0`: `0x`/`0o`/`0b`
 * prefix inference and '_' separators, no sign accepted). Traps
 * via `abort()` on empty input, a sign, a bad digit/prefix, or a
 * value outside the u32 range. */
int32_t mb_parse_uint(const uint16_t *s) {
  return mb_parse_uint32_radix0(s);
}

/* `int64_t mb_parse_uint64(uint16_t *s)` — parse a UInt64 from `s`
 * (core `String::parse_uint64`, default `radix~ = 0`, same grammar
 * as `mb_parse_uint`). Traps via `abort()` on bad input or a value
 * outside the u64 range. */
int64_t mb_parse_uint64(const uint16_t *s) {
  return mb_parse_uint64_radix0(s);
}

/* `double mb_parse_double(uint16_t *s)` — parse a decimal Double
 * from `s` (core `String::parse_double`; ASCII subset: optional
 * sign, digits with an optional fractional part, optional `e`/`E`
 * exponent, single '_' separators between digits, and the
 * case-insensitive digit-free `inf`/`infinity`/`nan` spellings).
 * The caller hands over its owned reference; `s` is decref'd
 * after parsing. Traps via `abort()` on empty input or a
 * non-decimal character. `strtod` handles overflow/underflow by
 * returning HUGE_VAL/0, matching core's out-of-range behaviour for
 * the values this subset accepts. Underscores are stripped before
 * `strtod` (core allows them only between digits); a `+`/`-` sign
 * before `inf`/`infinity`/`nan` is passed through, and `strtod`
 * consumes the whole buffer for those spellings. */
double mb_parse_double(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  if (len == 0) {
    mb_decref((void *)s);
    abort();
  }
  char buf[256];
  if (len >= (int32_t)sizeof(buf)) {
    mb_decref((void *)s);
    abort();
  }
  int32_t out = 0;
  int32_t prev_is_digit = 0;
  for (int32_t i = 0; i < len; i++) {
    if (s[i] > 0x7F) {
      mb_decref((void *)s);
      abort();
    }
    if (s[i] == '_') {
      /* core: underscores only between digits (after a sign or
       * before an inf/nan spelling they are a syntax error). */
      if (!prev_is_digit || i + 1 >= len ||
          s[i + 1] < '0' || s[i + 1] > '9') {
        mb_decref((void *)s);
        abort();
      }
      continue;
    }
    buf[out++] = (char)s[i];
    prev_is_digit = (s[i] >= '0' && s[i] <= '9');
  }
  buf[out] = '\0';
  char *end = NULL;
  double value = strtod(buf, &end);
  if (end != buf + out) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  return value;
}

/* Unsigned division / remainder helpers. MoonMIR lowers both
 * `UDiv`/`URem` and `SDiv`/`SRem` to the same signed `Div`/`Rem`,
 * so unsigned division must go through C, where `/` and `%` on
 * `uint32_t` / `uint64_t` are unsigned. A zero divisor traps via
 * `abort()`, matching core's program-error treatment. */
/* Float remainder helpers. MoonMIR's riscv64 and aarch64 backends
 * translate `FRem` but emit no `frem` instruction, so Float/Double
 * `%` goes through C `fmod` (the same result core's `%` produces:
 * f64 remainder, rounded to Float for the f32 case). */
float mb_fmod32(float a, float b) { return (float)fmod((double)a, (double)b); }

double mb_fmod64(double a, double b) { return fmod(a, b); }

int32_t mb_udiv32(int32_t a, int32_t b) {
  if (b == 0) {
    abort();
  }
  return (int32_t)((uint32_t)a / (uint32_t)b);
}

int32_t mb_urem32(int32_t a, int32_t b) {
  if (b == 0) {
    abort();
  }
  return (int32_t)((uint32_t)a % (uint32_t)b);
}

int64_t mb_udiv64(int64_t a, int64_t b) {
  if (b == 0) {
    abort();
  }
  return (int64_t)((uint64_t)a / (uint64_t)b);
}

int64_t mb_urem64(int64_t a, int64_t b) {
  if (b == 0) {
    abort();
  }
  return (int64_t)((uint64_t)a % (uint64_t)b);
}

/* Grow a headed object to hold `new_len` elements of `elem_size`
 * bytes, copying the existing payload into a fresh object. The old
 * object is dropped (for REF_ARRAY its elements are decref'd first,
 * but the caller is expected to have transferred the old reference
 * ownership to this function). Returns the new payload pointer. */
static void *mb_grow_array(void *payload, int32_t new_len, int32_t kind,
                           size_t elem_size) {
  struct moonbit_object *header =
      (struct moonbit_object *)payload - 1;
  int32_t old_len = header->meta;
  void *new_payload;
  if (kind == MB_BLOCK_KIND_REF_ARRAY) {
    new_payload = mb_ref_array_make_raw(new_len);
    memcpy(new_payload, payload, (size_t)old_len * sizeof(void *));
    /* The elements were transferred (not incref'd) into the new
     * array; drop the old shell only, so the transferred element
     * references are not decref'd a second time. */
    if (header->rc & (1 << 4)) {
      mb_unlink_root(payload);
    }
    mb_live_objects--;
    free(header);
  } else {
    new_payload = mb_alloc(elem_size * (size_t)new_len, new_len);
    new_payload = (void *)((struct moonbit_object *)new_payload + 1);
    memcpy(new_payload, payload, (size_t)old_len * elem_size);
    mb_decref(payload);
  }
  return new_payload;
}

/* `void *mb_array_push_int(int32_t *payload, int32_t value)` — grow
 * `payload` by one element (allocating a fresh object when the
 * current object is exactly full, which it always is in this
 * allocate-only model) and append `value`. Takes ownership of the
 * caller's owned reference to `payload`; returns a fresh owned
 * reference. */
void *mb_array_push_int(int32_t *payload, int32_t value) {
  int32_t len = mb_length(payload);
  int32_t *new_payload = (int32_t *)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_VAL_ARRAY, sizeof(int32_t));
  new_payload[len] = value;
  return new_payload;
}

/* `void *mb_array_push_int64(int64_t *payload, int64_t value)` —
 * 64-bit variant of `mb_array_push_int` (Int64 / UInt64 arrays). */
void *mb_array_push_int64(int64_t *payload, int64_t value) {
  int32_t len = mb_length(payload);
  int64_t *new_payload = (int64_t *)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_VAL_ARRAY, sizeof(int64_t));
  new_payload[len] = value;
  return new_payload;
}

/* `void *mb_array_push_float(float *payload, float value)` —
 * Float variant of `mb_array_push_int`. */
void *mb_array_push_float(float *payload, float value) {
  int32_t len = mb_length(payload);
  float *new_payload = (float *)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_VAL_ARRAY, sizeof(float));
  new_payload[len] = value;
  return new_payload;
}

/* `void *mb_array_push_double(double *payload, double value)` —
 * Double variant of `mb_array_push_int`. */
void *mb_array_push_double(double *payload, double value) {
  int32_t len = mb_length(payload);
  double *new_payload = (double *)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_VAL_ARRAY, sizeof(double));
  new_payload[len] = value;
  return new_payload;
}

/* `void *mb_array_push_bool(uint8_t *payload, int32_t value)` —
 * Bool variant of `mb_array_push_int` (elements stored as one byte,
 * 0/1). */
void *mb_array_push_bool(uint8_t *payload, int32_t value) {
  int32_t len = mb_length(payload);
  uint8_t *new_payload = (uint8_t *)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_VAL_ARRAY, sizeof(uint8_t));
  new_payload[len] = value ? 1 : 0;
  return new_payload;
}

/* `void *mb_array_push_ref(void **payload, void *value)` — reference
 * variant: `value` is an owned reference transferred into the new
 * array. */
void *mb_array_push_ref(void **payload, void *value) {
  int32_t len = mb_length(payload);
  void **new_payload = (void **)mb_grow_array(
      payload, len + 1, MB_BLOCK_KIND_REF_ARRAY, sizeof(void *));
  new_payload[len] = value;
  return new_payload;
}

/* `void *mb_array_append_int(int32_t *dst, int32_t *src)` — append
 * all elements of `src` to `dst`, allocating a fresh object for the
 * result. Takes ownership of both owned references; returns a fresh
 * owned reference. */
void *mb_array_append_int(int32_t *dst, int32_t *src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  int32_t *new_payload =
      (int32_t *)mb_alloc(sizeof(int32_t) * (size_t)(dst_len + src_len),
                          dst_len + src_len);
  new_payload = (int32_t *)((struct moonbit_object *)new_payload + 1);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(int32_t));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(int32_t));
  mb_decref(dst);
  mb_decref(src);
  return new_payload;
}

/* `void *mb_array_append_int64(int64_t *dst, int64_t *src)` — 64-bit
 * variant of `mb_array_append_int` (Int64 / UInt64 arrays). */
void *mb_array_append_int64(int64_t *dst, int64_t *src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  int64_t *new_payload =
      (int64_t *)mb_alloc(sizeof(int64_t) * (size_t)(dst_len + src_len),
                          dst_len + src_len);
  new_payload = (int64_t *)((struct moonbit_object *)new_payload + 1);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(int64_t));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(int64_t));
  mb_decref(dst);
  mb_decref(src);
  return new_payload;
}

/* `void *mb_array_append_float(float *dst, float *src)` — Float
 * variant of `mb_array_append_int`. */
void *mb_array_append_float(float *dst, float *src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  float *new_payload =
      (float *)mb_alloc(sizeof(float) * (size_t)(dst_len + src_len),
                        dst_len + src_len);
  new_payload = (float *)((struct moonbit_object *)new_payload + 1);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(float));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(float));
  mb_decref(dst);
  mb_decref(src);
  return new_payload;
}

/* `void *mb_array_append_double(double *dst, double *src)` — Double
 * variant of `mb_array_append_int`. */
void *mb_array_append_double(double *dst, double *src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  double *new_payload =
      (double *)mb_alloc(sizeof(double) * (size_t)(dst_len + src_len),
                         dst_len + src_len);
  new_payload = (double *)((struct moonbit_object *)new_payload + 1);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(double));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(double));
  mb_decref(dst);
  mb_decref(src);
  return new_payload;
}

/* `void *mb_array_append_bool(uint8_t *dst, uint8_t *src)` — Bool
 * variant of `mb_array_append_int`. */
void *mb_array_append_bool(uint8_t *dst, uint8_t *src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  uint8_t *new_payload =
      (uint8_t *)mb_alloc(sizeof(uint8_t) * (size_t)(dst_len + src_len),
                          dst_len + src_len);
  new_payload = (uint8_t *)((struct moonbit_object *)new_payload + 1);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(uint8_t));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(uint8_t));
  mb_decref(dst);
  mb_decref(src);
  return new_payload;
}

/* `void *mb_array_append_ref(void **dst, void **src)` — reference
 * variant: elements are transferred (not incref'd) from both source
 * arrays into the fresh result. The source shells are dropped
 * without decref'ing their elements (which now live in the result). */
void *mb_array_append_ref(void **dst, void **src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  void **new_payload = (void **)mb_ref_array_make_raw(dst_len + src_len);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(void *));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(void *));
  mb_live_objects -= 2;
  free((struct moonbit_object *)dst - 1);
  free((struct moonbit_object *)src - 1);
  return new_payload;
}

/* `int mb_string_range_equal(const uint16_t *a, int32_t a_start,
 *     const uint16_t *b, int32_t b_start, int32_t len)` — 1 when the
 * `len` code units of `a` starting at `a_start` equal those of `b`
 * starting at `b_start`, else 0. Takes ownership of both owned
 * references and decrefs them after reading (core
 * `String::range_equal` compares code units, not characters). */
int mb_string_range_equal(const uint16_t *a, int32_t a_start,
                          const uint16_t *b, int32_t b_start, int32_t len) {
  int equal = 1;
  if (len < 0 || a_start < 0 || b_start < 0 ||
      a_start + len > mb_length(a) || b_start + len > mb_length(b)) {
    abort();
  }
  for (int32_t i = 0; i < len; i++) {
    if (a[a_start + i] != b[b_start + i]) {
      equal = 0;
      break;
    }
  }
  mb_decref((void *)a);
  mb_decref((void *)b);
  return equal;
}

/* `uint16_t *mb_string_substring(const uint16_t *s, int32_t start,
 *     int32_t len)` — fresh owned String holding the `len` code
 * units of `s` starting at `start` (UTF-16 code units, matching
 * `String::length` / `String::substring`). Takes ownership of the
 * caller's owned reference to `s` and decrefs it after copying. */
uint16_t *mb_string_substring(const uint16_t *s, int32_t start,
                              int32_t len) {
  if (start < 0 || len < 0 || start + len > mb_length(s)) {
    abort();
  }
  uint16_t *payload = mb_string_make_raw(len);
  memcpy(payload, s + start, (size_t)len * sizeof(uint16_t));
  mb_decref((void *)s);
  return payload;
}

/* `int32_t mb_string_index_of(const uint16_t *haystack,
 *     const uint16_t *needle)` — UTF-16 code-unit offset of the first
 * occurrence of `needle` in `haystack`, or -1 when absent (core
 * `String::find` -> `Option[Int]`, with the empty needle matching at
 * 0). Takes ownership of both owned references and decref's them
 * after searching. */
int32_t mb_string_index_of(const uint16_t *haystack,
                           const uint16_t *needle) {
  int32_t haystack_len = mb_length(haystack);
  int32_t needle_len = mb_length(needle);
  int32_t found = -1;
  if (needle_len == 0) {
    found = 0;
  } else if (needle_len <= haystack_len) {
    for (int32_t i = 0; i + needle_len <= haystack_len; i++) {
      int32_t j = 0;
      while (j < needle_len && haystack[i + j] == needle[j]) {
        j++;
      }
      if (j == needle_len) {
        found = i;
        break;
      }
    }
  }
  mb_decref((void *)haystack);
  mb_decref((void *)needle);
  return found;
}

/* `void **mb_string_split(const uint16_t *s, const uint16_t *sep,
 *     int32_t *count_out)` — fresh `Array[String]` (REF_ARRAY) holding
 * the pieces of `s` split on `sep`, following core `String::split`:
 * the separator is searched from the start of each remaining view,
 * consecutive separators yield empty pieces, a leading/trailing
 * separator yields an empty first/last piece, a missing separator
 * yields a single piece equal to `s`, and an empty separator splits
 * `s` into single UTF-16 code units (an empty `s` then yields an
 * empty array). Each piece is a fresh owned String. Takes ownership
 * of both owned references and decref's them after splitting. */
void **mb_string_split(const uint16_t *s, const uint16_t *sep,
                       int32_t *count_out) {
  int32_t len = mb_length(s);
  int32_t sep_len = mb_length(sep);
  int32_t count = 0;
  if (sep_len == 0) {
    count = len;
  } else {
    int32_t pos = 0;
    for (;;) {
      int32_t found = -1;
      for (int32_t i = pos; i + sep_len <= len; i++) {
        int32_t j = 0;
        while (j < sep_len && s[i + j] == sep[j]) {
          j++;
        }
        if (j == sep_len) {
          found = i;
          break;
        }
      }
      count++;
      if (found < 0) {
        break;
      }
      pos = found + sep_len;
    }
  }
  void **result = mb_ref_array_make_raw(count);
  int32_t out = 0;
  if (sep_len == 0) {
    for (int32_t i = 0; i < len; i++) {
      uint16_t *piece = mb_string_make_raw(1);
      piece[0] = s[i];
      result[out++] = piece;
    }
  } else {
    int32_t start = 0;
    for (;;) {
      int32_t found = -1;
      for (int32_t i = start; i + sep_len <= len; i++) {
        int32_t j = 0;
        while (j < sep_len && s[i + j] == sep[j]) {
          j++;
        }
        if (j == sep_len) {
          found = i;
          break;
        }
      }
      int32_t piece_len = found < 0 ? len - start : found - start;
      uint16_t *piece = mb_string_make_raw(piece_len);
      memcpy(piece, s + start, (size_t)piece_len * sizeof(uint16_t));
      result[out++] = piece;
      if (found < 0) {
        break;
      }
      start = found + sep_len;
    }
  }
  *count_out = count;
  mb_decref((void *)s);
  mb_decref((void *)sep);
  return result;
}

/* `uint16_t *mb_string_trim(const uint16_t *s, const uint16_t *chars,
 *     int32_t chars_len)` — fresh owned String holding `s` without the
 * leading/trailing code units that occur in `chars` (core
 * `String::trim`: the default `chars` is `"\t\n\r "`; the check is
 * per UTF-16 code unit, so a surrogate pair is trimmed only when both
 * halves are in the set). Takes ownership of both owned references
 * and decref's them after copying. */
uint16_t *mb_string_trim(const uint16_t *s, const uint16_t *chars,
                         int32_t chars_len) {
  int32_t len = mb_length(s);
  int32_t start = 0;
  while (start < len) {
    int32_t j = 0;
    while (j < chars_len && chars[j] != s[start]) {
      j++;
    }
    if (j == chars_len) {
      break;
    }
    start++;
  }
  int32_t end = len;
  while (end > start) {
    int32_t j = 0;
    while (j < chars_len && chars[j] != s[end - 1]) {
      j++;
    }
    if (j == chars_len) {
      break;
    }
    end--;
  }
  uint16_t *payload = mb_string_make_raw(end - start);
  memcpy(payload, s + start, (size_t)(end - start) * sizeof(uint16_t));
  mb_decref((void *)s);
  mb_decref((void *)chars);
  return payload;
}

/* `uint16_t *mb_string_case_fold(const uint16_t *s, int32_t to_lower)`
 * — fresh owned String with ASCII letters folded: 'A'..'Z' + 32 when
 * `to_lower`, 'a'..'z' - 32 otherwise (core `String::to_lower` /
 * `to_upper`, ASCII-only: every other code unit, including non-ASCII
 * letters and surrogate halves, is copied verbatim). Takes ownership
 * of the caller's owned reference to `s` and decref's it after
 * copying. */
uint16_t *mb_string_case_fold(const uint16_t *s, int32_t to_lower) {
  int32_t len = mb_length(s);
  uint16_t *payload = mb_string_make_raw(len);
  for (int32_t i = 0; i < len; i++) {
    uint16_t unit = s[i];
    if (to_lower) {
      if (unit >= 'A' && unit <= 'Z') {
        unit = (uint16_t)(unit + 32);
      }
    } else {
      if (unit >= 'a' && unit <= 'z') {
        unit = (uint16_t)(unit - 32);
      }
    }
    payload[i] = unit;
  }
  mb_decref((void *)s);
  return payload;
}

/* ============================
 * Cycle collection (trial deletion)
 *
 * The frontend emits `mb_incref` / `mb_decref` at every ownership
 * transfer, so a pure reference cycle (a struct whose field points
 * back to itself, or a REF_ARRAY containing itself) keeps every
 * member's reference count above zero forever and tree-wise RC
 * alone leaks it. This collector reclaims such cycles:
 *
 * 1. `mb_possible_root` records cycle-capable objects whose count
 *    stays above zero after a decref (the trial-deletion candidate
 *    roots, mirroring `moonbit_possible_root` upstream).
 * 2. `mb_collect_cycles` snapshots the buffer, then counts, for
 *    every candidate, how many references come from inside the
 *    candidate subgraph (internal edges). A candidate whose whole
 *    reference count is explained by internal edges has no live
 *    external reference and is garbage.
 * 3. Garbage candidates are dropped: REF_ARRAY / REGULAR objects by
 *    a direct force-drop (decrementing each child exactly once), and
 *    closure environments through their registered drop helper. Live
 *    candidates are simply discarded from the buffer.
 *
 * Counting is done with a hash table keyed by object address, so
 * the collector never rewrites `rc` bookkeeping bits or child
 * slots (unlike the upstream implementation, which subtracts
 * internal edges in place). `mb_incref` clears the in-root bit,
 * so an object revived by a new external reference is not
 * collected even if a stale entry remains in the buffer.
 *
 * Trigger: `mb_alloc_with_kind` polls the threshold (buffer
 * outgrew its fixed capacity) at allocation safe points, and
 * `mb_flush_cycles` drains everything at program end. Collection
 * never starts from inside a drop: `mb_possible_root` only buffers.
 *
 * Limitations: layouts are registered once per program by the
 * frontend-generated `mb_register_layouts()`; the acceptance
 * driver calls it before the first generated function. Types
 * without a registered layout (or with `meta == 0`, i.e. a
 * scalar-only struct) are never candidates. The candidate hash
 * table grows by doubling (initial capacity 1024, bounded only by
 * memory); a candidate set larger than the previous fixed cap no
 * longer aborts — collection simply uses a bigger table, at the
 * cost of one heap allocation per doubling. Collection is
 * single-threaded (see the header note): no locks guard any of
 * the collector state.
 */

#define MB_LAYOUT_MAX_OFFSETS 64

/* One layout entry: a struct's counted-child byte offsets, or one
 * enum variant's. `count` is the number of offsets; `offsets`
 * holds at most MB_LAYOUT_MAX_OFFSETS entries. */
struct mb_layout_entry {
  uint32_t count;
  uint32_t offsets[MB_LAYOUT_MAX_OFFSETS];
  /* Closure environments only: the generated `mb_drop_closure_env`
   * helper for this layout, or NULL for struct/enum layouts. The
   * collector invokes it (instead of its own force-drop) when a
   * garbage closure environment is reclaimed, so captured counted
   * references are released through the per-capture drop path. */
  void (*drop_fn)(void *);
};

#define MB_LAYOUT_MAX 1024

static struct mb_layout_entry mb_layouts[MB_LAYOUT_MAX];
static uint32_t mb_layout_count = 0;

/* `void mb_register_layout(uint32_t id, uint32_t count,
 * uint32_t *offsets)` — install one layout entry. The frontend
 * generates one call per struct and per enum variant, plus a
 * `mb_register_layouts()` wrapper the acceptance driver invokes
 * once at startup. Registration is idempotent for repeated ids
 * with identical contents (the wrapper may be called again). */
void mb_register_layout(uint32_t id, uint32_t count, uint32_t *offsets) {
  if (id >= MB_LAYOUT_MAX || count > MB_LAYOUT_MAX_OFFSETS) {
    abort();
  }
  if (mb_layout_count <= id) {
    mb_layout_count = id + 1;
  }
  struct mb_layout_entry *entry = &mb_layouts[id];
  entry->count = count;
  for (uint32_t i = 0; i < count; i++) {
    entry->offsets[i] = offsets[i];
  }
  entry->drop_fn = NULL;
}

/* `void mb_register_layout_drop(uint32_t id, void *drop_fn)` —
 * attach the generated `mb_drop_closure_env` helper to a closure
 * environment layout. Called from `mb_register_layouts()` right
 * after the layout's `mb_register_layout` call. */
void mb_register_layout_drop(uint32_t id, void *drop_fn) {
  if (id >= MB_LAYOUT_MAX) {
    abort();
  }
  if (mb_layout_count <= id) {
    mb_layout_count = id + 1;
  }
  mb_layouts[id].drop_fn = (void (*)(void *))drop_fn;
}

#define MB_ROOT_CHUNK_SIZE 256

typedef struct mb_root_list {
  void *elems[MB_ROOT_CHUNK_SIZE];
  uint32_t len;
  struct mb_root_list *next;
} mb_root_list;

static struct {
  mb_root_list *root;
  uint32_t chunks;
} mb_cycle = { NULL, 0 };

static int mb_cycle_collection_threshold(void) {
  return mb_cycle.chunks > 64;
}

static void mb_possible_root(void *payload) {
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (header->rc & (1 << 4)) {
    return; /* already buffered */
  }
  if (mb_cycle.root == NULL || mb_cycle.root->len == MB_ROOT_CHUNK_SIZE) {
    mb_root_list *new_root =
        (mb_root_list *)malloc(sizeof(mb_root_list));
    if (new_root == NULL) {
      abort();
    }
    new_root->len = 0;
    new_root->next = mb_cycle.root;
    mb_cycle.root = new_root;
    mb_cycle.chunks++;
  }
  mb_cycle.root->elems[mb_cycle.root->len++] = payload;
  header->rc |= (1 << 4);
}

/* Remove every buffered possible-root entry for `payload`. A
 * buffered object can still reach count zero (buffered when its
 * count stayed above zero after a decref, then decref'd again);
 * without this, `mb_collect_cycles` would later read the freed
 * block — by then reused by `malloc` for an unrelated object —
 * and mistake its first word for a header. Called only when the
 * header still carries the in-root bit, so the common free path
 * pays nothing. */
static void mb_unlink_root(void *payload) {
  for (mb_root_list *chunk = mb_cycle.root; chunk != NULL;
       chunk = chunk->next) {
    uint32_t i = 0;
    while (i < chunk->len) {
      if (chunk->elems[i] == payload) {
        chunk->elems[i] = chunk->elems[--chunk->len];
      } else {
        i++;
      }
    }
  }
}

static void mb_destroy_root_list(mb_root_list *list) {
  while (list != NULL) {
    mb_root_list *next = list->next;
    free(list);
    list = next;
  }
}

/* `mb_collecting` is declared near the top of the file (used by
 * `mb_decref`'s re-entry guard). */

/* Address -> internal-edge-count hash table, rebuilt per
 * collection. Open addressing with linear probing; keys are
 * header addresses (never NULL) and 0 marks an empty slot. The
 * table grows by doubling (initial capacity 1024) when the
 * candidate set approaches capacity, so a large candidate set
 * degrades to a bigger allocation instead of aborting. The table
 * is heap-allocated per collection and freed at the end. */
#define MB_HASH_INITIAL_CAP 1024

static struct mb_hash_entry *mb_hash_table = NULL;
static uint32_t mb_hash_cap = 0;
static uint32_t mb_hash_used = 0;

static void mb_hash_reset(void) {
  for (uint32_t i = 0; i < mb_hash_cap; i++) {
    mb_hash_table[i].header = NULL;
    mb_hash_table[i].internal = 0;
    mb_hash_table[i].remaining = 0;
    mb_hash_table[i].processed = 0;
  }
  mb_hash_used = 0;
}

static struct mb_hash_entry *mb_hash_find(struct moonbit_object *header) {
  uint32_t i = ((uintptr_t)header >> 3) & (mb_hash_cap - 1);
  while (mb_hash_table[i].header != NULL &&
         mb_hash_table[i].header != header) {
    i = (i + 1) & (mb_hash_cap - 1);
  }
  return &mb_hash_table[i];
}

/* Ensure room for one more distinct candidate, doubling the table
 * when the load factor would reach 70%. */
static void mb_hash_grow(void) {
  if (mb_hash_table == NULL) {
    mb_hash_cap = MB_HASH_INITIAL_CAP;
    mb_hash_table = (struct mb_hash_entry *)malloc(
        sizeof(struct mb_hash_entry) * mb_hash_cap);
    if (mb_hash_table == NULL) {
      abort();
    }
    mb_hash_reset();
    return;
  }
  if (mb_hash_used * 10 < mb_hash_cap * 7) {
    return;
  }
  uint32_t new_cap = mb_hash_cap * 2;
  struct mb_hash_entry *new_table = (struct mb_hash_entry *)malloc(
      sizeof(struct mb_hash_entry) * new_cap);
  if (new_table == NULL) {
    abort();
  }
  for (uint32_t i = 0; i < new_cap; i++) {
    new_table[i].header = NULL;
    new_table[i].internal = 0;
    new_table[i].remaining = 0;
    new_table[i].processed = 0;
  }
  for (uint32_t i = 0; i < mb_hash_cap; i++) {
    if (mb_hash_table[i].header != NULL) {
      uint32_t j = ((uintptr_t)mb_hash_table[i].header >> 3) &
                   (new_cap - 1);
      while (new_table[j].header != NULL) {
        j = (j + 1) & (new_cap - 1);
      }
      new_table[j] = mb_hash_table[i];
    }
  }
  free(mb_hash_table);
  mb_hash_table = new_table;
  mb_hash_cap = new_cap;
}

/* Visit every counted child of `header` (a cycle-capable object),
 * calling `visitor(child_payload)` for each non-NULL child. */
static void mb_visit_children(struct moonbit_object *header,
                              void (*visitor)(void *)) {
  void *payload = (void *)(header + 1);
  if ((header->rc & 3u) == MB_BLOCK_KIND_REF_ARRAY) {
    void **elements = (void **)payload;
    for (uint32_t i = 0; i < header->meta; i++) {
      if (elements[i] != NULL) {
        visitor(elements[i]);
      }
    }
    return;
  }
  if ((header->rc & 3u) == MB_BLOCK_KIND_CLOSURE) {
    uint32_t id = header->meta;
    if (id >= mb_layout_count) {
      return;
    }
    struct mb_layout_entry *entry = &mb_layouts[id];
    uint8_t *base = (uint8_t *)payload;
    for (uint32_t i = 0; i < entry->count; i++) {
      void *child = *(void **)(base + entry->offsets[i]);
      if (child != NULL) {
        visitor(child);
      }
    }
    return;
  }
  if ((header->rc & 3u) != MB_BLOCK_KIND_REGULAR || header->meta == 0) {
    return;
  }
  uint32_t id = header->meta >> 8;
  if (id >= mb_layout_count) {
    return;
  }
  struct mb_layout_entry *entry = &mb_layouts[id];
  uint8_t *base = (uint8_t *)payload;
  for (uint32_t i = 0; i < entry->count; i++) {
    void *child = *(void **)(base + entry->offsets[i]);
    if (child != NULL) {
      visitor(child);
    }
  }
}

static void mb_count_internal_visitor(void *child) {
  struct moonbit_object *child_header = (struct moonbit_object *)child - 1;
  struct mb_hash_entry *slot = mb_hash_find(child_header);
  if (slot->header == child_header) {
    slot->internal++;
  }
}

/* Phase-1 seed insertion: record `header` as a candidate if it
 * is cycle-capable and not already present. */
static void mb_candidate_add(struct moonbit_object *header) {
  if (!mb_is_cycle_capable(header)) {
    return;
  }
  mb_hash_grow();
  struct mb_hash_entry *slot = mb_hash_find(header);
  if (slot->header == NULL) {
    slot->header = header;
    slot->internal = 0;
    slot->remaining = 0;
    slot->processed = 0;
    mb_hash_used++;
  }
}

static void mb_collect_cycles(void) {
  mb_root_list *processing = mb_cycle.root;
  if (processing == NULL) {
    return;
  }
  if (mb_collecting) {
    return;
  }
  mb_collecting = 1;
  mb_cycle.root = NULL;
  mb_cycle.chunks = 0;

  /* Phase 1: build the candidate set. Seeds are buffered
   * possible roots that are still cycle-capable and still carry
   * the in-root flag. The set is then closed under children:
   * members that were never decref'd (e.g. an enum stored
   * directly as a field at rc == 1) are pulled in transitively,
   * because a cycle can include objects whose only references
   * are internal edges. */
  mb_hash_grow();
  mb_hash_reset();
  mb_root_list *chunk = processing;
  while (chunk != NULL) {
    for (uint32_t i = 0; i < chunk->len; i++) {
      void *payload = chunk->elems[i];
      if (payload == NULL) {
        continue;
      }
      struct moonbit_object *header =
          (struct moonbit_object *)payload - 1;
      if (!(header->rc & (1 << 4))) {
        continue; /* revived by an incref */
      }
      mb_candidate_add(header);
    }
    chunk = chunk->next;
  }
  /* Scan candidates in hash-table order, adding children as
   * they appear; new entries may land at any slot, so rescan
   * until a full pass adds nothing. The capacity may double
   * mid-pass; only entries inserted so far are scanned here,
   * and the outer loop rescans the whole table afterwards. */
  int added = 1;
  while (added) {
    added = 0;
    for (uint32_t i = 0; i < mb_hash_cap; i++) {
      struct moonbit_object *parent = mb_hash_table[i].header;
      if (parent == NULL) {
        continue;
      }
      if ((parent->rc & 3u) == MB_BLOCK_KIND_REF_ARRAY) {
        void **elements = (void **)(parent + 1);
        for (uint32_t j = 0; j < parent->meta; j++) {
          if (elements[j] != NULL) {
            uint32_t before = mb_hash_used;
            mb_candidate_add((struct moonbit_object *)elements[j] - 1);
            if (mb_hash_used > before) {
              added = 1;
            }
          }
        }
      } else if ((parent->rc & 3u) == MB_BLOCK_KIND_CLOSURE) {
        uint32_t id = parent->meta;
        if (id < mb_layout_count) {
          struct mb_layout_entry *entry = &mb_layouts[id];
          uint8_t *base = (uint8_t *)(parent + 1);
          for (uint32_t j = 0; j < entry->count; j++) {
            void *child = *(void **)(base + entry->offsets[j]);
            if (child != NULL) {
              uint32_t before = mb_hash_used;
              mb_candidate_add((struct moonbit_object *)child - 1);
              if (mb_hash_used > before) {
                added = 1;
              }
            }
          }
        }
      } else if ((parent->rc & 3u) == MB_BLOCK_KIND_REGULAR &&
                 parent->meta != 0) {
        uint32_t id = parent->meta >> 8;
        if (id < mb_layout_count) {
          struct mb_layout_entry *entry = &mb_layouts[id];
          uint8_t *base = (uint8_t *)(parent + 1);
          for (uint32_t j = 0; j < entry->count; j++) {
            void *child = *(void **)(base + entry->offsets[j]);
            if (child != NULL) {
              uint32_t before = mb_hash_used;
              mb_candidate_add((struct moonbit_object *)child - 1);
              if (mb_hash_used > before) {
                added = 1;
              }
            }
          }
        }
      }
    }
  }

  /* Phase 2: count internal edges. For every candidate, walk its
   * children; each child that is itself a candidate contributes
   * one internal edge to its count. */
  for (uint32_t i = 0; i < mb_hash_cap; i++) {
    if (mb_hash_table[i].header != NULL) {
      mb_visit_children(mb_hash_table[i].header,
                        mb_count_internal_visitor);
    }
  }

  /* Phase 3: free garbage. A candidate is garbage iff every
   * reference it has comes from inside the candidate subgraph
   * (count == internal); a candidate with any external reference
   * is live and is left alone. Every garbage candidate is
   * force-dropped exactly once: the drop decrements each child
   * exactly once, and a child that is itself a garbage candidate
   * keeps count > 0 until its own turn (its other internal
   * edges are still held), so the `processed` guard is the only
   * ordering needed. */
  void **worklist = (void **)malloc(sizeof(void *) * (mb_hash_used > 0
                                                         ? mb_hash_used
                                                         : 1));
  if (worklist == NULL) {
    abort();
  }
  uint32_t work_head = 0;
  uint32_t work_tail = 0;
  for (uint32_t i = 0; i < mb_hash_cap; i++) {
    struct mb_hash_entry *slot = &mb_hash_table[i];
    if (slot->header != NULL) {
      slot->header->rc &= ~(1 << 4);
      if ((slot->header->rc >> MB_RC_COUNT_SHIFT) == slot->internal) {
        worklist[work_tail++] = (void *)(slot->header + 1);
      }
    }
  }
  while (work_head < work_tail) {
    void *payload = worklist[work_head++];
    struct moonbit_object *header = (struct moonbit_object *)payload - 1;
    struct mb_hash_entry *slot = mb_hash_find(header);
    if (slot->header != header || slot->processed) {
      continue; /* already dropped through a parent */
    }
    slot->processed = 1;
    if ((header->rc & 3u) == MB_BLOCK_KIND_CLOSURE) {
      /* A garbage closure environment: drop its counted captures
       * through the registered per-layout helper, which expects
       * count == 1 to drop fields. The shell count is exactly
       * `internal` here (garbage), so reduce it to 1 first; the
       * helper then drops each counted capture exactly once and
       * decrefs the shell to zero. A capture that is itself a
       * garbage candidate keeps a positive count until its own
       * turn only if it still holds other internal edges; the
       * helper frees a capture falling to zero via its own drop
       * path, matching the non-candidate handling below. */
      uint32_t id = header->meta;
      if (id < mb_layout_count && mb_layouts[id].drop_fn != NULL &&
          mb_layouts[id].count > 0) {
        void (*drop_fn)(void *) = mb_layouts[id].drop_fn;
        header->rc = (1 << MB_RC_COUNT_SHIFT) | (header->rc & 31u);
        drop_fn(payload);
        continue;
      }
      /* No counted captures (or no helper): free the shell
       * directly, as for a scalar-only REGULAR object. */
      mb_live_objects--;
      free(header);
      continue;
    }
    /* Snapshot the child pointers before the drop frees this
     * object; the drop path decrements each child exactly once.
     * The snapshot holds at most MB_LAYOUT_MAX_OFFSETS entries
     * (REGULAR layouts) or `meta` entries (REF_ARRAY elements). */
    uint32_t snapshot_cap = (header->rc & 3u) == MB_BLOCK_KIND_REF_ARRAY
                                ? header->meta
                                : MB_LAYOUT_MAX_OFFSETS;
    void **children =
        (void **)malloc(sizeof(void *) * (snapshot_cap > 0 ? snapshot_cap
                                                           : 1));
    if (children == NULL) {
      abort();
    }
    uint32_t child_count = 0;
    if ((header->rc & 3u) == MB_BLOCK_KIND_REF_ARRAY) {
      void **elements = (void **)(header + 1);
      for (uint32_t i = 0; i < header->meta; i++) {
        if (elements[i] != NULL) {
          children[child_count++] = elements[i];
        }
      }
    } else if ((header->rc & 3u) == MB_BLOCK_KIND_REGULAR &&
               header->meta != 0) {
      uint32_t id = header->meta >> 8;
      if (id < mb_layout_count) {
        struct mb_layout_entry *entry = &mb_layouts[id];
        uint8_t *base = (uint8_t *)(header + 1);
        for (uint32_t i = 0; i < entry->count; i++) {
          void *child = *(void **)(base + entry->offsets[i]);
          if (child != NULL) {
            children[child_count++] = child;
          }
        }
      }
    }
    /* Force-drop this node without re-entering the drop helpers:
     * decrement each snapshot child directly (a garbage
     * candidate's count stays above zero until its own turn;
     * a non-candidate child that falls to zero is freed here),
     * then free this shell. Already-processed candidates were
     * freed by their own turn and must not be touched again. */
    for (uint32_t i = 0; i < child_count; i++) {
      struct moonbit_object *child_header =
          (struct moonbit_object *)children[i] - 1;
      if (child_header->rc < 0) {
        continue;
      }
      struct mb_hash_entry *child_slot = mb_hash_find(child_header);
      if (child_slot->header == child_header && child_slot->processed) {
        continue;
      }
      child_header->rc -= 1 << MB_RC_COUNT_SHIFT;
      if ((child_header->rc >> MB_RC_COUNT_SHIFT) == 0 &&
          mb_hash_find(child_header)->header != child_header) {
        mb_drop_object(child_header);
      }
    }
    free(children);
    mb_live_objects--;
    free(header);
  }
  free(worklist);
  free(mb_hash_table);
  mb_hash_table = NULL;
  mb_hash_cap = 0;
  mb_hash_used = 0;
  mb_destroy_root_list(processing);
  mb_collecting = 0;
}

/* `void mb_flush_cycles(void)` — drain every buffered possible
 * root, in case the last collection was suppressed. The
 * acceptance driver calls this before the live-count check so a
 * program whose final cycle was created in the last few
 * allocations still reclaims it. */
void mb_flush_cycles(void) {
  while (mb_cycle.root != NULL) {
    mb_collect_cycles();
  }
}

#if defined(__aarch64__)
extern void mb_flush_cycles(void) __asm__("_mb_flush_cycles");
extern void mb_register_layouts(void) __asm__("_mb_register_layouts");
extern void mb_register_layout(uint32_t, uint32_t, uint32_t *)
    __asm__("_mb_register_layout");
extern void mb_register_layout_drop(uint32_t, void *)
    __asm__("_mb_register_layout_drop");
#endif

/* ------------------------------------------------------------------
 * Environment / file-system subset (vendored runtime, first slice).
 *
 * The vendored `moonbit-native-runtime` sources live in
 * `runtime/upstream/` (env.c, dir.c, utf.c, Apache-2.0) and are
 * bridged to this runtime by `runtime/upstream_shim.c`. Upstream
 * `fs.c` is NOT vendored: its exported entry points are async jobs
 * built on `thread_pool.c` (`moonbit_rt_make_job`,
 * `moonbit_rt_get_current_worker`, the cancellable-region helpers),
 * which would require the epoll/event-bus infrastructure this
 * single-threaded frontend does not have. The synchronous subset
 * below (`mb_fs_read_file` / `mb_fs_write_file` / `mb_fs_exists`)
 * is therefore implemented here directly on libc, mirroring the
 * synchronous `*_sync` helpers inside upstream `fs.c` (openat /
 * access / read / write) without the job layer. See
 * `object-model-design.md` 2.7.
 *
 * Ownership: path/data arguments are fresh owned references handed
 * over by the lowering and are decref'd here after use, as with
 * `mb_parse_*_try`. On I/O failure the fallible entry points
 * return 0 and leave a fresh `Failure` message in
 * `mb_parse_error_msg` (the same single-threaded global the parse
 * failures use); the lowering then routes it through the raise
 * channel exactly like `lower_parse`. The infallible
 * `mb_fs_exists` (core `fs.exists`: `NotFound` maps to `false`)
 * never raises.
 * ------------------------------------------------------------------ */

/* Decode a UTF-16 MoonBit String into a NUL-terminated UTF-8
 * buffer. Returns NULL on allocation failure or an unpaired
 * surrogate. The caller frees the buffer. */
static char *mb_utf16_to_utf8(const uint16_t *s, int32_t len) {
  char *buf = (char *)malloc((size_t)len * 3 + 1);
  if (buf == NULL) {
    return NULL;
  }
  size_t out = 0;
  for (int32_t i = 0; i < len; i++) {
    uint32_t cp = s[i];
    if (cp >= 0xD800 && cp < 0xDC00) {
      if (i + 1 >= len || s[i + 1] < 0xDC00 || s[i + 1] >= 0xE000) {
        free(buf);
        return NULL;
      }
      cp = 0x10000 + ((cp - 0xD800) << 10) + (s[i + 1] - 0xDC00);
      i++;
    } else if (cp >= 0xDC00 && cp < 0xE000) {
      free(buf);
      return NULL;
    }
    if (cp < 0x80) {
      buf[out++] = (char)cp;
    } else if (cp < 0x800) {
      buf[out++] = (char)(0xC0 | (cp >> 6));
      buf[out++] = (char)(0x80 | (cp & 0x3F));
    } else if (cp < 0x10000) {
      buf[out++] = (char)(0xE0 | (cp >> 12));
      buf[out++] = (char)(0x80 | ((cp >> 6) & 0x3F));
      buf[out++] = (char)(0x80 | (cp & 0x3F));
    } else {
      buf[out++] = (char)(0xF0 | (cp >> 18));
      buf[out++] = (char)(0x80 | ((cp >> 12) & 0x3F));
      buf[out++] = (char)(0x80 | ((cp >> 6) & 0x3F));
      buf[out++] = (char)(0x80 | (cp & 0x3F));
    }
  }
  buf[out] = '\0';
  return buf;
}

/* Decode a UTF-8 byte string into a fresh MoonBit String (UTF-16
 * code units), or NULL on an invalid sequence. */
static uint16_t *mb_utf8_to_string(const uint8_t *data, size_t len);

/* `uint16_t *mb_string_from_bytes(const uint8_t *data)` — decode
 * a fresh owned Bytes (UTF-8, header `meta` = length) into a fresh
 * String, decref'ing the Bytes. On an invalid sequence returns a
 * fresh empty String (the `getenv` subset only promises
 * ASCII-faithful values, mirroring `mb_print_string`). */
uint16_t *mb_string_from_bytes(const uint8_t *data) {
  uint16_t *result = NULL;
  if (data != NULL) {
    result = mb_utf8_to_string(data, (size_t)mb_length(data));
  }
  mb_decref((void *)data);
  if (result == NULL) {
    result = mb_string_make_raw(0);
  }
  return result;
}

#if defined(__aarch64__)
extern uint16_t *mb_string_from_bytes(const uint8_t *) __asm__("_mb_string_from_bytes");
#endif

/* Decode a UTF-8 byte string into a fresh MoonBit String (UTF-16
 * code units), or NULL on an invalid sequence. */
static uint16_t *mb_utf8_to_string(const uint8_t *data, size_t len) {
  uint16_t *units = (uint16_t *)malloc((len + 1) * sizeof(uint16_t));
  if (units == NULL) {
    return NULL;
  }
  size_t out = 0;
  size_t i = 0;
  while (i < len) {
    uint8_t b0 = data[i];
    uint32_t cp;
    size_t extra;
    if (b0 < 0x80) {
      cp = b0;
      extra = 0;
    } else if (b0 >= 0xC2 && b0 < 0xE0) {
      cp = b0 & 0x1F;
      extra = 1;
    } else if (b0 >= 0xE0 && b0 < 0xF0) {
      cp = b0 & 0x0F;
      extra = 2;
    } else if (b0 >= 0xF0 && b0 < 0xF5) {
      cp = b0 & 0x07;
      extra = 3;
    } else {
      free(units);
      return NULL;
    }
    if (i + extra > len - 1) {
      free(units);
      return NULL;
    }
    for (size_t j = 1; j <= extra; j++) {
      if (data[i + j] < 0x80 || data[i + j] >= 0xC0) {
        free(units);
        return NULL;
      }
      cp = (cp << 6) | (data[i + j] & 0x3F);
    }
    i += extra + 1;
    if (cp > 0x10FFFF || (cp >= 0xD800 && cp < 0xE000)) {
      free(units);
      return NULL;
    }
    if (cp < 0x10000) {
      units[out++] = (uint16_t)cp;
    } else {
      cp -= 0x10000;
      units[out++] = (uint16_t)(0xD800 + (cp >> 10));
      units[out++] = (uint16_t)(0xDC00 + (cp & 0x3FF));
    }
  }
  uint16_t *payload = mb_string_make_raw((int32_t)out);
  memcpy(payload, units, out * sizeof(uint16_t));
  free(units);
  return payload;
}

static void mb_fs_set_error(const char *what) {
  char buf[256];
  int n = snprintf(buf, sizeof(buf), "%s: %s", what, strerror(errno));
  if (n < 0) {
    n = snprintf(buf, sizeof(buf), "%s", what);
  }
  if (n < 0) {
    mb_parse_error_msg = mb_string_from_ascii("io error", 8);
    return;
  }
  if (n >= (int)sizeof(buf)) {
    n = (int)sizeof(buf) - 1;
  }
  mb_parse_error_msg = mb_string_from_ascii(buf, n);
}

/* `uint8_t *mb_bytes_from_string(const uint16_t *s)` — encode a
 * fresh owned String (UTF-16, header `meta` = length) as fresh
 * UTF-8 Bytes, decref'ing the String. Returns a fresh empty Bytes
 * on an unpaired surrogate. The vendored `moonbit_rt_*_env_var`
 * entry points take UTF-8 Bytes keys/values on non-Windows. */
uint8_t *mb_bytes_from_string(const uint16_t *s) {
  int32_t len = mb_length(s);
  char *utf8 = mb_utf16_to_utf8(s, len);
  mb_decref((void *)s);
  if (utf8 == NULL) {
    return mb_bytes_make_raw(0);
  }
  size_t n = strlen(utf8);
  uint8_t *payload = mb_bytes_make_raw((int32_t)n);
  memcpy(payload, utf8, n);
  free(utf8);
  return payload;
}

#if defined(__aarch64__)
extern uint8_t *mb_bytes_from_string(const uint16_t *) __asm__("_mb_bytes_from_string");
#endif

/* `int32_t mb_fs_read_file(const uint16_t *path, uint16_t **out)` —
 * read the whole file at `path` (UTF-16) into a fresh String
 * (UTF-8 decoded) stored in `*out`; returns 1 on success, 0 with a
 * fresh `Failure` message on failure. `path` is decref'd. */
int32_t mb_fs_read_file(const uint16_t *path, uint16_t **out) {
  int32_t len = mb_length(path);
  char *cpath = mb_utf16_to_utf8(path, len);
  mb_decref((void *)path);
  if (cpath == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid path encoding", 21);
    return 0;
  }
  FILE *f = fopen(cpath, "rb");
  if (f == NULL) {
    int saved_errno = errno;
    free(cpath);
    errno = saved_errno;
    mb_fs_set_error("read_file");
    return 0;
  }
  size_t cap = 4096;
  size_t used = 0;
  uint8_t *data = (uint8_t *)malloc(cap);
  if (data == NULL) {
    fclose(f);
    free(cpath);
    mb_parse_error_msg = mb_string_from_ascii("out of memory", 13);
    return 0;
  }
  for (;;) {
    if (used == cap) {
      cap *= 2;
      uint8_t *grown = (uint8_t *)realloc(data, cap);
      if (grown == NULL) {
        free(data);
        fclose(f);
        free(cpath);
        mb_parse_error_msg = mb_string_from_ascii("out of memory", 13);
        return 0;
      }
      data = grown;
    }
    size_t n = fread(data + used, 1, cap - used, f);
    used += n;
    if (n == 0) {
      if (ferror(f)) {
        int saved_errno = errno;
        free(data);
        fclose(f);
        free(cpath);
        errno = saved_errno;
        mb_fs_set_error("read_file");
        return 0;
      }
      break;
    }
  }
  fclose(f);
  free(cpath);
  uint16_t *result = mb_utf8_to_string(data, used);
  free(data);
  if (result == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid utf-8 in file", 23);
    return 0;
  }
  *out = result;
  return 1;
}

/* `int32_t mb_fs_write_file(const uint16_t *path, const uint8_t *data)`
 * — write the Bytes `data` to `path` (UTF-16), creating or
 * truncating the file; returns 1 on success, 0 with a fresh
 * `Failure` message on failure. Both arguments are decref'd. */
int32_t mb_fs_write_file(const uint16_t *path, const uint8_t *data) {
  int32_t path_len = mb_length(path);
  int32_t data_len = mb_length(data);
  char *cpath = mb_utf16_to_utf8(path, path_len);
  if (cpath == NULL) {
    mb_decref((void *)path);
    mb_decref((void *)data);
    mb_parse_error_msg = mb_string_from_ascii("invalid path encoding", 21);
    return 0;
  }
  FILE *f = fopen(cpath, "wb");
  if (f == NULL) {
    int saved_errno = errno;
    free(cpath);
    mb_decref((void *)path);
    mb_decref((void *)data);
    errno = saved_errno;
    mb_fs_set_error("write_file");
    return 0;
  }
  /* Copy the payload before releasing the caller's references. */
  uint8_t *copy = (uint8_t *)malloc((size_t)data_len > 0 ? (size_t)data_len : 1);
  if (copy == NULL) {
    fclose(f);
    free(cpath);
    mb_decref((void *)path);
    mb_decref((void *)data);
    mb_parse_error_msg = mb_string_from_ascii("out of memory", 13);
    return 0;
  }
  memcpy(copy, data, (size_t)data_len);
  mb_decref((void *)path);
  mb_decref((void *)data);
  size_t written = fwrite(copy, 1, (size_t)data_len, f);
  free(copy);
  int close_errno = 0;
  if (written != (size_t)data_len) {
    close_errno = errno;
  }
  if (fclose(f) != 0 && close_errno == 0) {
    close_errno = errno;
  }
  free(cpath);
  if (close_errno != 0) {
    errno = close_errno;
    mb_fs_set_error("write_file");
    return 0;
  }
  return 1;
}

/* `int32_t mb_fs_exists(const uint16_t *path)` — 1 when `path`
 * exists (mirrors upstream `moonbit_rt_access_sync` with
 * `F_OK` / core `fs.exists` mapping `NotFound` to `false`), 0
 * otherwise. Never fails; `path` is decref'd. */
int32_t mb_fs_exists(const uint16_t *path) {
  int32_t len = mb_length(path);
  char *cpath = mb_utf16_to_utf8(path, len);
  mb_decref((void *)path);
  if (cpath == NULL) {
    return 0;
  }
  int result = access(cpath, F_OK) == 0;
  free(cpath);
  return result;
}

#if defined(__aarch64__)
extern int32_t mb_fs_read_file(const uint16_t *, uint16_t **) __asm__("_mb_fs_read_file");
extern int32_t mb_fs_write_file(const uint16_t *, const uint8_t *) __asm__("_mb_fs_write_file");
extern int32_t mb_fs_exists(const uint16_t *) __asm__("_mb_fs_exists");
#endif
