/*
 * Minimal heap-object runtime for the frontend's Array[Int] / String subset.
 *
 * The object layout mirrors `moonbit-native-runtime` (Apache-2.0,
 * include/moonbit.h): an 8-byte header precedes the payload.
 *
 *   struct moonbit_object { int32_t rc; uint32_t meta; };
 *
 * `rc` low bits: bits 0..1 are the block kind (1 = VAL_ARRAY,
 * 2 = REF_ARRAY), bits 2..4 are reserved for cycle-collection
 * bookkeeping, bits 5..31 are the reference count (count << 5). `meta`
 * is the element length for arrays.
 *
 * Reference counting (see frontend/object-model-design.md): the
 * frontend emits `mb_incref` / `mb_decref` at ownership-transfer
 * points. `mb_decref` to zero frees the object; REF_ARRAY objects
 * first decref each element recursively, so nested reference arrays
 * are released tree-wise. Cycle collection is not implemented: a
 * pure reference cycle would leak (documented limitation). No bounds
 * checking.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct moonbit_object {
  int32_t rc;
  uint32_t meta;
};

#define MB_RC_COUNT_SHIFT 5
#define MB_BLOCK_KIND_VAL_ARRAY 1
#define MB_BLOCK_KIND_REF_ARRAY 2
/* Struct payloads (kind 0, `REGULAR`) and enum payloads (kind 4,
 * tag in `meta`) hold only Int/Bool values in this subset, so the
 * free path needs no child decrefs for them. */

/* Headed-object balance: increments in `mb_alloc`, decrements when a
 * `mb_decref` drops an object to zero. Raw `mb_alloc_raw` blocks have
 * no header and are not counted. Used by the acceptance driver to
 * verify that local bindings are actually released. */
static int64_t mb_live_objects = 0;

#if defined(__aarch64__)
int64_t mb_live_count(void) __asm__("_mb_live_count");
#endif
int64_t mb_live_count(void) {
  return mb_live_objects;
}

static struct moonbit_object *mb_alloc_with_kind(size_t payload_size,
                                                 int32_t len, int32_t kind) {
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

void mb_incref(void *payload) {
  if (payload == NULL) {
    return;
  }
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (header->rc < 0) {
    return; /* static / immortal sentinel */
  }
  header->rc += 1 << MB_RC_COUNT_SHIFT;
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
    mb_drop_object(header);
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
    mb_live_objects--;
    free(header);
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
extern void *mb_alloc_raw(int32_t size) __asm__("_mb_alloc_raw");
extern void mb_abort(void) __asm__("_mb_abort");
extern void *mb_struct_make_raw(int32_t size) __asm__("_mb_struct_make_raw");
extern void *mb_enum_make_raw(int32_t tag, int32_t size)
    __asm__("_mb_enum_make_raw");
extern void mb_incref(void *payload) __asm__("_mb_incref");
extern void mb_decref(void *payload) __asm__("_mb_decref");
extern void mb_decref_shell(void *payload) __asm__("_mb_decref_shell");
extern void mb_print_string(const uint16_t *s) __asm__("_mb_print_string");
extern void mb_println_string(const uint16_t *s)
    __asm__("_mb_println_string");
extern uint16_t *mb_int_to_string(int32_t value)
    __asm__("_mb_int_to_string");
extern int32_t mb_parse_int(const uint16_t *s) __asm__("_mb_parse_int");
extern uint16_t *mb_bool_to_string(int32_t value)
    __asm__("_mb_bool_to_string");
extern void *mb_array_push_int(int32_t *payload, int32_t value)
    __asm__("_mb_array_push_int");
extern void *mb_array_push_bool(uint8_t *payload, int32_t value)
    __asm__("_mb_array_push_bool");
extern void *mb_array_push_ref(void **payload, void *value)
    __asm__("_mb_array_push_ref");
extern void *mb_array_append_int(int32_t *dst, int32_t *src)
    __asm__("_mb_array_append_int");
extern void *mb_array_append_bool(uint8_t *dst, uint8_t *src)
    __asm__("_mb_array_append_bool");
extern void *mb_array_append_ref(void **dst, void **src)
    __asm__("_mb_array_append_ref");
#endif

/* `void *mb_array_make_raw(int32_t len)` -> int32_t[len] payload. */
int32_t *mb_array_make_raw(int32_t len) {
  if (len < 0) {
    abort();
  }
  return (int32_t *)(mb_alloc((size_t)len * sizeof(int32_t), len) + 1);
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

/* `void *mb_struct_make_raw(int32_t size)` -> payload of a headed
 * struct object (kind 0, `meta` unused) with `size` payload bytes. */
void *mb_struct_make_raw(int32_t size) {
  if (size < 0) {
    abort();
  }
  return (void *)(mb_alloc_with_kind((size_t)size, 0, 0) + 1);
}

/* `void *mb_enum_make_raw(int32_t tag, int32_t size)` -> payload of
 * a headed enum object (kind 4) whose `meta` field holds the
 * variant tag and whose payload holds the variant arguments. */
void *mb_enum_make_raw(int32_t tag, int32_t size) {
  if (size < 0 || tag < 0) {
    abort();
  }
  return (void *)(mb_alloc_with_kind((size_t)size, tag, 4) + 1);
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

/* `void *mb_alloc_raw(int32_t size)` -> `size` bytes of uninitialized
 * memory with no object header. Used for closure environment objects
 * (see frontend/object-model-design.md): the frontend stores a function
 * pointer and the captured values into the block itself. Same allocate-
 * only policy as the object constructors above: never freed. */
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
 * plus a trailing newline. */
void mb_println_string(const uint16_t *s) {
  mb_print_string(s);
  fputc('\n', stdout);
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

/* `int32_t mb_parse_int(uint16_t *s)` — parse a decimal Int from `s`
 * (core `String::parse_int`, radix 10; an optional leading '-' is
 * accepted). The caller hands over its owned reference; `s` is
 * decref'd after parsing. Traps via `abort()` on empty input, a
 * non-digit character, or a value outside the i32 range. */
int32_t mb_parse_int(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  int32_t i = 0;
  int32_t neg = 0;
  if (len > 0 && s[0] == '-') {
    neg = 1;
    i = 1;
  }
  if (i >= len) {
    mb_decref((void *)s);
    abort();
  }
  int64_t acc = 0;
  for (; i < len; i++) {
    if (s[i] < '0' || s[i] > '9') {
      mb_decref((void *)s);
      abort();
    }
    acc = acc * 10 + (int64_t)(s[i] - '0');
    if (acc > 2147483648LL) {
      mb_decref((void *)s);
      abort();
    }
  }
  int64_t value = neg ? -acc : acc;
  if (value > INT32_MAX || value < INT32_MIN) {
    mb_decref((void *)s);
    abort();
  }
  mb_decref((void *)s);
  return (int32_t)value;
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
