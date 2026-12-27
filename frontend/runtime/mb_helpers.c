/*
 * Frontend-only C helpers that the official moonbit-native-runtime
 * does not provide (to_string / parse_* / string transforms /
 * array push+append / unsigned div+rem / fmod / file-system
 * subset), plus the small bridges between the generated code and
 * the official runtime entry points:
 *
 *   - `mb_regular_make_raw` / `mb_regular_make_raw_tagged`: allocate
 *     a REGULAR heap object via `moonbit_malloc` and stamp the
 *     official header meta `(INDEXED << 30) | (layout << 8) | tag`.
 *     The generated code passes the flattened `moonbit_layout_table`
 *     index (see `lower_layout_table` in lower.mbt).
 *   - `mb_init_layouts`: install the generated `moonbit_layout_table`
 *     (the flattened static table the official runtime reads).
 *   - `mb_alloc_raw` / `mb_free_raw`: headerless malloc/free blocks
 *     for effect-handler frames (they hold only pointers).
 *   - `mb_abort`: trap for an effect operation raised with no
 *     handler on the handler stack.
 *   - `moonbit_panic`: the official entry point (declared in
 *     runtime.c, defined here so the runtime submodule links without
 *     backtrace.c).
 *
 * AArch64: MoonMIR prefixes every generated symbol with '_', so the
 * generated assembly calls `_mb_*` / `_moonbit_*` names. The
 * definitions in this file keep the plain names; a set of
 * `__asm__("_...")` alias declarations below makes them visible
 * under the prefixed names too (the same technique the old
 * `runtime.c` used for its `mb_*` symbols). The alias list covers
 * every symbol the generated code (or `c/main.c` / `c/test_main.c`
 * on AArch64) calls that is defined in this file or in the
 * runtime submodule sources.
 *
 * Single-threaded, like the rest of the runtime.
 */

#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "moonbit.h"
#include "moonbit_runtime.h"

extern const uint32_t *moonbit_layout_table;
/* Declared only in the submodule's runtime_core.c, not in the public
 * headers. */
extern void *moonbit_malloc_array(enum moonbit_block_kind kind,
                                  int elem_size_shift, int32_t len);
extern uint16_t *moonbit_add_string(uint16_t *s1, uint16_t *s2);
extern uint8_t *moonbit_rt_get_env_var(uint8_t *key, int32_t *exists);
extern void moonbit_rt_set_env_var(uint8_t *key, uint8_t *value);
extern void moonbit_rt_unset_env_var(uint8_t *key);

static int32_t mb_length(const void *payload) {
  return (int32_t)((const struct moonbit_object *)payload - 1)->meta;
}

/* `void *mb_regular_make_raw(int32_t layout_index, int32_t size)` —
 * fresh REGULAR object (rc = 1, kind 0) with meta
 * `(INDEXED << 30) | (layout_index << 8)` (tag 0). The payload is
 * allocated with the official `moonbit_malloc`, whose header already
 * carries the dynamic kind-0 rc; only the meta stamp is written
 * here. Layout entries with no counted children still use INDEXED
 * (the official drop path reads `layout[1] == 0` and frees). */
void *mb_regular_make_raw(int32_t layout_index, int32_t size) {
  if (size < 0 || layout_index < 0) {
    abort();
  }
  void *payload = moonbit_malloc((size_t)size);
  Moonbit_set_meta(Moonbit_object_header(payload),
                   Moonbit_make_regular_object_header(
                       MOONBIT_REGULAR_LAYOUT_CLASS_INDEXED, layout_index,
                       0));
  return payload;
}

/* Tagged variant for enum variants: meta additionally carries the
 * variant tag in the low byte. The layout index is the variant's
 * entry (`base + tag`) in the flattened table. */
void *mb_regular_make_raw_tagged(int32_t layout_index, int32_t tag,
                                 int32_t size) {
  if (size < 0 || tag < 0 || layout_index < 0) {
    abort();
  }
  void *payload = moonbit_malloc((size_t)size);
  Moonbit_set_meta(Moonbit_object_header(payload),
                   Moonbit_make_regular_object_header(
                       MOONBIT_REGULAR_LAYOUT_CLASS_INDEXED, layout_index,
                       tag));
  return payload;
}

/* `void *mb_ref_valtype_array_make_raw(int32_t len, int32_t elem_size,
 * int32_t elem_header)` — allocate a REF_VALTYPE_ARRAY (kind 3)
 * object with the extended header layout of
 * `struct moonbit_valtype_array_header` in moonbit.h: 8 bytes of
 * `elem_header` + padding, then the normal `moonbit_object` header
 * with kind 3 and `meta = len`, then `len` tightly packed elements
 * of `elem_size` bytes. Mirrors `moonbit_make_ref_valtype_array_raw`
 * in the runtime submodule (which the frontend cannot call through
 * the generated runtime decl table without duplicating its
 * signature); the payload pointer returned points past the array
 * header, so `Moonbit_valtype_header(payload)` recovers the
 * extended header. The caller stores the elements itself. */
void *mb_ref_valtype_array_make_raw(int32_t len, int32_t elem_size,
                                    int32_t elem_header) {
  if (len < 0 || elem_size <= 0) {
    abort();
  }
  if (len == 0) {
    /* The runtime's empty singleton carries the kind-3 header; the
     * frontend only lowers non-empty literals through this helper,
     * but keep the shape total. */
    static struct {
      int32_t rc;
      uint32_t meta;
      uint32_t elem_header;
      uint32_t padding;
      struct moonbit_object array_header;
      uint8_t data[];
    } empty_ref_valtype_array_object = {
        Moonbit_make_static_rc(moonbit_BLOCK_KIND_REF_VALTYPE_ARRAY), 0,
        0, 0, {Moonbit_make_static_rc(moonbit_BLOCK_KIND_REF_VALTYPE_ARRAY), 0}};
    return empty_ref_valtype_array_object.data;
  }
  size_t const total_size =
      (size_t)len * (size_t)elem_size +
      sizeof(struct moonbit_valtype_array_header);
  struct moonbit_object *obj = (struct moonbit_object *)MOONBIT_MALLOC_RAW(
      total_size);
  *(uint64_t *)obj = (uint64_t)elem_header;
  obj = (struct moonbit_object *)(((uint64_t *)obj) + 1);
  Moonbit_init_dynamic_rc(obj, moonbit_BLOCK_KIND_REF_VALTYPE_ARRAY);
  Moonbit_set_meta(obj, (uint32_t)len);
  return (void *)(obj + 1);
}

/* `void mb_init_layouts(const uint32_t *table)` — install the
 * flattened layout table generated by the frontend. Must run before
 * the first generated function allocates a struct/enum/tuple/view/
 * container/closure-environment object (the acceptance drivers call
 * it before `mb_init_top_lets`). */
void mb_init_layouts(const uint32_t *table) { moonbit_layout_table = table; }

_Noreturn void moonbit_panic(void) {
  fflush(stdout);
  fprintf(stderr, "PanicError\n");
  abort();
}

_Noreturn void mb_abort(void) { abort(); }

/* `void *mb_alloc_raw(int32_t size)` — `size` bytes of uninitialized
 * memory with no object header (effect handler frames only). */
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

void mb_free_raw(void *block) { free(block); }

/* String comparison (shortlex on UTF-16 code units, core `Compare`
 * for `String`): the shorter string is smaller first, then the first
 * differing code unit decides. */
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

/* Unsigned division / remainder helpers. MoonMIR lowers both
 * `UDiv`/`URem` and `SDiv`/`SRem` to the same signed `Div`/`Rem`,
 * so unsigned division must go through C, where `/` and `%` on
 * `uint32_t` / `uint64_t` are unsigned. A zero divisor traps via
 * `abort()`, matching core's program-error treatment. */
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

/* Float remainder helpers. MoonMIR's riscv64 and aarch64 backends
 * translate `FRem` but emit no `frem` instruction, so Float/Double
 * `%` goes through C `fmod` (the same result core's `%` produces:
 * f64 remainder, rounded to Float for the f32 case). */
float mb_fmod32(float a, float b) { return (float)fmod((double)a, (double)b); }
double mb_fmod64(double a, double b) { return fmod(a, b); }

/* Leading/trailing-zero counts and popcount for the inline
 * `= "%i32_clz"` / `"%i32_ctz"` / `"%i32_popcnt"` (and i64/u32/u64)
 * primitives. Plain shifts only — no `__builtin_*` dependency, so
 * the helpers compile under every cross compiler. Results follow
 * the argument widths: 32 for the i32 helpers, 64 for the i64
 * helpers, and `0` counts as 32/64. */
int32_t mb_clz32(int32_t a) {
  uint32_t x = (uint32_t)a;
  if (x == 0) return 32;
  int32_t n = 0;
  if (x <= 0xFFFFu) { n += 16; x <<= 16; }
  if (x <= 0xFFu) { n += 8; x <<= 8; }
  if (x <= 0xFu) { n += 4; x <<= 4; }
  if (x <= 0x3u) { n += 2; x <<= 2; }
  if (x <= 0x1u) { n += 1; }
  return n;
}
int32_t mb_clz64(int64_t a) {
  uint64_t x = (uint64_t)a;
  if (x == 0) return 64;
  int32_t n = 0;
  if (x <= 0xFFFFFFFFull) { n += 32; x <<= 32; }
  if (x <= 0xFFFFull) { n += 16; x <<= 16; }
  if (x <= 0xFFull) { n += 8; x <<= 8; }
  if (x <= 0xFull) { n += 4; x <<= 4; }
  if (x <= 0x3ull) { n += 2; x <<= 2; }
  if (x <= 0x1ull) { n += 1; }
  return n;
}
int32_t mb_ctz32(int32_t a) {
  uint32_t x = (uint32_t)a;
  if (x == 0) return 32;
  int32_t n = 0;
  if ((x & 0xFFFFu) == 0) { n += 16; x >>= 16; }
  if ((x & 0xFFu) == 0) { n += 8; x >>= 8; }
  if ((x & 0xFu) == 0) { n += 4; x >>= 4; }
  if ((x & 0x3u) == 0) { n += 2; x >>= 2; }
  if ((x & 0x1u) == 0) { n += 1; }
  return n;
}
int32_t mb_ctz64(int64_t a) {
  uint64_t x = (uint64_t)a;
  if (x == 0) return 64;
  int32_t n = 0;
  if ((x & 0xFFFFFFFFull) == 0) { n += 32; x >>= 32; }
  if ((x & 0xFFFFull) == 0) { n += 16; x >>= 16; }
  if ((x & 0xFFull) == 0) { n += 8; x >>= 8; }
  if ((x & 0xFull) == 0) { n += 4; x >>= 4; }
  if ((x & 0x3ull) == 0) { n += 2; x >>= 2; }
  if ((x & 0x1ull) == 0) { n += 1; }
  return n;
}
int32_t mb_popcnt32(int32_t a) {
  uint32_t x = (uint32_t)a;
  int32_t n = 0;
  while (x != 0) { n += (int32_t)(x & 1u); x >>= 1; }
  return n;
}
int32_t mb_popcnt64(int64_t a) {
  uint64_t x = (uint64_t)a;
  int32_t n = 0;
  while (x != 0) { n += (int32_t)(x & 1ull); x >>= 1; }
  return n;
}

/* `double mb_sqrt64(double)` for the inline `"%f64_sqrt"`
 * primitive (MoonLLVM has no `createSqrt`). */
double mb_sqrt64(double a) { return sqrt(a); }

/* `uint16_t *mb_string_repeat(const uint16_t *s, int32_t n)` for
 * the inline `"%string.repeat"` primitive: core `String::repeat`
 * (`builtin/string_methods.mbt`). The result is a fresh owned
 * String holding `s` concatenated `n` times; `n < 0` and a
 * product overflow abort like core. The input reference is
 * consumed (decref'd) exactly once. */
uint16_t *mb_string_repeat(const uint16_t *s, int32_t n) {
  if (n < 0) {
    abort();
  }
  int32_t len = mb_length(s);
  if (len != 0 && n != 0 && len * n / n != len) {
    abort();
  }
  uint16_t *payload = moonbit_make_string_raw(len * n);
  for (int32_t i = 0; i < n; i++) {
    memcpy(payload + (size_t)i * (size_t)len, s, (size_t)len * sizeof(uint16_t));
  }
  moonbit_decref((void *)s);
  return payload;
}

/* `uint16_t *mb_string_escape(const uint16_t *s, int32_t quote)`
 * for the `"%string.escape"` primitive: core `String::escape`
 * (`builtin/show.mbt`), the scalar `StringView::escape_to` rules
 * per UTF-16 code unit — `"` and `\` are backslash-escaped, `\n`,
 * `\r`, `\b`, `\t` use their named escapes, other code units
 * below U+0020 use `\u{hex}`, and everything else passes through
 * unchanged; `quote` wraps the result in double quotes. The
 * input reference is consumed (decref'd) exactly once. */
uint16_t *mb_string_escape(const uint16_t *s, int32_t quote) {
  int32_t len = mb_length(s);
  /* Worst case: every code unit becomes a 6-unit `\u{hex}`. */
  uint16_t *payload = moonbit_make_string_raw(quote ? 6 * len + 2 : 6 * len);
  int32_t out = 0;
  if (quote) {
    payload[out++] = '"';
  }
  for (int32_t i = 0; i < len; i++) {
    uint16_t c = s[i];
    const char *named = NULL;
    if (c == '\n') {
      named = "\\n";
    } else if (c == '\r') {
      named = "\\r";
    } else if (c == '\b') {
      named = "\\b";
    } else if (c == '\t') {
      named = "\\t";
    }
    if (named != NULL) {
      payload[out++] = '\\';
      payload[out++] = (uint16_t)named[1];
    } else if (c == '"' || c == '\\') {
      payload[out++] = '\\';
      payload[out++] = c;
    } else if (c < 0x20) {
      /* `\u{hex}`: lowercase hex, no padding (matches
       * `code.to_byte().to_hex()`). */
      char hex[8];
      int n = 0;
      int v = c;
      if (v == 0) {
        hex[n++] = '0';
      }
      char rev[8];
      int r = 0;
      while (v != 0) {
        int d = v & 0xF;
        rev[r++] = (char)(d < 10 ? '0' + d : 'a' + d - 10);
        v >>= 4;
      }
      while (r > 0) {
        hex[n++] = rev[--r];
      }
      payload[out++] = '\\';
      payload[out++] = 'u';
      payload[out++] = '{';
      for (int k = 0; k < n; k++) {
        payload[out++] = (uint16_t)hex[k];
      }
      payload[out++] = '}';
    } else {
      payload[out++] = c;
    }
  }
  if (quote) {
    payload[out++] = '"';
  }
  moonbit_decref((void *)s);
  return payload;
}

/* `uint16_t *mb_char_escape(int32_t code, int32_t quote)` for the
 * `"%char.escape"` primitive: core `Char::escape`
 * (`builtin/char.mbt`). `'` and `\` are backslash-escaped, `\n`,
 * `\r`, `\b`, `\t` use their named escapes, printable ASCII
 * (`' '`..`'~'`) passes through, and any other code point uses
 * `\u{hex}` unless it is printable — approximated here by the
 * C0/C1 control ranges, since the full Unicode printable table
 * is not available in this helper. `quote` wraps the result in
 * single quotes. */
uint16_t *mb_char_escape(int32_t code, int32_t quote) {
  /* `\u{10ffff}` is the longest escape (10 units). */
  uint16_t *payload = moonbit_make_string_raw(quote ? 12 : 10);
  int32_t out = 0;
  if (quote) {
    payload[out++] = '\'';
  }
  const char *named = NULL;
  if (code == '\n') {
    named = "\\n";
  } else if (code == '\r') {
    named = "\\r";
  } else if (code == '\b') {
    named = "\\b";
  } else if (code == '\t') {
    named = "\\t";
  }
  if (named != NULL) {
    payload[out++] = '\\';
    payload[out++] = (uint16_t)named[1];
  } else if (code == '\'' || code == '\\') {
    payload[out++] = '\\';
    payload[out++] = (uint16_t)code;
  } else if (code >= ' ' && code <= '~') {
    payload[out++] = (uint16_t)code;
  } else if (code < 0x20 || (code >= 0x7F && code <= 0x9F)) {
    char hex[8];
    int n = 0;
    int v = code;
    if (v == 0) {
      hex[n++] = '0';
    }
    char rev[8];
    int r = 0;
    while (v != 0) {
      int d = v & 0xF;
      rev[r++] = (char)(d < 10 ? '0' + d : 'a' + d - 10);
      v >>= 4;
    }
    while (r > 0) {
      hex[n++] = rev[--r];
    }
    payload[out++] = '\\';
    payload[out++] = 'u';
    payload[out++] = '{';
    for (int k = 0; k < n; k++) {
      payload[out++] = (uint16_t)hex[k];
    }
    payload[out++] = '}';
  } else {
    payload[out++] = (uint16_t)code;
  }
  if (quote) {
    payload[out++] = '\'';
  }
  return payload;
}

/* `int32_t mb_string_unsafe_char_at(uint16_t *, int32_t)` for
 * the inline `"%string.unsafe_char_at"` primitive: the
 * unchecked code point at a UTF-16 index, joining a
 * leading+trailing surrogate pair (core `String::unsafe_char_at`
 * via `code_point_of_surrogate_pair`). Out-of-range access is
 * UB, matching core's `#unsafe` contract. */
int32_t mb_string_unsafe_char_at(const uint16_t *s, int32_t index) {
  uint16_t c1 = s[index];
  if (c1 >= 0xD800 && c1 <= 0xDBFF) {
    uint16_t c2 = s[index + 1];
    return (int32_t)((c1 - 0xD800) * 0x400 + (c2 - 0xDC00) + 0x10000);
  }
  return (int32_t)c1;
}

/* `int32_t mb_string_char_length(uint16_t *)` for the inline
 * `"%string.char_length"` primitive: the whole-string form of
 * core `String::char_length` (start 0, end length). A
 * leading+trailing surrogate pair counts as one code point; a
 * leading surrogate followed (in range) by any other unit aborts
 * with the same message as core, and every other unit (including a
 * lone trailing surrogate or a leading surrogate as the last unit)
 * counts as one. */
int32_t mb_string_char_length(const uint16_t *s) {
  int32_t len = mb_length(s);
  int32_t count = 0;
  for (int32_t i = 0; i < len; ) {
    uint16_t c1 = s[i];
    if (c1 >= 0xD800 && c1 <= 0xDBFF && i + 1 < len) {
      uint16_t c2 = s[i + 1];
      if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
        count++;
        i += 2;
        continue;
      }
      fprintf(stderr, "invalid surrogate pair\n");
      abort();
    }
    count++;
    i++;
  }
  return count;
}

/* `double mb_floor64(double)` for the inline `"%f64_floor"`
 * primitive (MoonMIR has no floor IR builder). */
double mb_floor64(double a) { return floor(a); }

/* `double mb_pow64(double, double)` for the inline `"%f64.pow"`
 * primitive (core `Double::pow`, the fdlibm port). The C library
 * `pow` implements the same IEEE 754 semantics. */
double mb_pow64(double a, double b) { return pow(a, b); }

/* Batch-2 v128 float unary helpers: MoonLLVM has no ceil/floor/
 * nearest/trunc/sqrt IR builders for either width (the f64 sqrt
 * and floor twins above exist for the scalar `%f64_*` prims).
 * `nearest` is round-half-to-even (`nearbyint`); `trunc` rounds
 * toward zero. NaN and infinities pass through unchanged, as the
 * C functions preserve them. */
float mb_sqrt32(float a) { return sqrtf(a); }
float mb_floor32(float a) { return floorf(a); }
float mb_ceil32(float a) { return ceilf(a); }
double mb_ceil64(double a) { return ceil(a); }
float mb_trunc32(float a) { return truncf(a); }
double mb_trunc64(double a) { return trunc(a); }
float mb_nearest32(float a) { return nearbyintf(a); }
double mb_nearest64(double a) { return nearbyint(a); }

/* `uint64_t mb_f64_to_u64(double)` for the inline `"%f64.to_u64"`
 * primitive (the riscv64 backend has no `FPToUI(64,64)` cast).
 * Plain C conversion: out-of-range/NaN inputs are the caller's
 * responsibility (the saturating variant guards them in IR). */
uint64_t mb_f64_to_u64(double a) { return (uint64_t)a; }

/* `int mb_bytes_equal(uint8_t *a, uint8_t *b)` — byte-wise
 * equality of two `Bytes` payloads (both owned references; the
 * caller drops them). */
int mb_bytes_equal(const uint8_t *a, const uint8_t *b) {
  int32_t len_a = mb_length(a);
  int32_t len_b = mb_length(b);
  if (len_a != len_b) return 0;
  for (int32_t i = 0; i < len_a; i++) {
    if (a[i] != b[i]) return 0;
  }
  return 1;
}

/* Synthesized-`Hasher` support (the frontend synthesizes core
 * `builtin/hasher.mbt`'s `Hasher` struct and combine methods when a
 * package uses them; see `builtin_hasher_funcs` in typecheck.mbt).
 * The `acc` field is a single `uint32_t` at payload offset 0, so
 * these helpers take the `Hasher` payload pointer directly and
 * mutate `acc` in place. The arithmetic mirrors core's
 * `consume4_acc` / `consume1` / `avalanche_acc` exactly. */
static uint32_t mb_hasher_rotl(uint32_t x, int r) {
  return (x << r) | (x >> (32 - r));
}
static uint32_t mb_hasher_consume4_acc(uint32_t acc, uint32_t input) {
  return mb_hasher_rotl(acc + input * 0xC2B2AE3Du, 17) * 0x27D4EB2Fu;
}
static uint32_t mb_hasher_consume1(uint32_t acc, uint8_t input) {
  return mb_hasher_rotl(acc + (uint32_t)input * 0x165667B1u, 11) * 0x9E3779B1u;
}

/* `void mb_hasher_combine_bytes(uint32_t *acc, const uint8_t *bytes)`
 * — core `Hasher::combine_bytes`: full 4-byte little-endian
 * chunks go through `consume4`, a trailing 1–3 bytes go through
 * `consume1` one at a time. */
void mb_hasher_combine_bytes(uint32_t *acc, const uint8_t *bytes) {
  int32_t len = mb_length(bytes);
  int32_t i = 0;
  for (; i + 4 <= len; i += 4) {
    uint32_t word = (uint32_t)bytes[i] | ((uint32_t)bytes[i + 1] << 8) |
                    ((uint32_t)bytes[i + 2] << 16) |
                    ((uint32_t)bytes[i + 3] << 24);
    *acc = mb_hasher_consume4_acc(*acc, word);
  }
  for (; i < len; i++) {
    *acc = mb_hasher_consume1(*acc, bytes[i]);
  }
}

/* `void mb_hasher_combine_string(uint32_t *acc, const uint16_t *s)`
 * — core `Hasher::combine_string`: each UTF-16 code unit goes
 * through `combine_uint` (an `acc += 4` bump plus `consume4`). */
void mb_hasher_combine_string(uint32_t *acc, const uint16_t *s) {
  int32_t len = mb_length(s);
  for (int32_t i = 0; i < len; i++) {
    *acc += 4u;
    *acc = mb_hasher_consume4_acc(*acc, (uint32_t)s[i]);
  }
}

/* `int32_t mb_hasher_finalize(uint32_t acc)` — core
 * `finalize_acc` / `avalanche_acc`, reinterpreted as `Int32`. */
int32_t mb_hasher_finalize(uint32_t acc) {
  acc ^= acc >> 15;
  acc *= 0x85EBCA77u;
  acc ^= acc >> 13;
  acc *= 0xC2B2AE3Du;
  acc ^= acc >> 16;
  return (int32_t)acc;
}

/* Refcount raw-rc classification, mirroring the official runtime
 * (`runtime_core.c` / `runtime.c`): the count occupies the upper bits
 * of `rc` shifted by MOONBIT_RC_COUNT_SHIFT, so a raw rc of
 * `1 << MOONBIT_RC_COUNT_SHIFT` decodes to count 1 (unique) and
 * `2 << MOONBIT_RC_COUNT_SHIFT` decodes to count 2 (shared). Only a
 * unique shell may be dropped directly; a shared shell still has other
 * owners, so it must be released with `moonbit_decref` (which only
 * decrements the count) after any transferred elements have been
 * retained. The static singletons (empty arrays) decode to count -1,
 * i.e. a negative raw rc, and are never heap shells. */
#define MB_RC_UNIT ((int32_t)(1u << MOONBIT_RC_COUNT_SHIFT))
#define mb_raw_rc_is_dynamic(rc) ((int32_t)(rc) >= MB_RC_UNIT)
#define mb_raw_rc_is_shared(rc) ((int32_t)(rc) >= (MB_RC_UNIT * 2))

/* Grow `payload` (VAL_ARRAY or REF_ARRAY) to `new_len` and return the
 * new array, transferring the old elements. Takes ownership of the
 * caller's owned reference to `payload`. For REF_ARRAY the old shell
 * is released with `moonbit_decref` after the transferred elements
 * have been retained (shared shell) or their slots nulled (unique
 * shell, so the drop sees no children); for VAL_ARRAY the old shell
 * is decref'd (it holds no children). */
static void *mb_grow_array(void *payload, int32_t new_len, int32_t kind,
                           size_t elem_size) {
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  int32_t old_len = header->meta;
  void *new_payload;
  if (kind == moonbit_BLOCK_KIND_REF_ARRAY) {
    new_payload = moonbit_make_ref_array_raw(new_len);
    memcpy(new_payload, payload, (size_t)old_len * sizeof(void *));
    if (mb_raw_rc_is_shared(header->rc)) {
      /* Another owner still holds this shell: retain every element
       * in the new array, then drop only our reference. Freeing the
       * shell here (the old `>= MB_RC_UNIT` test) would free memory
       * the other owner still reads. */
      for (int32_t i = 0; i < old_len; i++) {
        if (((void **)payload)[i]) moonbit_incref(((void **)payload)[i]);
      }
      moonbit_decref(payload);
    } else if (mb_raw_rc_is_dynamic(header->rc)) {
      /* Unique shell: the elements move into the new array, so null
       * the old slots before decref'ing — the drop path walks every
       * slot and must not see the transferred elements again. */
      for (int32_t i = 0; i < old_len; i++) {
        ((void **)payload)[i] = NULL;
      }
      moonbit_decref(payload);
    }
    /* Static singleton (negative raw rc): nothing to release. */
  } else {
    new_payload = moonbit_malloc_array((enum moonbit_block_kind)kind,
                                       elem_size == 1 ? 0 : elem_size == 2 ? 1
                                                     : elem_size == 4 ? 2
                                                     : elem_size == 8 ? 3
                                                                      : 0,
                                       new_len);
    memcpy(new_payload, payload, (size_t)old_len * elem_size);
    moonbit_decref(payload);
  }
  return new_payload;
}

#define MB_ARRAY_PUSH(name, elem_ty, val_ty)                                  \
  void *name(elem_ty *payload, val_ty value) {                                \
    int32_t len = mb_length(payload);                                         \
    elem_ty *new_payload = (elem_ty *)mb_grow_array(payload, len + 1,          \
                                                    moonbit_BLOCK_KIND_VAL_ARRAY, \
                                                    sizeof(elem_ty));           \
    new_payload[len] = value;                                                 \
    return new_payload;                                                       \
  }

MB_ARRAY_PUSH(mb_array_push_int, int32_t, int32_t)
MB_ARRAY_PUSH(mb_array_push_int64, int64_t, int64_t)
MB_ARRAY_PUSH(mb_array_push_float, float, float)
MB_ARRAY_PUSH(mb_array_push_double, double, double)

/* Bool variant: elements stored as one byte, 0/1. */
void *mb_array_push_bool(uint8_t *payload, int32_t value) {
  int32_t len = mb_length(payload);
  uint8_t *new_payload = (uint8_t *)mb_grow_array(
      payload, len + 1, moonbit_BLOCK_KIND_VAL_ARRAY, sizeof(uint8_t));
  new_payload[len] = value ? 1 : 0;
  return new_payload;
}

/* Reference variant: `value` is an owned reference transferred into
 * the new array. */
void *mb_array_push_ref(void **payload, void *value) {
  int32_t len = mb_length(payload);
  void **new_payload = (void **)mb_grow_array(
      payload, len + 1, moonbit_BLOCK_KIND_REF_ARRAY, sizeof(void *));
  new_payload[len] = value;
  return new_payload;
}

/* Kind-3 (REF_VALTYPE_ARRAY) element helpers for struct arrays:
 * elements are stored inline and their counted children are walked
 * through the element layout stamped in the extended header. The
 * layout word is `[(layout_index & MASK) << 8] | (INDEXED << 30)`. */
static uint32_t const *mb_ref_valtype_elem_layout(void *buf) {
  uint32_t elem_header = Moonbit_valtype_header(buf)->elem_header;
  uint32_t index = (elem_header >> MOONBIT_REGULAR_LAYOUT_INDEX_SHIFT) &
                   MOONBIT_REGULAR_LAYOUT_INDEX_MASK;
  return moonbit_layout_table + index;
}

static void mb_incref_ref_valtype_elem(void *elem) {
  uint32_t const *layout = mb_ref_valtype_elem_layout(elem);
  for (uint32_t i = 0; i < layout[1]; i++) {
    uint32_t desc = layout[i + 2];
    if (desc & 1u) continue; /* venum: never emitted by this frontend */
    void **child = (void **)((uint8_t *)elem + (desc >> 1) * sizeof(uint32_t));
    if (*child) moonbit_incref(*child);
  }
}

static void mb_null_ref_valtype_elem(void *elem) {
  uint32_t const *layout = mb_ref_valtype_elem_layout(elem);
  for (uint32_t i = 0; i < layout[1]; i++) {
    uint32_t desc = layout[i + 2];
    if (desc & 1u) continue;
    void **child = (void **)((uint8_t *)elem + (desc >> 1) * sizeof(uint32_t));
    *child = NULL;
  }
}

/* Grow a kind-3 payload to `new_len`, transferring the old
 * elements. Takes ownership of the caller's reference to `buf`. */
static void *mb_grow_ref_valtype_array(void *buf, int32_t new_len,
                                       int32_t elem_size, uint32_t elem_header) {
  struct moonbit_object *header = (struct moonbit_object *)buf - 1;
  int32_t old_len = (int32_t)header->meta;
  void *new_buf = mb_ref_valtype_array_make_raw(new_len, elem_size, elem_header);
  memcpy(new_buf, buf, (size_t)old_len * (size_t)elem_size);
  if (mb_raw_rc_is_shared(header->rc)) {
    for (int32_t i = 0; i < old_len; i++) {
      mb_incref_ref_valtype_elem((uint8_t *)buf + (size_t)i * (size_t)elem_size);
    }
    moonbit_decref(buf);
  } else if (mb_raw_rc_is_dynamic(header->rc)) {
    for (int32_t i = 0; i < old_len; i++) {
      mb_null_ref_valtype_elem((uint8_t *)buf + (size_t)i * (size_t)elem_size);
    }
    moonbit_decref(buf);
  }
  return new_buf;
}

/* In-place push for the `Array[T]` `{ buf, len }` shell: appends
 * the element at `value_slot` (storage of `elem_size` bytes; for
 * reference elements a pointer-sized slot holding the owned
 * reference) to the shell's backing payload and updates the
 * shell's `len` field in place, so every alias of the shell
 * observes the push. `shell` is a borrowed reference to the shell
 * object (ownership stays with the caller's binding); `elem_kind`
 * is 2 for reference elements, 1 for value elements, and 3 for
 * inline struct elements stored in a kind-3 payload.
 *
 * When the backing payload is uniquely owned (raw rc decodes to a
 * single reference) and its capacity already covers `len + 1`
 * (header `meta` >= `len + 1`), the element is written directly
 * and only `len` advances. Otherwise a fresh payload of `len + 1`
 * is allocated, the old elements are copied (retaining reference
 * elements when the old shell is shared, per `mb_grow_array`'s
 * rule), the old payload is released, and the shell's `buf` is
 * repointed. The shell's own rc is untouched: aliases keep their
 * reference to the same shell object. */
void mb_array_push_inplace(void *shell, void *value_slot, int32_t elem_kind,
                           int32_t elem_size) {
  void **shell_buf = (void **)shell;
  int32_t *shell_len = (int32_t *)((uint8_t *)shell + sizeof(void *));
  void *buf = *shell_buf;
  int32_t len = *shell_len;
  struct moonbit_object *buf_header = (struct moonbit_object *)buf - 1;
  int32_t capacity = (int32_t)buf_header->meta;
  if (elem_kind == 3) {
    /* Inline struct elements: the slot holds a copy of the struct
     * payload whose counted children are owned by the caller. The
     * pushed copy takes ownership of them; the caller's struct
     * object is dropped by the caller afterwards. */
    if (mb_raw_rc_is_dynamic(buf_header->rc) &&
        !mb_raw_rc_is_shared(buf_header->rc) && capacity > len) {
      memcpy((uint8_t *)buf + (size_t)len * (size_t)elem_size, value_slot,
             (size_t)elem_size);
      *shell_len = len + 1;
      return;
    }
    void *new_buf = mb_grow_ref_valtype_array(
        buf, len + 1, elem_size, Moonbit_valtype_header(buf)->elem_header);
    memcpy((uint8_t *)new_buf + (size_t)len * (size_t)elem_size, value_slot,
           (size_t)elem_size);
    *shell_buf = new_buf;
    *shell_len = len + 1;
    return;
  }
  if (mb_raw_rc_is_dynamic(buf_header->rc) &&
      !mb_raw_rc_is_shared(buf_header->rc) && capacity > len) {
    /* Unique payload with spare capacity: write in place. */
    memcpy((uint8_t *)buf + (size_t)len * (size_t)elem_size, value_slot,
           (size_t)elem_size);
    *shell_len = len + 1;
    return;
  }
  int32_t kind = elem_kind == 2 ? moonbit_BLOCK_KIND_REF_ARRAY
                                : moonbit_BLOCK_KIND_VAL_ARRAY;
  void *new_buf = mb_grow_array(buf, len + 1, kind, (size_t)elem_size);
  /* `mb_grow_array` released the caller's reference to the old
   * payload, but the shell still pointed at it; repoint now. */
  memcpy((uint8_t *)new_buf + (size_t)len * (size_t)elem_size, value_slot,
         (size_t)elem_size);
  *shell_buf = new_buf;
  *shell_len = len + 1;
}

/* In-place append for the `Array[T]` `{ buf, len }` shell: the
 * elements of the owned `other` shell are copied after the
 * receiver shell's elements, the receiver's `buf`/`len` are
 * updated in place (aliases observe the result), and the `other`
 * shell is released. `other` is an owned reference handed over by
 * the caller. `elem_kind` is 2 for reference elements and 1 for
 * value elements.
 *
 * When the receiver's payload is uniquely owned and its capacity
 * covers the combined length, the elements are written directly.
 * Otherwise a fresh payload of the combined length is allocated,
 * both element ranges are copied (reference elements of a shared
 * receiver payload are retained for the new copy; a shared `other`
 * payload's elements are retained for every copy), and the old
 * receiver payload is released. */
void mb_array_append_inplace(void *shell, void *other, int32_t elem_kind,
                             int32_t elem_size) {
  void **shell_buf = (void **)shell;
  int32_t *shell_len = (int32_t *)((uint8_t *)shell + sizeof(void *));
  void **other_buf = (void **)other;
  int32_t *other_len = (int32_t *)((uint8_t *)other + sizeof(void *));
  void *dst_buf = *shell_buf;
  void *src_buf = *other_buf;
  int32_t dst_len = *shell_len;
  int32_t src_len = *other_len;
  struct moonbit_object *dst_header = (struct moonbit_object *)dst_buf - 1;
  if (elem_kind == 3) {
    /* Inline struct elements in kind-3 payloads. `other` (and the
     * receiver's own payload when self-appending) keeps its element
     * references: copies into the fresh payload retain them, and
     * dropping `other` releases the source payload's reference. */
    int32_t total = dst_len + src_len;
    void *new_buf = mb_ref_valtype_array_make_raw(
        total, elem_size, Moonbit_valtype_header(dst_buf)->elem_header);
    memcpy(new_buf, dst_buf, (size_t)dst_len * (size_t)elem_size);
    memcpy((uint8_t *)new_buf + (size_t)dst_len * (size_t)elem_size, src_buf,
           (size_t)src_len * (size_t)elem_size);
    for (int32_t i = 0; i < dst_len; i++) {
      mb_incref_ref_valtype_elem((uint8_t *)dst_buf +
                                 (size_t)i * (size_t)elem_size);
    }
    for (int32_t i = 0; i < src_len; i++) {
      mb_incref_ref_valtype_elem((uint8_t *)src_buf +
                                 (size_t)i * (size_t)elem_size);
    }
    if (mb_raw_rc_is_dynamic(dst_header->rc) &&
        !mb_raw_rc_is_shared(dst_header->rc)) {
      for (int32_t i = 0; i < dst_len; i++) {
        mb_null_ref_valtype_elem((uint8_t *)dst_buf +
                                 (size_t)i * (size_t)elem_size);
      }
    }
    moonbit_decref(dst_buf);
    moonbit_decref(other);
    *shell_buf = new_buf;
    *shell_len = total;
    return;
  }
  if (dst_buf == src_buf) {
    /* Self-append (`xs.append(xs)`): every element is copied
     * twice into the new payload and the single shell's `buf`
     * reference is replaced; `other` is the same shell object. */
    int32_t total = dst_len * 2;
    int32_t kind = elem_kind == 2 ? moonbit_BLOCK_KIND_REF_ARRAY
                                  : moonbit_BLOCK_KIND_VAL_ARRAY;
    void *new_buf = moonbit_malloc_array(
        kind, elem_size == 1 ? 0 : elem_size == 2 ? 1
                             : elem_size == 4 ? 2
                             : elem_size == 8 ? 3 : 0, total);
    memcpy(new_buf, dst_buf, (size_t)dst_len * (size_t)elem_size);
    memcpy((uint8_t *)new_buf + (size_t)dst_len * (size_t)elem_size,
           dst_buf, (size_t)dst_len * (size_t)elem_size);
    if (elem_kind == 2) {
      for (int32_t i = 0; i < dst_len; i++) {
        void *elem = ((void **)dst_buf)[i];
        if (elem) {
          moonbit_incref(elem);
          moonbit_incref(elem);
        }
      }
      if (mb_raw_rc_is_dynamic(dst_header->rc) &&
          !mb_raw_rc_is_shared(dst_header->rc)) {
        /* Unique payload: release the shell's reference by
         * dropping it with nulled slots. A shared payload keeps
         * its slots for the other aliases; only the shell's own
         * reference is released below. */
        for (int32_t i = 0; i < dst_len; i++) {
          ((void **)dst_buf)[i] = NULL;
        }
      }
    }
    moonbit_decref(dst_buf);
    *shell_buf = new_buf;
    *shell_len = total;
    return;
  }
  if (mb_raw_rc_is_dynamic(dst_header->rc) &&
      !mb_raw_rc_is_shared(dst_header->rc) &&
      (int32_t)dst_header->meta >= dst_len + src_len) {
    memcpy((uint8_t *)dst_buf + (size_t)dst_len * (size_t)elem_size, src_buf,
           (size_t)src_len * (size_t)elem_size);
    if (elem_kind == 2) {
      for (int32_t i = 0; i < src_len; i++) {
        void *elem = ((void **)src_buf)[i];
        if (elem) moonbit_incref(elem);
      }
    }
    *shell_len = dst_len + src_len;
    /* The `other` shell's own reference is consumed. Dropping the
     * shell releases its `buf` reference (the runtime decrefs the
     * layout's single counted child), so the source payload must
     * not be released again here. */
    moonbit_decref(other);
    return;
  }
  int32_t kind = elem_kind == 2 ? moonbit_BLOCK_KIND_REF_ARRAY
                                : moonbit_BLOCK_KIND_VAL_ARRAY;
  void *new_buf = moonbit_malloc_array(
      kind, elem_size == 1 ? 0 : elem_size == 2 ? 1
                           : elem_size == 4 ? 2
                           : elem_size == 8 ? 3 : 0, dst_len + src_len);
  memcpy(new_buf, dst_buf, (size_t)dst_len * (size_t)elem_size);
  memcpy((uint8_t *)new_buf + (size_t)dst_len * (size_t)elem_size, src_buf,
         (size_t)src_len * (size_t)elem_size);
  if (elem_kind == 2) {
    if (mb_raw_rc_is_shared(dst_header->rc)) {
      for (int32_t i = 0; i < dst_len; i++) {
        void *elem = ((void **)dst_buf)[i];
        if (elem) moonbit_incref(elem);
      }
    }
    for (int32_t i = 0; i < src_len; i++) {
      void *elem = ((void **)src_buf)[i];
      if (elem) moonbit_incref(elem);
    }
  }
  if (mb_raw_rc_is_dynamic(dst_header->rc) &&
      !mb_raw_rc_is_shared(dst_header->rc)) {
    for (int32_t i = 0; i < dst_len; i++) {
      ((void **)dst_buf)[i] = NULL;
    }
  }
  moonbit_decref(dst_buf);
  /* Dropping the `other` shell releases its `buf` reference via
   * the layout's counted child; do not release the source payload
   * a second time. */
  moonbit_decref(other);
  *shell_buf = new_buf;
  *shell_len = dst_len + src_len;
}

#define MB_ARRAY_APPEND(name, elem_ty)                                        \
  void *name(elem_ty *dst, elem_ty *src) {                                    \
    int32_t dst_len = mb_length(dst);                                         \
    int32_t src_len = mb_length(src);                                         \
    elem_ty *new_payload = (elem_ty *)moonbit_malloc_array(                   \
        moonbit_BLOCK_KIND_VAL_ARRAY,                                         \
        sizeof(elem_ty) == 1 ? 0 : sizeof(elem_ty) == 2 ? 1                   \
                             : sizeof(elem_ty) == 4 ? 2                       \
                             : sizeof(elem_ty) == 8 ? 3 : 0,                  \
        dst_len + src_len);                                                   \
    memcpy(new_payload, dst, (size_t)dst_len * sizeof(elem_ty));              \
    memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(elem_ty));    \
    if (dst == src) {                                                         \
      /* Self-append: the caller handed over two references to the   \
       * same shell. Decrementing it twice unconditionally would     \
       * drop a unique shell and then decref freed memory; a shared  \
       * shell (count >= 2) is decremented once per reference. */    \
      struct moonbit_object *header = (struct moonbit_object *)dst - 1;       \
      if (mb_raw_rc_is_shared(header->rc)) {                                  \
        moonbit_decref(dst);                                                  \
        moonbit_decref(src);                                                  \
      } else if (mb_raw_rc_is_dynamic(header->rc)) {                          \
        moonbit_decref(dst);                                                  \
      }                                                                       \
    } else {                                                                  \
      moonbit_decref(dst);                                                    \
      moonbit_decref(src);                                                    \
    }                                                                         \
    return new_payload;                                                       \
  }

MB_ARRAY_APPEND(mb_array_append_int, int32_t)
MB_ARRAY_APPEND(mb_array_append_int64, int64_t)
MB_ARRAY_APPEND(mb_array_append_float, float)
MB_ARRAY_APPEND(mb_array_append_double, double)
MB_ARRAY_APPEND(mb_array_append_bool, uint8_t)

/* Release one REF_ARRAY shell after its elements have been copied
 * into a fresh array. A shared shell (count >= 2) is only
 * decremented: the other owner still reads it, and every copied
 * element must be retained first. A unique shell is dropped after
 * its slots are nulled, so the drop path sees no children. Static
 * singletons (negative raw rc) need nothing. */
static void mb_release_ref_array_shell(void **payload, int32_t len,
                                       int32_t copies) {
  struct moonbit_object *header = (struct moonbit_object *)payload - 1;
  if (mb_raw_rc_is_shared(header->rc)) {
    for (int32_t i = 0; i < len; i++) {
      if (payload[i]) {
        for (int32_t c = 0; c < copies; c++) moonbit_incref(payload[i]);
      }
    }
    moonbit_decref(payload);
  } else if (mb_raw_rc_is_dynamic(header->rc)) {
    for (int32_t i = 0; i < len; i++) {
      payload[i] = NULL;
    }
    moonbit_decref(payload);
  }
}

/* Reference variant: elements are transferred from both source
 * arrays into the fresh result. A shell with other owners keeps
 * its elements (each copy is retained); a unique shell's elements
 * move outright. Self-append (`dst == src`) copies every element
 * twice and must release the shell once per handed-over reference
 * without double-dropping a unique shell. */
void *mb_array_append_ref(void **dst, void **src) {
  int32_t dst_len = mb_length(dst);
  int32_t src_len = mb_length(src);
  void **new_payload = moonbit_make_ref_array_raw(dst_len + src_len);
  memcpy(new_payload, dst, (size_t)dst_len * sizeof(void *));
  memcpy(new_payload + dst_len, src, (size_t)src_len * sizeof(void *));
  if (dst == src) {
    struct moonbit_object *header = (struct moonbit_object *)dst - 1;
    if (mb_raw_rc_is_shared(header->rc)) {
      /* Two copies of every element, two references handed over:
       * retain each element twice, then decrement twice. */
      for (int32_t i = 0; i < dst_len; i++) {
        if (dst[i]) {
          moonbit_incref(dst[i]);
          moonbit_incref(dst[i]);
        }
      }
      moonbit_decref(dst);
      moonbit_decref(src);
    } else if (mb_raw_rc_is_dynamic(header->rc)) {
      /* Unique shell: the single counted reference is consumed
       * once, but `new_payload` holds each element twice, so each
       * element needs one extra reference for the second copy
       * before the shell is dropped (net: 1 + 2 - 1 = 2). */
      for (int32_t i = 0; i < dst_len; i++) {
        if (dst[i]) {
          moonbit_incref(dst[i]);
          moonbit_incref(dst[i]);
        }
      }
      for (int32_t i = 0; i < dst_len; i++) {
        dst[i] = NULL;
      }
      moonbit_decref(dst);
    }
    return new_payload;
  }
  mb_release_ref_array_shell(dst, dst_len, 1);
  mb_release_ref_array_shell(src, src_len, 1);
  return new_payload;
}

/* Unchecked multi-byte reads/writes on an `i8` payload
 * (`Bytes` / `FixedArray[Byte]` share the layout). No bounds
 * check (the unsafe core contract); bytes are assembled one at
 * a time, little-endian putting the first byte in the least
 * significant position, big-endian the first byte in the most
 * significant position. The payload pointer is not decref'd —
 * the lowering drops the receiver's owned reference. */
uint16_t mb_bytes_read_16le(const uint8_t *p, int32_t index) {
  return (uint16_t)p[index] | ((uint16_t)p[index + 1] << 8);
}
uint16_t mb_bytes_read_16be(const uint8_t *p, int32_t index) {
  return ((uint16_t)p[index] << 8) | (uint16_t)p[index + 1];
}
uint32_t mb_bytes_read_32le(const uint8_t *p, int32_t index) {
  return (uint32_t)p[index] | ((uint32_t)p[index + 1] << 8) |
         ((uint32_t)p[index + 2] << 16) | ((uint32_t)p[index + 3] << 24);
}
uint32_t mb_bytes_read_32be(const uint8_t *p, int32_t index) {
  return ((uint32_t)p[index] << 24) | ((uint32_t)p[index + 1] << 16) |
         ((uint32_t)p[index + 2] << 8) | (uint32_t)p[index + 3];
}
uint64_t mb_bytes_read_64le(const uint8_t *p, int32_t index) {
  return (uint64_t)p[index] | ((uint64_t)p[index + 1] << 8) |
         ((uint64_t)p[index + 2] << 16) | ((uint64_t)p[index + 3] << 24) |
         ((uint64_t)p[index + 4] << 32) | ((uint64_t)p[index + 5] << 40) |
         ((uint64_t)p[index + 6] << 48) | ((uint64_t)p[index + 7] << 56);
}
uint64_t mb_bytes_read_64be(const uint8_t *p, int32_t index) {
  return ((uint64_t)p[index] << 56) | ((uint64_t)p[index + 1] << 48) |
         ((uint64_t)p[index + 2] << 40) | ((uint64_t)p[index + 3] << 32) |
         ((uint64_t)p[index + 4] << 24) | ((uint64_t)p[index + 5] << 16) |
         ((uint64_t)p[index + 6] << 8) | (uint64_t)p[index + 7];
}
void mb_bytes_write_16le(uint8_t *p, int32_t index, uint16_t value) {
  p[index] = (uint8_t)(value & 0xFF);
  p[index + 1] = (uint8_t)((value >> 8) & 0xFF);
}
void mb_bytes_write_16be(uint8_t *p, int32_t index, uint16_t value) {
  p[index] = (uint8_t)((value >> 8) & 0xFF);
  p[index + 1] = (uint8_t)(value & 0xFF);
}
void mb_bytes_write_32le(uint8_t *p, int32_t index, uint32_t value) {
  p[index] = (uint8_t)(value & 0xFF);
  p[index + 1] = (uint8_t)((value >> 8) & 0xFF);
  p[index + 2] = (uint8_t)((value >> 16) & 0xFF);
  p[index + 3] = (uint8_t)((value >> 24) & 0xFF);
}
void mb_bytes_write_32be(uint8_t *p, int32_t index, uint32_t value) {
  p[index] = (uint8_t)((value >> 24) & 0xFF);
  p[index + 1] = (uint8_t)((value >> 16) & 0xFF);
  p[index + 2] = (uint8_t)((value >> 8) & 0xFF);
  p[index + 3] = (uint8_t)(value & 0xFF);
}
void mb_bytes_write_64le(uint8_t *p, int32_t index, uint64_t value) {
  for (int32_t k = 0; k < 8; k++) {
    p[index + k] = (uint8_t)((value >> (8 * k)) & 0xFF);
  }
}
void mb_bytes_write_64be(uint8_t *p, int32_t index, uint64_t value) {
  for (int32_t k = 0; k < 8; k++) {
    p[index + k] = (uint8_t)((value >> (8 * (7 - k))) & 0xFF);
  }
}

/* Unchecked multi-byte reads/writes on a `FixedArray[Byte]`
 * payload. Unlike `Bytes` (shift-0 byte array), the frontend
 * stores `FixedArray[Byte]` as an `int32_t` array: each element
 * occupies one 4-byte slot holding the byte value. Reads take
 * the low byte of each consecutive slot and assemble the same
 * way as the `mb_bytes_read_*` helpers; writes store each byte
 * piece as the slot's whole value. No bounds check (the unsafe
 * core contract); the payload pointer is not decref'd — the
 * lowering drops the receiver's owned reference. */
uint16_t mb_fixedarray_read_16le(const int32_t *p, int32_t index) {
  return (uint16_t)(p[index] & 0xFF) |
         ((uint16_t)(p[index + 1] & 0xFF) << 8);
}
uint16_t mb_fixedarray_read_16be(const int32_t *p, int32_t index) {
  return ((uint16_t)(p[index] & 0xFF) << 8) |
         (uint16_t)(p[index + 1] & 0xFF);
}
uint32_t mb_fixedarray_read_32le(const int32_t *p, int32_t index) {
  return (uint32_t)(p[index] & 0xFF) |
         ((uint32_t)(p[index + 1] & 0xFF) << 8) |
         ((uint32_t)(p[index + 2] & 0xFF) << 16) |
         ((uint32_t)(p[index + 3] & 0xFF) << 24);
}
uint32_t mb_fixedarray_read_32be(const int32_t *p, int32_t index) {
  return ((uint32_t)(p[index] & 0xFF) << 24) |
         ((uint32_t)(p[index + 1] & 0xFF) << 16) |
         ((uint32_t)(p[index + 2] & 0xFF) << 8) |
         (uint32_t)(p[index + 3] & 0xFF);
}
uint64_t mb_fixedarray_read_64le(const int32_t *p, int32_t index) {
  return (uint64_t)(p[index] & 0xFF) |
         ((uint64_t)(p[index + 1] & 0xFF) << 8) |
         ((uint64_t)(p[index + 2] & 0xFF) << 16) |
         ((uint64_t)(p[index + 3] & 0xFF) << 24) |
         ((uint64_t)(p[index + 4] & 0xFF) << 32) |
         ((uint64_t)(p[index + 5] & 0xFF) << 40) |
         ((uint64_t)(p[index + 6] & 0xFF) << 48) |
         ((uint64_t)(p[index + 7] & 0xFF) << 56);
}
uint64_t mb_fixedarray_read_64be(const int32_t *p, int32_t index) {
  return ((uint64_t)(p[index] & 0xFF) << 56) |
         ((uint64_t)(p[index + 1] & 0xFF) << 48) |
         ((uint64_t)(p[index + 2] & 0xFF) << 40) |
         ((uint64_t)(p[index + 3] & 0xFF) << 32) |
         ((uint64_t)(p[index + 4] & 0xFF) << 24) |
         ((uint64_t)(p[index + 5] & 0xFF) << 16) |
         ((uint64_t)(p[index + 6] & 0xFF) << 8) |
         (uint64_t)(p[index + 7] & 0xFF);
}
void mb_fixedarray_write_16le(int32_t *p, int32_t index, uint16_t value) {
  p[index] = (int32_t)(value & 0xFF);
  p[index + 1] = (int32_t)((value >> 8) & 0xFF);
}
void mb_fixedarray_write_16be(int32_t *p, int32_t index, uint16_t value) {
  p[index] = (int32_t)((value >> 8) & 0xFF);
  p[index + 1] = (int32_t)(value & 0xFF);
}
void mb_fixedarray_write_32le(int32_t *p, int32_t index, uint32_t value) {
  p[index] = (int32_t)(value & 0xFF);
  p[index + 1] = (int32_t)((value >> 8) & 0xFF);
  p[index + 2] = (int32_t)((value >> 16) & 0xFF);
  p[index + 3] = (int32_t)((value >> 24) & 0xFF);
}
void mb_fixedarray_write_32be(int32_t *p, int32_t index, uint32_t value) {
  p[index] = (int32_t)((value >> 24) & 0xFF);
  p[index + 1] = (int32_t)((value >> 16) & 0xFF);
  p[index + 2] = (int32_t)((value >> 8) & 0xFF);
  p[index + 3] = (int32_t)(value & 0xFF);
}
void mb_fixedarray_write_64le(int32_t *p, int32_t index, uint64_t value) {
  for (int32_t k = 0; k < 8; k++) {
    p[index + k] = (int32_t)((value >> (8 * k)) & 0xFF);
  }
}
void mb_fixedarray_write_64be(int32_t *p, int32_t index, uint64_t value) {
  for (int32_t k = 0; k < 8; k++) {
    p[index + k] = (int32_t)((value >> (8 * (7 - k))) & 0xFF);
  }
}

/* `int mb_bytes_range_equal(...)` — 1 when the `len` bytes of `a`
 * starting at `a_start` equal those of `b` starting at `b_start`.
 * Takes ownership of both owned references and decrefs them;
 * aborts on negative offsets/length or out-of-bounds ranges. */
int mb_bytes_range_equal(const uint8_t *a, int32_t a_start,
                         const uint8_t *b, int32_t b_start, int32_t len) {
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
  moonbit_decref((void *)a);
  moonbit_decref((void *)b);
  return equal;
}

/* `int mb_string_range_equal(...)` — 1 when the `len` code units of
 * `a` starting at `a_start` equal those of `b` starting at `b_start`.
 * Takes ownership of both owned references and decrefs them. */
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
  moonbit_decref((void *)a);
  moonbit_decref((void *)b);
  return equal;
}

/* `uint16_t *mb_string_substring(const uint16_t *s, int32_t start,
 *     int32_t len)` — fresh owned String holding the `len` code
 * units of `s` starting at `start`. Takes ownership of `s`. */
uint16_t *mb_string_substring(const uint16_t *s, int32_t start,
                              int32_t len) {
  if (start < 0 || len < 0 || start + len > mb_length(s)) {
    abort();
  }
  uint16_t *payload = moonbit_make_string_raw(len);
  memcpy(payload, s + start, (size_t)len * sizeof(uint16_t));
  moonbit_decref((void *)s);
  return payload;
}

/* ------------------------------------------------------------------
 * `lexmatch` regex matching (`mb_lexmatch`).
 *
 * A general backtracking regex engine over UTF-16 code units,
 * implementing the MoonBit `lexmatch` pattern subset:
 *
 *   - literals (including `\n \r \t \f \v \\ \' \" \uXXXX \u{X...}`
 *     escapes and escaped metacharacters)
 *   - `.` (any code unit, including newline)
 *   - character classes `[abc]`, `[^abc]`, `[a-z]`, `[]...]`
 *     (a leading `]` is a literal), `\-` for a literal dash, and
 *     POSIX classes `[[:digit:]]`, `[[:alpha:]]`, `[[:alnum:]]`,
 *     `[[:space:]]`, `[[:word:]]`, `[[:xdigit:]]`, `[[:upper:]]`,
 *     `[[:lower:]]`, `[[:punct:]]`, `[[:print:]]`, `[[:graph:]]`,
 *     `[[:cntrl:]]` (ASCII-based, like core)
 *   - quantifiers `*`, `+`, `?`, `{n}`, `{n,}`, `{n,m}` and their
 *     non-greedy `?` forms (greediness only picks among matches;
 *     the search is longest-first, see below)
 *   - grouping `(...)`, non-capturing `(?:...)`, named `(?<name>...)`
 *     (all capture like `...` for `as` bindings), alternation `|`
 *   - anchors `^` (start of input) and `$` (end of input)
 *   - `(?i:...)` case-insensitive groups, `(?i)` group-wide flag
 *   - `\b` / `\B` word-boundary assertions (word = `[A-Za-z0-9_]`)
 *
 * Matching is leftmost-longest over the whole input: the earliest
 * start position that matches wins, and among matches at that
 * start the longest end position wins (the `with longest`
 * strategy; the default strategy is the same for the patterns the
 * subset supports). `mb_lexmatch(subject, pattern)` returns a
 * fresh `Array[Int]` of positions
 * `[start, end, g1_start, g1_end, ...]` in code-unit offsets
 * relative to the subject's view window; `start == -1` encodes
 * no match, and a group that did not participate has both
 * positions `-1`. The subject and pattern references are
 * borrowed (the caller drops them).
 * ------------------------------------------------------------------ */

typedef struct {
  const uint16_t *text;
  int32_t len;
} MbLexText;

/* One compiled pattern node. `next` links the sequence spine;
 * `child` holds the body of a group / alternation branch /
 * quantified subexpression. */
typedef enum {
  MB_RE_CHAR,        /* single code unit (or `any` when `neg` set) */
  MB_RE_CLASS,       /* character class */
  MB_RE_ANCHOR,      /* ^ or $ */
  MB_RE_WORD,        /* \b or \B (neg = \B) */
  MB_RE_GROUP,       /* capturing / non-capturing group */
  MB_RE_ALT,         /* alternation: child = first branch, next = rest */
  MB_RE_REPEAT,      /* quantified child */
  MB_RE_EMPTY        /* empty match */
} MbReKind;

typedef struct MbReNode {
  MbReKind kind;
  int32_t ch;              /* MB_RE_CHAR code unit */
  int neg;                 /* MB_RE_CHAR: any; MB_RE_WORD: \B */
  uint32_t bits[65536 / 32]; /* MB_RE_CLASS: code-unit set */
  int ci;                  /* case-insensitive */
  struct MbReNode *next;   /* sequence successor */
  struct MbReNode *child;  /* group / alternation branch / repeat body */
  struct MbReNode *alt_next; /* MB_RE_ALT chain: next alternative */
  int32_t group;           /* MB_RE_GROUP: capture index (0 unused) */
  int32_t min_rep, max_rep; /* MB_RE_REPEAT; max_rep < 0 = unbounded */
  int greedy;
} MbReNode;

static MbReNode *mb_re_new(MbReKind kind) {
  MbReNode *n = (MbReNode *)calloc(1, sizeof(MbReNode));
  if (!n) abort();
  n->kind = kind;
  n->max_rep = -1;
  return n;
}

typedef struct {
  const uint16_t *pat;
  int32_t len;
  int32_t pos;
  int ngroups;
  int ci; /* current case-insensitivity flag */
} MbReParser;

static int mb_re_peek(MbReParser *p) {
  return p->pos < p->len ? (int)p->pat[p->pos] : -1;
}
static int mb_re_take(MbReParser *p) {
  return p->pos < p->len ? (int)p->pat[p->pos++] : -1;
}
static int mb_re_is_digit(int c) { return c >= '0' && c <= '9'; }
static int mb_re_hex_val(int c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

/* Decode one escape sequence starting at the backslash. Returns
 * the code unit, or -1 for an assertion escape (`\b` / `\B`,
 * handled by the caller via `mb_re_escape_assert`). */
static int mb_re_escape(MbReParser *p, int *is_assert) {
  int e = mb_re_take(p); /* the char after '\' */
  if (e < 0) abort();
  *is_assert = 0;
  switch (e) {
    case 'n': return '\n';
    case 'r': return '\r';
    case 't': return '\t';
    case 'f': return '\f';
    case 'v': return '\v';
    case 'b': *is_assert = 1; return 0;
    case 'B': *is_assert = 1; return 1;
    case 'u': {
      if (mb_re_peek(p) == '{') {
        mb_re_take(p);
        int value = 0, digits = 0;
        while (mb_re_peek(p) != '}') {
          int d = mb_re_hex_val(mb_re_take(p));
          if (d < 0 || ++digits > 6) abort();
          value = value * 16 + d;
        }
        mb_re_take(p); /* '}' */
        return value;
      }
      int value = 0;
      for (int i = 0; i < 4; i++) {
        int d = mb_re_hex_val(mb_re_take(p));
        if (d < 0) abort();
        value = value * 16 + d;
      }
      return value;
    }
    default:
      /* Escaped metacharacters and any other escaped char match
       * literally. */
      return e;
  }
}

static void mb_re_class_add(MbReNode *n, int32_t lo, int32_t hi) {
  /* Clamp to the 16-bit code-unit domain: a range endpoint above
   * 0xFFFF (e.g. an over-wide `\\u{...}` escape) would index
   * past the set. */
  if (hi > 0xFFFF) hi = 0xFFFF;
  for (int32_t c = lo; c <= hi; c++) n->bits[c >> 5] |= (1u << (c & 31));
}
static void mb_re_class_posix(MbReNode *n, const uint16_t *name,
                              int32_t nlen) {
  #define MB_POSIX(lit, test) \
    if (nlen == (int32_t)(sizeof(lit) - 1)) { \
      int _ok = 1; \
      for (int32_t _i = 0; _i < nlen; _i++) { \
        if (name[_i] != (uint16_t)(unsigned char)lit[_i]) { _ok = 0; break; } \
      } \
      if (_ok) { \
        for (int32_t c = 0; c < 128; c++) { \
          if (test) mb_re_class_add(n, c, c); \
        } \
        return; \
      } \
    }
  MB_POSIX("digit", mb_re_is_digit(c))
  MB_POSIX("alpha", (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))
  MB_POSIX("alnum", mb_re_is_digit(c) || (c >= 'a' && c <= 'z') ||
                    (c >= 'A' && c <= 'Z'))
  MB_POSIX("space", c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
                    c == '\f' || c == '\v')
  MB_POSIX("word", mb_re_is_digit(c) || (c >= 'a' && c <= 'z') ||
                   (c >= 'A' && c <= 'Z') || c == '_')
  MB_POSIX("xdigit", mb_re_is_digit(c) || (c >= 'a' && c <= 'f') ||
                     (c >= 'A' && c <= 'F'))
  MB_POSIX("upper", c >= 'A' && c <= 'Z')
  MB_POSIX("lower", c >= 'a' && c <= 'z')
  MB_POSIX("punct", (c >= 33 && c <= 47) || (c >= 58 && c <= 64) ||
                    (c >= 91 && c <= 96) || (c >= 123 && c <= 126))
  MB_POSIX("print", c >= 32 && c <= 126)
  MB_POSIX("graph", c >= 33 && c <= 126)
  MB_POSIX("cntrl", (c < 32) || c == 127)
  #undef MB_POSIX
  abort();
}

static int mb_re_class_char(MbReParser *p, int *literal) {
  *literal = 0;
  int c = mb_re_take(p);
  if (c == '\\') {
    int is_assert = 0;
    int v = mb_re_escape(p, &is_assert);
    if (is_assert) abort();
    return v;
  }
  return c;
}

/* Parse a character class. `first` is a position-independent guard:
 * a `]` immediately after `[` or `[^` is a literal member. */
static MbReNode *mb_re_parse_class(MbReParser *p) {
  /* The caller (`mb_re_parse_atom`) already consumed the '['. */
  int negated = mb_re_peek(p) == '^';
  if (negated) mb_re_take(p);
  MbReNode *n = mb_re_new(MB_RE_CLASS);
  n->ci = p->ci;
  int first = 1;
  for (;;) {
    int c = mb_re_peek(p);
    if (c < 0) abort();
    if (c == ']' && !first) { mb_re_take(p); break; }
    /* A leading `]` is a literal member, not the terminator. */
    if (c == '[' && p->pos + 1 < p->len && p->pat[p->pos + 1] == ':') {
      /* POSIX class: the closing is the first `:]` AFTER the
       * opening `[:`, i.e. at index >= start + 1. */
      int32_t start = p->pos + 2;
      int32_t close = -1;
      for (int32_t i = start; i + 1 < p->len; i++) {
        if (p->pat[i] == ':' && p->pat[i + 1] == ']') { close = i; break; }
      }
      if (close < 0) abort();
      mb_re_class_posix(n, p->pat + start, close - start);
      p->pos = close + 2;
      /* If a `]` immediately follows the `:]` pair, it is the
       * outer class terminator: consume it and finish. Otherwise
       * keep parsing items (`[[:digit:]a]`). */
      if (mb_re_peek(p) == ']') {
        mb_re_take(p);
        break;
      }
      first = 0;
      continue;
    }
    int lit;
    int lo = mb_re_class_char(p, &lit);
    if (mb_re_peek(p) == '-' && p->pos + 1 < p->len &&
        p->pat[p->pos + 1] != ']' && p->pat[p->pos + 1] != '-') {
      mb_re_take(p); /* '-' */
      int hi = mb_re_class_char(p, &lit);
      mb_re_class_add(n, lo, hi);
    } else {
      mb_re_class_add(n, lo, lo);
    }
    first = 0;
  }
  if (negated) {
    for (int i = 0; i < 65536 / 32; i++) n->bits[i] = ~n->bits[i];
  }
  return n;
}

static MbReNode *mb_re_parse_seq(MbReParser *p, int in_group);

static MbReNode *mb_re_parse_atom(MbReParser *p) {
  int c = mb_re_take(p);
  if (c < 0) abort();
  switch (c) {
    case '(': {
      if (mb_re_peek(p) == '?') {
        mb_re_take(p);
        int d = mb_re_take(p);
        if (d == ':') {
          MbReNode *inner = mb_re_parse_seq(p, 1);
          if (mb_re_take(p) != ')') abort();
          return inner ? inner : mb_re_new(MB_RE_EMPTY);
        }
        if (d == 'i') {
          int saved = p->ci;
          p->ci = 1;
          if (mb_re_peek(p) == ')') {
            mb_re_take(p);
            /* `(?i)` sets the flag for the rest of the group. */
            return mb_re_parse_seq(p, 1);
          }
          if (mb_re_take(p) != ':') abort();
          MbReNode *inner = mb_re_parse_seq(p, 1);
          if (mb_re_take(p) != ')') abort();
          p->ci = saved;
          return inner ? inner : mb_re_new(MB_RE_EMPTY);
        }
        if (d == '<') {
          /* Named group `(?<name>...)`: captures like a plain group. */
          while (mb_re_peek(p) != '>') mb_re_take(p);
          mb_re_take(p);
          p->ngroups++;
          MbReNode *g = mb_re_new(MB_RE_GROUP);
          g->group = p->ngroups;
          g->child = mb_re_parse_seq(p, 1);
          if (mb_re_take(p) != ')') abort();
          return g;
        }
        abort();
      }
      p->ngroups++;
      MbReNode *g = mb_re_new(MB_RE_GROUP);
      g->group = p->ngroups;
      g->child = mb_re_parse_seq(p, 1);
      if (mb_re_take(p) != ')') abort();
      return g;
    }
    case '[':
      return mb_re_parse_class(p);
    case '.': {
      MbReNode *n = mb_re_new(MB_RE_CHAR);
      n->neg = 1; /* any code unit */
      return n;
    }
    case '^': {
      MbReNode *n = mb_re_new(MB_RE_ANCHOR);
      n->ch = '^';
      return n;
    }
    case '$': {
      MbReNode *n = mb_re_new(MB_RE_ANCHOR);
      n->ch = '$';
      return n;
    }
    case '\\': {
      int is_assert = 0;
      int v = mb_re_escape(p, &is_assert);
      if (is_assert) {
        MbReNode *n = mb_re_new(MB_RE_WORD);
        n->neg = v; /* 0 = \b, 1 = \B */
        return n;
      }
      MbReNode *n = mb_re_new(MB_RE_CHAR);
      n->ch = v;
      n->ci = p->ci;
      return n;
    }
    default: {
      MbReNode *n = mb_re_new(MB_RE_CHAR);
      n->ch = c;
      n->ci = p->ci;
      return n;
    }
  }
}

static MbReNode *mb_re_parse_piece(MbReParser *p) {
  MbReNode *atom = mb_re_parse_atom(p);
  for (;;) {
    int c = mb_re_peek(p);
    if (c == '*') {
      mb_re_take(p);
      MbReNode *r = mb_re_new(MB_RE_REPEAT);
      r->child = atom;
      r->min_rep = 0;
      r->greedy = 1;
      atom = r;
    } else if (c == '+') {
      mb_re_take(p);
      MbReNode *r = mb_re_new(MB_RE_REPEAT);
      r->child = atom;
      r->min_rep = 1;
      r->greedy = 1;
      atom = r;
    } else if (c == '?') {
      mb_re_take(p);
      MbReNode *r = mb_re_new(MB_RE_REPEAT);
      r->child = atom;
      r->min_rep = 0;
      r->max_rep = 1;
      r->greedy = 1;
      atom = r;
    } else if (c == '{') {
      int32_t save = p->pos;
      mb_re_take(p);
      int32_t lo = 0, hi = -1;
      int any = 0;
      while (mb_re_is_digit(mb_re_peek(p))) {
        lo = lo * 10 + (mb_re_take(p) - '0');
        any = 1;
      }
      if (mb_re_peek(p) == ',') {
        mb_re_take(p);
        hi = -1;
        while (mb_re_is_digit(mb_re_peek(p))) {
          hi = hi < 0 ? (mb_re_take(p) - '0') : hi * 10 + (mb_re_take(p) - '0');
          any = 1;
        }
      } else {
        hi = lo;
      }
      if (!any || mb_re_take(p) != '}') {
        /* Not a quantifier: literal `{`. */
        p->pos = save;
        break;
      }
      MbReNode *r = mb_re_new(MB_RE_REPEAT);
      r->child = atom;
      r->min_rep = lo;
      r->max_rep = hi;
      r->greedy = 1;
      atom = r;
    } else {
      break;
    }
    if (mb_re_peek(p) == '?') {
      mb_re_take(p);
      if (atom->kind == MB_RE_REPEAT) atom->greedy = 0;
    }
  }
  return atom;
}

/* Parse a sequence of pieces separated by `|` until `)` (in a
 * group) or end of pattern. Returns the first node of the
 * sequence (or NULL for empty); alternation is folded into
 * MB_RE_ALT nodes chained through `next`. */
static MbReNode *mb_re_parse_seq(MbReParser *p, int in_group) {
  MbReNode *first = NULL;
  MbReNode *tail = NULL;
  for (;;) {
    int c = mb_re_peek(p);
    if (c < 0 || c == ')' || c == '|') break;
    MbReNode *piece = mb_re_parse_piece(p);
    if (tail) tail->next = piece;
    else first = piece;
    tail = piece;
    while (tail->next) tail = tail->next;
  }
  if (mb_re_peek(p) != '|') return first;
  MbReNode *alt = mb_re_new(MB_RE_ALT);
  alt->child = first;
  MbReNode *alt_tail = alt;
  while (mb_re_peek(p) == '|') {
    mb_re_take(p);
    MbReNode *branch = mb_re_parse_seq(p, in_group);
    MbReNode *next_alt = mb_re_new(MB_RE_ALT);
    alt_tail->alt_next = next_alt;
    next_alt->child = branch;
    alt_tail = next_alt;
  }
  /* The last ALT's `alt_next` stays NULL (empty alternative). */
  return alt;
}

static MbReNode *mb_re_compile(const uint16_t *pat, int32_t len,
                               int *ngroups_out) {
  MbReParser p;
  p.pat = pat;
  p.len = len;
  p.pos = 0;
  p.ngroups = 0;
  p.ci = 0;
  MbReNode *root = mb_re_parse_seq(&p, 0);
  if (p.pos != p.len) abort();
  *ngroups_out = p.ngroups;
  return root;
}

/* Instruction list compiled from the AST. The matcher is a
 * backtracking VM over these instructions: each thread is
 * `(pc, pos, caps snapshot)`, tried depth-first in priority
 * order, so the first thread that reaches ACCEPT at a given
 * start position is the leftmost-longest match (the driver
 * tries start positions ascending and records the longest
 * ACCEPT end seen). Capture saves are recorded per thread
 * through the caps snapshot stack. */
typedef enum {
  MB_OP_CHAR,    /* arg = code unit; match one exactly */
  MB_OP_CHAR_CI, /* arg = code unit; match one case-insensitively */
  MB_OP_ANY,     /* match one code unit */
  MB_OP_CLASS,   /* arg = index into the class table */
  MB_OP_ANCHOR,  /* arg = '^' or '$' */
  MB_OP_WORD,    /* arg = 0 for \b, 1 for \B */
  MB_OP_SPLIT,   /* arg = second pc; first pc is pc + 1 */
  MB_OP_JMP,     /* arg = target pc */
  MB_OP_SAVE,    /* arg = capture slot (2 * group + 0/1) */
  MB_OP_PUSH_POS, /* push pos onto the empty-iteration guard stack */
  MB_OP_POP_POS,  /* pop; if the popped value equals pos, fail */
  MB_OP_ACCEPT
} MbReOp;

typedef struct {
  MbReOp op;
  int32_t arg;
} MbReInstr;

typedef struct {
  MbReInstr *code;
  int32_t ncode, cap_code;
  MbReNode **classes;
  int32_t nclasses, cap_classes;
} MbReProg;

static void mb_re_emit(MbReProg *prog, MbReOp op, int32_t arg) {
  if (prog->ncode == prog->cap_code) {
    prog->cap_code = prog->cap_code ? prog->cap_code * 2 : 64;
    prog->code = (MbReInstr *)realloc(prog->code,
                                      (size_t)prog->cap_code * sizeof(MbReInstr));
    if (!prog->code) abort();
  }
  prog->code[prog->ncode++] = (MbReInstr){ op, arg };
}
static int32_t mb_re_class_index(MbReProg *prog, MbReNode *n) {
  if (prog->nclasses == prog->cap_classes) {
    prog->cap_classes = prog->cap_classes ? prog->cap_classes * 2 : 8;
    prog->classes = (MbReNode **)realloc(
        prog->classes, (size_t)prog->cap_classes * sizeof(MbReNode *));
    if (!prog->classes) abort();
  }
  prog->classes[prog->nclasses++] = n;
  return prog->nclasses - 1;
}

/* Compile `node` into instructions that fall through to the
 * next instruction after the compiled body. */
static void mb_re_compile_node(MbReProg *prog, MbReNode *node);

/* Compile `child` into `min` mandatory copies followed by
 * bounded / unbounded star copies, each guarded against
 * empty iterations. */
static void mb_re_compile_repeat(MbReProg *prog, MbReNode *node);

static void mb_re_compile_seq(MbReProg *prog, MbReNode *node) {
  for (MbReNode *n = node; n; n = n->next) {
    mb_re_compile_node(prog, n);
  }
}

static void mb_re_compile_node(MbReProg *prog, MbReNode *node) {
  if (!node) return;
  switch (node->kind) {
    case MB_RE_EMPTY:
      break;
    case MB_RE_CHAR:
      if (node->neg) mb_re_emit(prog, MB_OP_ANY, 0);
      else if (node->ci) mb_re_emit(prog, MB_OP_CHAR_CI, node->ch);
      else mb_re_emit(prog, MB_OP_CHAR, node->ch);
      break;
    case MB_RE_CLASS:
      mb_re_emit(prog, MB_OP_CLASS, mb_re_class_index(prog, node));
      break;
    case MB_RE_ANCHOR:
      mb_re_emit(prog, MB_OP_ANCHOR, node->ch);
      break;
    case MB_RE_WORD:
      mb_re_emit(prog, MB_OP_WORD, node->neg);
      break;
    case MB_RE_GROUP:
      mb_re_emit(prog, MB_OP_SAVE, 2 * node->group);
      mb_re_compile_seq(prog, node->child);
      mb_re_emit(prog, MB_OP_SAVE, 2 * node->group + 1);
      break;
    case MB_RE_ALT: {
      /* SPLIT chain: first branch first (priority order), each
       * branch followed by a JMP to the common end. */
      MbReNode *alt = node;
      int32_t *jmp_pcs = NULL;
      int32_t n_jmp = 0;
      for (;;) {
        if (alt->alt_next) {
          int32_t split_pc = prog->ncode;
          mb_re_emit(prog, MB_OP_SPLIT, 0); /* patched below */
          mb_re_compile_seq(prog, alt->child);
          jmp_pcs = (int32_t *)realloc(jmp_pcs,
                                       (size_t)(n_jmp + 1) * sizeof(int32_t));
          if (!jmp_pcs) abort();
          jmp_pcs[n_jmp++] = prog->ncode;
          mb_re_emit(prog, MB_OP_JMP, 0); /* patched below */
          prog->code[split_pc].arg = prog->ncode;
          alt = alt->alt_next;
        } else {
          mb_re_compile_seq(prog, alt->child);
          break;
        }
      }
      for (int32_t i = 0; i < n_jmp; i++) {
        prog->code[jmp_pcs[i]].arg = prog->ncode;
      }
      free(jmp_pcs);
      break;
    }
    case MB_RE_REPEAT:
      mb_re_compile_repeat(prog, node);
      break;
  }
}

static void mb_re_compile_repeat(MbReProg *prog, MbReNode *node) {
  /* Mandatory copies. */
  for (int32_t i = 0; i < node->min_rep; i++) {
    mb_re_compile_seq(prog, node->child);
  }
  if (node->max_rep < 0) {
    if (node->greedy) {
      /* SPLIT alt=exit, primary=body; loop back to the SPLIT. */
      int32_t split_pc = prog->ncode;
      mb_re_emit(prog, MB_OP_SPLIT, 0); /* patched below */
      mb_re_emit(prog, MB_OP_PUSH_POS, 0);
      mb_re_compile_seq(prog, node->child);
      mb_re_emit(prog, MB_OP_POP_POS, 0);
      mb_re_emit(prog, MB_OP_JMP, split_pc);
      prog->code[split_pc].arg = prog->ncode;
    } else {
      /* SPLIT alt=body, primary=JMP exit; loop back to the SPLIT.
       * The exit JMP target is patched to the position after
       * the whole loop. */
      int32_t split_pc = prog->ncode;
      mb_re_emit(prog, MB_OP_SPLIT, split_pc + 2); /* body start */
      mb_re_emit(prog, MB_OP_JMP, 0); /* patched below */
      mb_re_emit(prog, MB_OP_PUSH_POS, 0);
      mb_re_compile_seq(prog, node->child);
      mb_re_emit(prog, MB_OP_POP_POS, 0);
      mb_re_emit(prog, MB_OP_JMP, split_pc);
      prog->code[split_pc + 1].arg = prog->ncode;
    }
  } else {
    /* Bounded optionals. Greedy: SPLIT alt=next, primary=body
     * (the alt target is patched to the position after this
     * optional's body). Non-greedy: SPLIT alt=body (pc+1),
     * primary=next (the alt target is pc+1 and the body runs
     * through the fall-through). */
    int32_t remaining = node->max_rep - node->min_rep;
    for (int32_t i = 0; i < remaining; i++) {
      if (node->greedy) {
        /* SPLIT alt=next, primary=body. */
        int32_t split_pc = prog->ncode;
        mb_re_emit(prog, MB_OP_SPLIT, 0); /* patched below */
        mb_re_emit(prog, MB_OP_PUSH_POS, 0);
        mb_re_compile_seq(prog, node->child);
        mb_re_emit(prog, MB_OP_POP_POS, 0);
        prog->code[split_pc].arg = prog->ncode;
      } else {
        /* SPLIT alt=body, primary=JMP next (exit first). */
        int32_t split_pc = prog->ncode;
        mb_re_emit(prog, MB_OP_SPLIT, split_pc + 2); /* body start */
        mb_re_emit(prog, MB_OP_JMP, 0); /* patched below */
        mb_re_emit(prog, MB_OP_PUSH_POS, 0);
        mb_re_compile_seq(prog, node->child);
        mb_re_emit(prog, MB_OP_POP_POS, 0);
        prog->code[split_pc + 1].arg = prog->ncode;
      }
    }
  }
}

typedef struct {
  int32_t pc;
  int32_t pos;
  int32_t *caps; /* owned snapshot, 2 * (ngroups + 1) */
  int32_t *guard; /* owned empty-iteration guard stack */
  int32_t nguard, cap_guard;
} MbReThread;

typedef struct {
  const MbLexText *text;
  MbReProg *prog;
  int32_t ngroups;
  int32_t best_end; /* longest ACCEPT end seen at this start */
  int32_t *best_caps;
  int seen_accept; /* an ACCEPT already recorded at `best_end` */
} MbReRunCtx;

static int32_t *mb_re_caps_dup(const int32_t *caps, int32_t n) {
  int32_t *copy = (int32_t *)malloc((size_t)n * sizeof(int32_t));
  if (!copy) abort();
  memcpy(copy, caps, (size_t)n * sizeof(int32_t));
  return copy;
}

static int mb_re_is_word(int32_t c) {
  return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') ||
         (c >= 'A' && c <= 'Z') || c == '_';
}
static int mb_re_fold_eq(int32_t a, int32_t b, int ci) {
  if (a == b) return 1;
  if (!ci) return 0;
  if (a >= 'a' && a <= 'z') a -= 32;
  if (b >= 'a' && b <= 'z') b -= 32;
  return a == b;
}
static int mb_re_class_has(const MbReNode *n, int32_t c) {
  if (!(n->bits[c >> 5] & (1u << (c & 31)))) return 0;
  if (n->ci && ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))) {
    int32_t alt = (c >= 'a' && c <= 'z') ? c - 32 : c + 32;
    return (n->bits[c >> 5] & (1u << (c & 31))) ||
           (n->bits[alt >> 5] & (1u << (alt & 31)));
  }
  return 1;
}

/* Depth-first thread search. Returns 1 if a thread reached
 * ACCEPT (recording the longest end in `ctx->best_end`). The
 * thread's `caps` / `guard` are owned by the thread and freed
 * by the caller after this call. */
static int mb_re_run(MbReRunCtx *ctx, MbReThread *t) {
  int32_t ncaps = 2 * (ctx->ngroups + 1);
  while (t->pc >= 0 && t->pc < ctx->prog->ncode) {
    MbReInstr in = ctx->prog->code[t->pc];
    switch (in.op) {
      case MB_OP_ACCEPT:
        /* Record the first (highest-priority) ACCEPT, but keep
         * exploring other threads for a longer match. Only the
         * first ACCEPT wins at a given end: priority order is
         * preserved because threads are searched depth-first. */
        if (ctx->best_end < 0 || t->pos > ctx->best_end) {
          ctx->best_end = t->pos;
          memcpy(ctx->best_caps, t->caps, (size_t)ncaps * sizeof(int32_t));
          ctx->best_caps[0] = t->pos; /* whole-match end; start set by driver */
          ctx->seen_accept = 1;
        }
        return 1;
      case MB_OP_CHAR: {
        if (t->pos >= ctx->text->len) return 0;
        if (ctx->text->text[t->pos] != in.arg) return 0;
        t->pos++;
        t->pc++;
        break;
      }
      case MB_OP_CHAR_CI: {
        if (t->pos >= ctx->text->len) return 0;
        if (!mb_re_fold_eq(ctx->text->text[t->pos], in.arg, 1)) return 0;
        t->pos++;
        t->pc++;
        break;
      }
      case MB_OP_ANY:
        if (t->pos >= ctx->text->len) return 0;
        t->pos++;
        t->pc++;
        break;
      case MB_OP_CLASS: {
        if (t->pos >= ctx->text->len) return 0;
        if (!mb_re_class_has(ctx->prog->classes[in.arg],
                             ctx->text->text[t->pos])) return 0;
        t->pos++;
        t->pc++;
        break;
      }
      case MB_OP_ANCHOR:
        if (in.arg == '^') {
          if (t->pos != 0) return 0;
        } else {
          if (t->pos != ctx->text->len) return 0;
        }
        t->pc++;
        break;
      case MB_OP_WORD: {
        int before = t->pos > 0 && mb_re_is_word(ctx->text->text[t->pos - 1]);
        int after = t->pos < ctx->text->len &&
                    mb_re_is_word(ctx->text->text[t->pos]);
        if ((before != after) == in.arg) return 0;
        t->pc++;
        break;
      }
      case MB_OP_SAVE:
        t->caps[in.arg] = t->pos;
        t->pc++;
        break;
      case MB_OP_PUSH_POS:
        if (t->nguard == t->cap_guard) {
          t->cap_guard = t->cap_guard ? t->cap_guard * 2 : 16;
          t->guard = (int32_t *)realloc(t->guard,
                                        (size_t)t->cap_guard * sizeof(int32_t));
          if (!t->guard) abort();
        }
        t->guard[t->nguard++] = t->pos;
        t->pc++;
        break;
      case MB_OP_POP_POS:
        if (t->nguard <= 0) return 0;
        if (t->guard[--t->nguard] == t->pos) return 0;
        t->pc++;
        break;
      case MB_OP_JMP:
        t->pc = in.arg;
        break;
      case MB_OP_SPLIT: {
        /* First thread: take the primary (pc + 1). Second
         * thread: take `in.arg` with fresh caps/guard copies,
         * searched after the primary returns. */
        MbReThread alt;
        alt.pc = in.arg;
        alt.pos = t->pos;
        alt.caps = mb_re_caps_dup(t->caps, ncaps);
        alt.guard = NULL;
        alt.nguard = 0;
        alt.cap_guard = 0;
        if (t->nguard > 0) {
          alt.guard = (int32_t *)malloc((size_t)t->nguard * sizeof(int32_t));
          if (!alt.guard) abort();
          memcpy(alt.guard, t->guard, (size_t)t->nguard * sizeof(int32_t));
          alt.nguard = t->nguard;
          alt.cap_guard = t->nguard;
        }
        t->pc++;
        int primary = mb_re_run(ctx, t);
        int secondary = mb_re_run(ctx, &alt);
        free(alt.caps);
        free(alt.guard);
        return primary || secondary;
      }
    }
  }
  return 0;
}

/* `int32_t *mb_lexmatch(const uint16_t *subject, const uint16_t
 * *pattern)` — see the section header. Returns a fresh
 * `Array[Int]` allocated with `moonbit_make_int32_array_raw`;
 * positions are relative to the subject's view window. */
int32_t *mb_lexmatch(const uint16_t *subject, const uint16_t *pattern) {
  int32_t subject_len = mb_length(subject);
  int32_t pattern_len = mb_length(pattern);
  int ngroups = 0;
  MbReNode *root = mb_re_compile(pattern, pattern_len, &ngroups);
  MbReProg prog;
  memset(&prog, 0, sizeof(prog));
  mb_re_compile_seq(&prog, root);
  mb_re_emit(&prog, MB_OP_ACCEPT, 0);
  MbLexText text;
  text.text = subject;
  text.len = subject_len;
  int32_t ncaps = 2 * (ngroups + 1);
  int32_t *best_caps = (int32_t *)calloc((size_t)ncaps, sizeof(int32_t));
  if (!best_caps) abort();
  for (int i = 0; i < ncaps; i++) best_caps[i] = -1;
  int32_t best_start = -1;
  int32_t best_end = -1;
  for (int32_t start = 0; start <= subject_len; start++) {
    MbReRunCtx ctx;
    ctx.text = &text;
    ctx.prog = &prog;
    ctx.ngroups = ngroups;
    ctx.best_end = -1;
    ctx.seen_accept = 0;
    /* Reset the best-caps buffer for this start position: the
     * driver's previous iteration may have filled it. */
    for (int i = 0; i < ncaps; i++) best_caps[i] = -1;
    ctx.best_caps = best_caps;
    int32_t *caps = (int32_t *)calloc((size_t)ncaps, sizeof(int32_t));
    if (!caps) abort();
    for (int i = 0; i < ncaps; i++) caps[i] = -1;
    MbReThread thread;
    thread.pc = 0;
    thread.pos = start;
    thread.caps = caps;
    thread.guard = NULL;
    thread.nguard = 0;
    thread.cap_guard = 0;
    mb_re_run(&ctx, &thread);
    free(thread.caps);
    free(thread.guard);
    if (ctx.best_end >= 0) {
      best_start = start;
      best_end = ctx.best_end;
      best_caps[0] = start;
      best_caps[1] = best_end;
      break;
    }
  }
  int32_t *out = (int32_t *)moonbit_make_int32_array_raw(ncaps);
  for (int i = 0; i < ncaps; i++) {
    out[i] = (best_start < 0) ? -1 : best_caps[i];
  }
  free(best_caps);
  free(prog.code);
  free(prog.classes);
  return out;
}

/* `int32_t mb_string_index_of(...)` — UTF-16 code-unit offset of the
 * first occurrence of `needle` in `haystack`, or -1 when absent (the
 * empty needle matches at 0). Takes ownership of both references. */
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
  moonbit_decref((void *)haystack);
  moonbit_decref((void *)needle);
  return found;
}

/* `void **mb_string_split(const uint16_t *s, const uint16_t *sep,
 *     int32_t *count_out)` — fresh `Array[String]` holding the
 * pieces of `s` split on `sep`, following core `String::split`
 * (consecutive separators yield empty pieces, an empty separator
 * splits into single code units). Takes ownership of both
 * references. */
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
  void **result = moonbit_make_ref_array_raw(count);
  int32_t out = 0;
  if (sep_len == 0) {
    for (int32_t i = 0; i < len; i++) {
      uint16_t *piece = moonbit_make_string_raw(1);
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
      uint16_t *piece = moonbit_make_string_raw(piece_len);
      memcpy(piece, s + start, (size_t)piece_len * sizeof(uint16_t));
      result[out++] = piece;
      if (found < 0) {
        break;
      }
      start = found + sep_len;
    }
  }
  *count_out = count;
  moonbit_decref((void *)s);
  moonbit_decref((void *)sep);
  return result;
}

/* `uint16_t *mb_string_trim(const uint16_t *s, const uint16_t *chars,
 *     int32_t chars_len)` — fresh owned String holding `s` without
 * the leading/trailing code units that occur in `chars`. Takes
 * ownership of both references. */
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
  uint16_t *payload = moonbit_make_string_raw(end - start);
  memcpy(payload, s + start, (size_t)(end - start) * sizeof(uint16_t));
  moonbit_decref((void *)s);
  moonbit_decref((void *)chars);
  return payload;
}

/* `uint16_t *mb_string_case_fold(const uint16_t *s, int32_t to_lower)`
 * — fresh owned String with ASCII letters folded. Takes ownership
 * of `s`. */
uint16_t *mb_string_case_fold(const uint16_t *s, int32_t to_lower) {
  int32_t len = mb_length(s);
  uint16_t *payload = moonbit_make_string_raw(len);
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
  moonbit_decref((void *)s);
  return payload;
}

/* `int32_t mb_string_contains_any(const uint16_t *hay, int32_t
 *     hay_start, int32_t hay_len, const uint16_t *set, int32_t
 *     set_start, int32_t set_len)` — 1 iff any code unit of the
 * hay window occurs in the set window, else 0. Does not take
 * ownership of either buffer. */
int32_t mb_string_contains_any(const uint16_t *hay, int32_t hay_start,
                               int32_t hay_len, const uint16_t *set,
                               int32_t set_start, int32_t set_len) {
  for (int32_t i = 0; i < hay_len; i++) {
    uint16_t unit = hay[hay_start + i];
    for (int32_t j = 0; j < set_len; j++) {
      if (set[set_start + j] == unit) {
        return 1;
      }
    }
  }
  return 0;
}

static uint16_t *mb_string_from_ascii(const char *text, int32_t len) {
  uint16_t *payload = moonbit_make_string_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(unsigned char)text[i];
  }
  return payload;
}

/* `uint16_t *mb_int_to_string(int32_t value)` — fresh owned String
 * holding the decimal representation of `value`. */
uint16_t *mb_int_to_string(int32_t value) {
  char buf[16];
  int n = snprintf(buf, sizeof(buf), "%d", (int)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

uint16_t *mb_int64_to_string(int64_t value) {
  char buf[24];
  int n = snprintf(buf, sizeof(buf), "%lld", (long long)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

uint16_t *mb_uint_to_string(int32_t value) {
  char buf[16];
  int n = snprintf(buf, sizeof(buf), "%llu",
                   (unsigned long long)(uint32_t)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

uint16_t *mb_uint64_to_string(int64_t value) {
  char buf[24];
  int n = snprintf(buf, sizeof(buf), "%llu",
                   (unsigned long long)(uint64_t)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

uint16_t *mb_bool_to_string(int32_t value) {
  const char *text = value ? "true" : "false";
  int32_t len = value ? 4 : 5;
  uint16_t *payload = moonbit_make_string_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(unsigned char)text[i];
  }
  return payload;
}

uint16_t *mb_float_to_string(float value) {
  char buf[32];
  int n = snprintf(buf, sizeof(buf), "%.9g", (double)value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

uint16_t *mb_double_to_string(double value) {
  char buf[32];
  int n = snprintf(buf, sizeof(buf), "%.17g", value);
  if (n < 0) {
    abort();
  }
  return mb_string_from_ascii(buf, n);
}

/* Integer `to_string(radix~)` helpers: decimal/hex fast paths share
 * the digit loop with the generic radix conversion. `radix` is an
 * `Int32`; out-of-range radices abort, matching core's
 * `Int::to_string` / `UInt::to_string` validation. Signed values
 * render a leading '-' for negatives (the magnitude is computed in
 * the unsigned domain so the minimum value formats correctly). */
static uint16_t *mb_int_radix_to_string(uint64_t mag, int negative, int32_t radix) {
  char buf[66];
  int n = 0;
  if (mag == 0) {
    buf[n++] = '0';
  } else {
    char rev[66];
    int m = 0;
    while (mag > 0) {
      int d = (int)(mag % (uint64_t)radix);
      mag /= (uint64_t)radix;
      rev[m++] = (char)(d < 10 ? '0' + d : 'a' + (d - 10));
    }
    while (m > 0) {
      buf[n++] = rev[--m];
    }
  }
  if (negative) {
    memmove(buf + 1, buf, (size_t)n);
    buf[0] = '-';
    n++;
  }
  return mb_string_from_ascii(buf, n);
}

static void mb_check_radix(int32_t radix) {
  if (radix < 2 || radix > 36) {
    abort();
  }
}

uint16_t *mb_int_to_string_radix(int32_t value, int32_t radix) {
  mb_check_radix(radix);
  if (value < 0) {
    return mb_int_radix_to_string((uint64_t)(uint32_t)(-(value + 1)) + 1, 1, radix);
  }
  return mb_int_radix_to_string((uint64_t)(uint32_t)value, 0, radix);
}

uint16_t *mb_int64_to_string_radix(int64_t value, int32_t radix) {
  mb_check_radix(radix);
  if (value < 0) {
    return mb_int_radix_to_string((uint64_t)(-(value + 1)) + 1, 1, radix);
  }
  return mb_int_radix_to_string((uint64_t)value, 0, radix);
}

uint16_t *mb_uint_to_string_radix(int32_t value, int32_t radix) {
  mb_check_radix(radix);
  return mb_int_radix_to_string((uint64_t)(uint32_t)value, 0, radix);
}

uint16_t *mb_uint64_to_string_radix(int64_t value, int32_t radix) {
  mb_check_radix(radix);
  return mb_int_radix_to_string((uint64_t)value, 0, radix);
}

/* Shared radix-0 integer parsing, mirroring core `internal/strconv`
 * `parse_int` / `parse_int64` / `parse_uint` / `parse_uint64` with
 * the default `radix~ = 0`: an optional leading '+'/'-' for the
 * signed forms, a `0x`/`0X` (base 16), `0o`/`0O` (base 8) or
 * `0b`/`0B` (base 2) prefix, otherwise base 10, and single '_'
 * separators between digits. The magnitude is accumulated as a
 * `uint64_t` and checked against the target range on every step;
 * on any syntax or range error the owned reference is decref'd and
 * the process traps via `abort()`. */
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

static int mb_parse_int_radix0(const uint16_t *s, int32_t len,
                               uint64_t limit, int signed_form,
                               uint64_t *out) {
  int32_t i = 0;
  int neg = 0;
  if (len > 0 && (s[0] == '+' || s[0] == '-')) {
    if (!signed_form) {
      goto fail;
    }
    neg = s[0] == '-';
    i = 1;
  }
  if (i >= len) {
    goto fail;
  }
  int radix = 10;
  if (i + 1 < len && s[i] == '0' &&
      (s[i + 1] == 'x' || s[i + 1] == 'X' || s[i + 1] == 'o' ||
       s[i + 1] == 'O' || s[i + 1] == 'b' || s[i + 1] == 'B')) {
    radix = s[i + 1] == 'x' || s[i + 1] == 'X'
                ? 16
                : s[i + 1] == 'o' || s[i + 1] == 'O' ? 8
                                                      : 2;
    i += 2;
    if (i < len && s[i] == '_') {
      i++;
    }
  }
  if (i >= len) {
    goto fail;
  }
  uint64_t acc = 0;
  int prev_digit = 0;
  for (; i < len; i++) {
    uint16_t c = s[i];
    if (c == '_') {
      if (!prev_digit || i + 1 >= len ||
          mb_parse_digit_value(s[i + 1]) < 0 ||
          mb_parse_digit_value(s[i + 1]) >= radix) {
        goto fail;
      }
      prev_digit = 0;
      continue;
    }
    int d = mb_parse_digit_value(c);
    if (d < 0 || d >= radix) {
      goto fail;
    }
    if (acc > (limit - (uint64_t)d) / (uint64_t)radix) {
      goto fail;
    }
    acc = acc * (uint64_t)radix + (uint64_t)d;
    prev_digit = 1;
  }
  if (!prev_digit) {
    goto fail;
  }
  *out = acc;
  return neg;
fail:
  return -1;
}

static int32_t mb_parse_int32_radix0(const uint16_t *s) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(
      s, len, len > 0 && s[0] == '-' ? (uint64_t)INT32_MAX + 1U
                                     : (uint64_t)INT32_MAX,
      1, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    abort();
  }
  return neg ? (int32_t)(0 - (int64_t)acc) : (int32_t)acc;
}

static int64_t mb_parse_int64_radix0(const uint16_t *s) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(
      s, len, len > 0 && s[0] == '-' ? (uint64_t)INT64_MAX + 1U
                                     : (uint64_t)INT64_MAX,
      1, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    abort();
  }
  return neg ? (int64_t)(0 - (int64_t)acc) : (int64_t)acc;
}

static int32_t mb_parse_uint32_radix0(const uint16_t *s) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(s, len, (uint64_t)UINT32_MAX, 0, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    abort();
  }
  return (int32_t)acc;
}

static int64_t mb_parse_uint64_radix0(const uint16_t *s) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(s, len, (uint64_t)UINT64_MAX, 0, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    abort();
  }
  return (int64_t)acc;
}

int32_t mb_parse_int(const uint16_t *s) { return mb_parse_int32_radix0(s); }
int64_t mb_parse_int64(const uint16_t *s) { return mb_parse_int64_radix0(s); }
int32_t mb_parse_uint(const uint16_t *s) { return mb_parse_uint32_radix0(s); }
int64_t mb_parse_uint64(const uint16_t *s) { return mb_parse_uint64_radix0(s); }

/* Fallible `mb_parse_*` variants for `try`-guarded calls: a syntax /
 * range error is reported as 0 with a fresh `Failure` message left in
 * `mb_parse_error` (the frontend's `try` consumes it immediately). */
static uint16_t *mb_parse_error_msg = NULL;
uint16_t *mb_parse_error(void) { return mb_parse_error_msg; }

static int32_t mb_parse_int32_try_impl(const uint16_t *s, int32_t *out) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(
      s, len, len > 0 && s[0] == '-' ? (uint64_t)INT32_MAX + 1U
                                     : (uint64_t)INT32_MAX,
      1, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = neg ? (int32_t)(0 - (int64_t)acc) : (int32_t)acc;
  return 1;
}

int32_t mb_parse_int_try(const uint16_t *s, int32_t *out) {
  return mb_parse_int32_try_impl(s, out);
}

int32_t mb_parse_int64_try(const uint16_t *s, int64_t *out) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(
      s, len, len > 0 && s[0] == '-' ? (uint64_t)INT64_MAX + 1U
                                     : (uint64_t)INT64_MAX,
      1, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = neg ? (int64_t)(0 - (int64_t)acc) : (int64_t)acc;
  return 1;
}

int32_t mb_parse_uint_try(const uint16_t *s, int32_t *out) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(s, len, (uint64_t)UINT32_MAX, 0, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = (int32_t)acc;
  return 1;
}

int32_t mb_parse_uint64_try(const uint16_t *s, int64_t *out) {
  int32_t len = mb_length(s);
  uint64_t acc = 0;
  int neg = mb_parse_int_radix0(s, len, (uint64_t)UINT64_MAX, 0, &acc);
  moonbit_decref((void *)s);
  if (neg < 0) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = (int64_t)acc;
  return 1;
}

int32_t mb_parse_double_try(const uint16_t *s, double *out) {
  if (s == NULL) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  int32_t len = mb_length(s);
  if (len == 0 || len >= 256) {
    moonbit_decref((void *)s);
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  char buf[256];
  int32_t out_len = 0;
  int32_t prev_is_digit = 0;
  for (int32_t i = 0; i < len; i++) {
    if (s[i] > 0x7F) {
      moonbit_decref((void *)s);
      mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
      return 0;
    }
    if (s[i] == '_') {
      if (!prev_is_digit || i + 1 >= len || s[i + 1] < '0' ||
          s[i + 1] > '9') {
        moonbit_decref((void *)s);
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
  moonbit_decref((void *)s);
  if (end != buf + out_len) {
    mb_parse_error_msg = mb_string_from_ascii("invalid syntax", 14);
    return 0;
  }
  *out = value;
  return 1;
}

double mb_parse_double(const uint16_t *s) {
  if (s == NULL) {
    abort();
  }
  int32_t len = mb_length(s);
  if (len == 0) {
    moonbit_decref((void *)s);
    abort();
  }
  char buf[256];
  if (len >= (int32_t)sizeof(buf)) {
    moonbit_decref((void *)s);
    abort();
  }
  int32_t out = 0;
  int32_t prev_is_digit = 0;
  for (int32_t i = 0; i < len; i++) {
    if (s[i] > 0x7F) {
      moonbit_decref((void *)s);
      abort();
    }
    if (s[i] == '_') {
      if (!prev_is_digit || i + 1 >= len || s[i + 1] < '0' ||
          s[i + 1] > '9') {
        moonbit_decref((void *)s);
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
    moonbit_decref((void *)s);
    abort();
  }
  moonbit_decref((void *)s);
  return value;
}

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

static uint16_t *mb_utf8_to_string(const uint8_t *data, size_t len);

/* `uint16_t *mb_string_from_bytes(const uint8_t *data)` — decode a
 * fresh owned Bytes (UTF-8) into a fresh String, decref'ing the
 * Bytes. On an invalid sequence returns a fresh empty String. */
uint16_t *mb_string_from_bytes(const uint8_t *data) {
  uint16_t *result = NULL;
  if (data != NULL) {
    result = mb_utf8_to_string(data, (size_t)mb_length(data));
  }
  moonbit_decref((void *)data);
  if (result == NULL) {
    result = moonbit_make_string_raw(0);
  }
  return result;
}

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
  uint16_t *payload = moonbit_make_string_raw((int32_t)out);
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
 * fresh owned String as fresh UTF-8 Bytes, decref'ing the String.
 * Returns a fresh empty Bytes on an unpaired surrogate. */
uint8_t *mb_bytes_from_string(const uint16_t *s) {
  int32_t len = mb_length(s);
  char *utf8 = mb_utf16_to_utf8(s, len);
  moonbit_decref((void *)s);
  if (utf8 == NULL) {
    return moonbit_make_bytes_raw(0);
  }
  size_t n = strlen(utf8);
  uint8_t *payload = moonbit_make_bytes_raw((int32_t)n);
  memcpy(payload, utf8, n);
  free(utf8);
  return payload;
}

/* `int32_t mb_fs_read_file(const uint16_t *path, uint16_t **out)` —
 * read the whole file at `path` (UTF-16) into a fresh String stored
 * in `*out`; returns 1 on success, 0 with a fresh `Failure` message
 * on failure. `path` is decref'd. */
int32_t mb_fs_read_file(const uint16_t *path, uint16_t **out) {
  int32_t len = mb_length(path);
  char *cpath = mb_utf16_to_utf8(path, len);
  moonbit_decref((void *)path);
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
 * — write the Bytes `data` to `path`, creating or truncating the
 * file; returns 1 on success, 0 with a fresh `Failure` message on
 * failure. Both arguments are decref'd. */
int32_t mb_fs_write_file(const uint16_t *path, const uint8_t *data) {
  int32_t path_len = mb_length(path);
  int32_t data_len = mb_length(data);
  char *cpath = mb_utf16_to_utf8(path, path_len);
  if (cpath == NULL) {
    moonbit_decref((void *)path);
    moonbit_decref((void *)data);
    mb_parse_error_msg = mb_string_from_ascii("invalid path encoding", 21);
    return 0;
  }
  FILE *f = fopen(cpath, "wb");
  if (f == NULL) {
    int saved_errno = errno;
    free(cpath);
    moonbit_decref((void *)path);
    moonbit_decref((void *)data);
    errno = saved_errno;
    mb_fs_set_error("write_file");
    return 0;
  }
  uint8_t *copy = (uint8_t *)malloc((size_t)data_len > 0 ? (size_t)data_len : 1);
  if (copy == NULL) {
    fclose(f);
    free(cpath);
    moonbit_decref((void *)path);
    moonbit_decref((void *)data);
    mb_parse_error_msg = mb_string_from_ascii("out of memory", 13);
    return 0;
  }
  memcpy(copy, data, (size_t)data_len);
  moonbit_decref((void *)path);
  moonbit_decref((void *)data);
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
 * exists, 0 otherwise. `path` is decref'd. */
int32_t mb_fs_exists(const uint16_t *path) {
  int32_t len = mb_length(path);
  char *cpath = mb_utf16_to_utf8(path, len);
  moonbit_decref((void *)path);
  if (cpath == NULL) {
    return 0;
  }
  int result = access(cpath, F_OK) == 0;
  free(cpath);
  return result;
}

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

/* `void mb_print_string(uint16_t *s)` — write `s` to stdout without
 * a newline, then decref `s` (the caller hands over its owned
 * reference). `void mb_println_string` additionally appends a
 * newline and flushes, so a subsequent trap still leaves the
 * printed text visible. */
void mb_print_string(const uint16_t *s) {
  if (s != NULL) {
    int32_t len = mb_length(s);
    for (int32_t i = 0; i < len; i++) {
      mb_write_utf16_unit(s[i]);
    }
  }
  moonbit_decref((void *)s);
}

void mb_println_string(const uint16_t *s) {
  mb_print_string(s);
  fputc('\n', stdout);
  fflush(stdout);
}

/* UTF-8 writer for stderr, mirroring `mb_write_utf16_unit`. */
static void mb_write_utf16_unit_stderr(uint16_t unit) {
  if (unit < 0x80) {
    fputc((int)unit, stderr);
  } else if (unit < 0x800) {
    fputc(0xC0 | (unit >> 6), stderr);
    fputc(0x80 | (unit & 0x3F), stderr);
  } else {
    fputc(0xE0 | (unit >> 12), stderr);
    fputc(0x80 | ((unit >> 6) & 0x3F), stderr);
    fputc(0x80 | (unit & 0x3F), stderr);
  }
}

/* `void mb_eprintln_string(uint16_t *s)` — write `s` to stderr
 * with a newline and flush, then decref `s` (the inline
 * `"%eprintln"` primitive). */
void mb_eprintln_string(const uint16_t *s) {
  if (s != NULL) {
    int32_t len = mb_length(s);
    for (int32_t i = 0; i < len; i++) {
      mb_write_utf16_unit_stderr(s[i]);
    }
  }
  fputc('\n', stderr);
  fflush(stderr);
  moonbit_decref((void *)s);
}

#if defined(__aarch64__)
/* MoonMIR prefixes every AArch64 symbol with a leading underscore,
 * so the generated assembly calls `_mb_*` / `_moonbit_*` names
 * while the C definitions above (and the submodule's runtime.c /
 * runtime_core.c / env.c) use the plain names. Each wrapper below
 * defines the `_`-prefixed symbol the generated code calls and
 * forwards to the plain-named implementation. */
void * mb_regular_make_raw_a64(int32_t a, int32_t b) __asm__("_" "mb_regular_make_raw");
void * mb_regular_make_raw_a64(int32_t a, int32_t b) { return mb_regular_make_raw(a, b); }
void * mb_regular_make_raw_tagged_a64(int32_t a, int32_t b, int32_t c) __asm__("_" "mb_regular_make_raw_tagged");
void * mb_regular_make_raw_tagged_a64(int32_t a, int32_t b, int32_t c) { return mb_regular_make_raw_tagged(a, b, c); }
void mb_init_layouts_a64(const uint32_t *a) __asm__("_" "mb_init_layouts");
void  mb_init_layouts_a64(const uint32_t *a) { mb_init_layouts(a); }
void mb_abort_a64() __asm__("_" "mb_abort");
void  mb_abort_a64() { mb_abort(); }
void moonbit_panic_a64() __asm__("_" "moonbit_panic");
void  moonbit_panic_a64() { moonbit_panic(); }
int32_t moonbit_is_unique_ptr_a64(void *a) __asm__("_" "moonbit_is_unique_ptr");
int32_t moonbit_is_unique_ptr_a64(void *a) { return moonbit_is_unique_ptr(a); }
void * moonbit_malloc_a64(size_t a) __asm__("_" "moonbit_malloc");
void * moonbit_malloc_a64(size_t a) { return moonbit_malloc(a); }
void moonbit_deferred_free_a64(void *a) __asm__("_" "moonbit_deferred_free");
void  moonbit_deferred_free_a64(void *a) { moonbit_deferred_free(a); }
void * mb_alloc_raw_a64(int32_t a) __asm__("_" "mb_alloc_raw");
void * mb_alloc_raw_a64(int32_t a) { return mb_alloc_raw(a); }
void mb_free_raw_a64(void *a) __asm__("_" "mb_free_raw");
void  mb_free_raw_a64(void *a) { mb_free_raw(a); }
int32_t mb_string_compare_a64(const uint16_t *a, const uint16_t *b) __asm__("_" "mb_string_compare");
int32_t mb_string_compare_a64(const uint16_t *a, const uint16_t *b) { return mb_string_compare(a, b); }
int32_t mb_udiv32_a64(int32_t a, int32_t b) __asm__("_" "mb_udiv32");
int32_t mb_udiv32_a64(int32_t a, int32_t b) { return mb_udiv32(a, b); }
int32_t mb_urem32_a64(int32_t a, int32_t b) __asm__("_" "mb_urem32");
int32_t mb_urem32_a64(int32_t a, int32_t b) { return mb_urem32(a, b); }
int64_t mb_udiv64_a64(int64_t a, int64_t b) __asm__("_" "mb_udiv64");
int64_t mb_udiv64_a64(int64_t a, int64_t b) { return mb_udiv64(a, b); }
int64_t mb_urem64_a64(int64_t a, int64_t b) __asm__("_" "mb_urem64");
int64_t mb_urem64_a64(int64_t a, int64_t b) { return mb_urem64(a, b); }
float mb_fmod32_a64(float a, float b) __asm__("_" "mb_fmod32");
float mb_fmod32_a64(float a, float b) { return mb_fmod32(a, b); }
double mb_fmod64_a64(double a, double b) __asm__("_" "mb_fmod64");
double mb_fmod64_a64(double a, double b) { return mb_fmod64(a, b); }
int32_t mb_clz32_a64(int32_t a) __asm__("_" "mb_clz32");
int32_t mb_clz32_a64(int32_t a) { return mb_clz32(a); }
int32_t mb_clz64_a64(int64_t a) __asm__("_" "mb_clz64");
int32_t mb_clz64_a64(int64_t a) { return mb_clz64(a); }
int32_t mb_ctz32_a64(int32_t a) __asm__("_" "mb_ctz32");
int32_t mb_ctz32_a64(int32_t a) { return mb_ctz32(a); }
int32_t mb_ctz64_a64(int64_t a) __asm__("_" "mb_ctz64");
int32_t mb_ctz64_a64(int64_t a) { return mb_ctz64(a); }
int32_t mb_popcnt32_a64(int32_t a) __asm__("_" "mb_popcnt32");
int32_t mb_popcnt32_a64(int32_t a) { return mb_popcnt32(a); }
int32_t mb_popcnt64_a64(int64_t a) __asm__("_" "mb_popcnt64");
int32_t mb_popcnt64_a64(int64_t a) { return mb_popcnt64(a); }
double mb_sqrt64_a64(double a) __asm__("_" "mb_sqrt64");
double mb_sqrt64_a64(double a) { return mb_sqrt64(a); }
double mb_floor64_a64(double a) __asm__("_" "mb_floor64");
double mb_floor64_a64(double a) { return mb_floor64(a); }
double mb_pow64_a64(double a, double b) __asm__("_" "mb_pow64");
double mb_pow64_a64(double a, double b) { return mb_pow64(a, b); }
float mb_sqrt32_a64(float a) __asm__("_" "mb_sqrt32");
float mb_sqrt32_a64(float a) { return mb_sqrt32(a); }
float mb_floor32_a64(float a) __asm__("_" "mb_floor32");
float mb_floor32_a64(float a) { return mb_floor32(a); }
float mb_ceil32_a64(float a) __asm__("_" "mb_ceil32");
float mb_ceil32_a64(float a) { return mb_ceil32(a); }
double mb_ceil64_a64(double a) __asm__("_" "mb_ceil64");
double mb_ceil64_a64(double a) { return mb_ceil64(a); }
float mb_trunc32_a64(float a) __asm__("_" "mb_trunc32");
float mb_trunc32_a64(float a) { return mb_trunc32(a); }
double mb_trunc64_a64(double a) __asm__("_" "mb_trunc64");
double mb_trunc64_a64(double a) { return mb_trunc64(a); }
float mb_nearest32_a64(float a) __asm__("_" "mb_nearest32");
float mb_nearest32_a64(float a) { return mb_nearest32(a); }
double mb_nearest64_a64(double a) __asm__("_" "mb_nearest64");
double mb_nearest64_a64(double a) { return mb_nearest64(a); }
int32_t mb_string_char_length_a64(const uint16_t *a) __asm__("_" "mb_string_char_length");
int32_t mb_string_char_length_a64(const uint16_t *a) { return mb_string_char_length(a); }
int32_t mb_string_unsafe_char_at_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_unsafe_char_at");
int32_t mb_string_unsafe_char_at_a64(const uint16_t *a, int32_t b) { return mb_string_unsafe_char_at(a, b); }
uint16_t * mb_string_repeat_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_repeat");
uint16_t * mb_string_repeat_a64(const uint16_t *a, int32_t b) { return mb_string_repeat(a, b); }
uint16_t * mb_string_escape_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_escape");
uint16_t * mb_string_escape_a64(const uint16_t *a, int32_t b) { return mb_string_escape(a, b); }
uint16_t * mb_char_escape_a64(int32_t a, int32_t b) __asm__("_" "mb_char_escape");
uint16_t * mb_char_escape_a64(int32_t a, int32_t b) { return mb_char_escape(a, b); }
int mb_bytes_equal_a64(const uint8_t *a, const uint8_t *b) __asm__("_" "mb_bytes_equal");
int mb_bytes_equal_a64(const uint8_t *a, const uint8_t *b) { return mb_bytes_equal(a, b); }
void mb_hasher_combine_bytes_a64(uint32_t *acc, const uint8_t *bytes) __asm__("_" "mb_hasher_combine_bytes");
void mb_hasher_combine_bytes_a64(uint32_t *acc, const uint8_t *bytes) { mb_hasher_combine_bytes(acc, bytes); }
void mb_hasher_combine_string_a64(uint32_t *acc, const uint16_t *s) __asm__("_" "mb_hasher_combine_string");
void mb_hasher_combine_string_a64(uint32_t *acc, const uint16_t *s) { mb_hasher_combine_string(acc, s); }
int32_t mb_hasher_finalize_a64(uint32_t acc) __asm__("_" "mb_hasher_finalize");
int32_t mb_hasher_finalize_a64(uint32_t acc) { return mb_hasher_finalize(acc); }
uint64_t mb_f64_to_u64_a64(double a) __asm__("_" "mb_f64_to_u64");
uint64_t mb_f64_to_u64_a64(double a) { return mb_f64_to_u64(a); }
void mb_eprintln_string_a64(const uint16_t *a) __asm__("_" "mb_eprintln_string");
void  mb_eprintln_string_a64(const uint16_t *a) { mb_eprintln_string(a); }
void * mb_ref_valtype_array_make_raw_a64(int32_t a, int32_t b, int32_t c) __asm__("_" "mb_ref_valtype_array_make_raw");
void * mb_ref_valtype_array_make_raw_a64(int32_t a, int32_t b, int32_t c) { return mb_ref_valtype_array_make_raw(a, b, c); }
void mb_array_push_inplace_a64(void *a, void *b, int32_t c, int32_t d) __asm__("_" "mb_array_push_inplace");
void mb_array_push_inplace_a64(void *a, void *b, int32_t c, int32_t d) { mb_array_push_inplace(a, b, c, d); }
void mb_array_append_inplace_a64(void *a, void *b, int32_t c, int32_t d) __asm__("_" "mb_array_append_inplace");
void mb_array_append_inplace_a64(void *a, void *b, int32_t c, int32_t d) { mb_array_append_inplace(a, b, c, d); }
/* `mb_array_layout_offset` is generated by the frontend (a
 * zero-arg getter returning the "Array" layout-table offset), not
 * defined here. On AArch64 MoonMIR emits it only under the
 * underscore-prefixed name, so C callers need a plain-named
 * forwarder. */
extern int32_t _mb_array_layout_offset(void);
int32_t mb_array_layout_offset(void) { return _mb_array_layout_offset(); }
void * mb_array_push_int_a64(int32_t *a, int32_t b) __asm__("_" "mb_array_push_int");
void * mb_array_push_int_a64(int32_t *a, int32_t b) { return mb_array_push_int(a, b); }
void * mb_array_push_int64_a64(int64_t *a, int64_t b) __asm__("_" "mb_array_push_int64");
void * mb_array_push_int64_a64(int64_t *a, int64_t b) { return mb_array_push_int64(a, b); }
void * mb_array_push_float_a64(float *a, float b) __asm__("_" "mb_array_push_float");
void * mb_array_push_float_a64(float *a, float b) { return mb_array_push_float(a, b); }
void * mb_array_push_double_a64(double *a, double b) __asm__("_" "mb_array_push_double");
void * mb_array_push_double_a64(double *a, double b) { return mb_array_push_double(a, b); }
void * mb_array_push_bool_a64(uint8_t *a, int32_t b) __asm__("_" "mb_array_push_bool");
void * mb_array_push_bool_a64(uint8_t *a, int32_t b) { return mb_array_push_bool(a, b); }
void * mb_array_push_ref_a64(void **a, void *b) __asm__("_" "mb_array_push_ref");
void * mb_array_push_ref_a64(void **a, void *b) { return mb_array_push_ref(a, b); }
void * mb_array_append_int_a64(int32_t *a, int32_t *b) __asm__("_" "mb_array_append_int");
void * mb_array_append_int_a64(int32_t *a, int32_t *b) { return mb_array_append_int(a, b); }
void * mb_array_append_int64_a64(int64_t *a, int64_t *b) __asm__("_" "mb_array_append_int64");
void * mb_array_append_int64_a64(int64_t *a, int64_t *b) { return mb_array_append_int64(a, b); }
void * mb_array_append_float_a64(float *a, float *b) __asm__("_" "mb_array_append_float");
void * mb_array_append_float_a64(float *a, float *b) { return mb_array_append_float(a, b); }
void * mb_array_append_double_a64(double *a, double *b) __asm__("_" "mb_array_append_double");
void * mb_array_append_double_a64(double *a, double *b) { return mb_array_append_double(a, b); }
void * mb_array_append_bool_a64(uint8_t *a, uint8_t *b) __asm__("_" "mb_array_append_bool");
void * mb_array_append_bool_a64(uint8_t *a, uint8_t *b) { return mb_array_append_bool(a, b); }
void * mb_array_append_ref_a64(void **a, void **b) __asm__("_" "mb_array_append_ref");
void * mb_array_append_ref_a64(void **a, void **b) { return mb_array_append_ref(a, b); }
int mb_string_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) __asm__("_" "mb_string_range_equal");
int mb_string_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) { return mb_string_range_equal(a, b, c, d, e); }
int mb_bytes_range_equal_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) __asm__("_" "mb_bytes_range_equal");
int mb_bytes_range_equal_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) { return mb_bytes_range_equal(a, b, c, d, e); }
uint16_t mb_bytes_read_16le_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_16le");
uint16_t mb_bytes_read_16le_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_16le(a, b); }
uint16_t mb_bytes_read_16be_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_16be");
uint16_t mb_bytes_read_16be_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_16be(a, b); }
uint32_t mb_bytes_read_32le_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_32le");
uint32_t mb_bytes_read_32le_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_32le(a, b); }
uint32_t mb_bytes_read_32be_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_32be");
uint32_t mb_bytes_read_32be_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_32be(a, b); }
uint64_t mb_bytes_read_64le_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_64le");
uint64_t mb_bytes_read_64le_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_64le(a, b); }
uint64_t mb_bytes_read_64be_a64(const uint8_t *a, int32_t b) __asm__("_" "mb_bytes_read_64be");
uint64_t mb_bytes_read_64be_a64(const uint8_t *a, int32_t b) { return mb_bytes_read_64be(a, b); }
void mb_bytes_write_16le_a64(uint8_t *a, int32_t b, uint16_t c) __asm__("_" "mb_bytes_write_16le");
void mb_bytes_write_16le_a64(uint8_t *a, int32_t b, uint16_t c) { mb_bytes_write_16le(a, b, c); }
void mb_bytes_write_16be_a64(uint8_t *a, int32_t b, uint16_t c) __asm__("_" "mb_bytes_write_16be");
void mb_bytes_write_16be_a64(uint8_t *a, int32_t b, uint16_t c) { mb_bytes_write_16be(a, b, c); }
void mb_bytes_write_32le_a64(uint8_t *a, int32_t b, uint32_t c) __asm__("_" "mb_bytes_write_32le");
void mb_bytes_write_32le_a64(uint8_t *a, int32_t b, uint32_t c) { mb_bytes_write_32le(a, b, c); }
void mb_bytes_write_32be_a64(uint8_t *a, int32_t b, uint32_t c) __asm__("_" "mb_bytes_write_32be");
void mb_bytes_write_32be_a64(uint8_t *a, int32_t b, uint32_t c) { mb_bytes_write_32be(a, b, c); }
void mb_bytes_write_64le_a64(uint8_t *a, int32_t b, uint64_t c) __asm__("_" "mb_bytes_write_64le");
void mb_bytes_write_64le_a64(uint8_t *a, int32_t b, uint64_t c) { mb_bytes_write_64le(a, b, c); }
void mb_bytes_write_64be_a64(uint8_t *a, int32_t b, uint64_t c) __asm__("_" "mb_bytes_write_64be");
void mb_bytes_write_64be_a64(uint8_t *a, int32_t b, uint64_t c) { mb_bytes_write_64be(a, b, c); }
uint16_t mb_fixedarray_read_16le_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_16le");
uint16_t mb_fixedarray_read_16le_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_16le(a, b); }
uint16_t mb_fixedarray_read_16be_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_16be");
uint16_t mb_fixedarray_read_16be_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_16be(a, b); }
uint32_t mb_fixedarray_read_32le_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_32le");
uint32_t mb_fixedarray_read_32le_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_32le(a, b); }
uint32_t mb_fixedarray_read_32be_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_32be");
uint32_t mb_fixedarray_read_32be_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_32be(a, b); }
uint64_t mb_fixedarray_read_64le_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_64le");
uint64_t mb_fixedarray_read_64le_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_64le(a, b); }
uint64_t mb_fixedarray_read_64be_a64(const int32_t *a, int32_t b) __asm__("_" "mb_fixedarray_read_64be");
uint64_t mb_fixedarray_read_64be_a64(const int32_t *a, int32_t b) { return mb_fixedarray_read_64be(a, b); }
void mb_fixedarray_write_16le_a64(int32_t *a, int32_t b, uint16_t c) __asm__("_" "mb_fixedarray_write_16le");
void mb_fixedarray_write_16le_a64(int32_t *a, int32_t b, uint16_t c) { mb_fixedarray_write_16le(a, b, c); }
void mb_fixedarray_write_16be_a64(int32_t *a, int32_t b, uint16_t c) __asm__("_" "mb_fixedarray_write_16be");
void mb_fixedarray_write_16be_a64(int32_t *a, int32_t b, uint16_t c) { mb_fixedarray_write_16be(a, b, c); }
void mb_fixedarray_write_32le_a64(int32_t *a, int32_t b, uint32_t c) __asm__("_" "mb_fixedarray_write_32le");
void mb_fixedarray_write_32le_a64(int32_t *a, int32_t b, uint32_t c) { mb_fixedarray_write_32le(a, b, c); }
void mb_fixedarray_write_32be_a64(int32_t *a, int32_t b, uint32_t c) __asm__("_" "mb_fixedarray_write_32be");
void mb_fixedarray_write_32be_a64(int32_t *a, int32_t b, uint32_t c) { mb_fixedarray_write_32be(a, b, c); }
void mb_fixedarray_write_64le_a64(int32_t *a, int32_t b, uint64_t c) __asm__("_" "mb_fixedarray_write_64le");
void mb_fixedarray_write_64le_a64(int32_t *a, int32_t b, uint64_t c) { mb_fixedarray_write_64le(a, b, c); }
void mb_fixedarray_write_64be_a64(int32_t *a, int32_t b, uint64_t c) __asm__("_" "mb_fixedarray_write_64be");
void mb_fixedarray_write_64be_a64(int32_t *a, int32_t b, uint64_t c) { mb_fixedarray_write_64be(a, b, c); }
uint16_t * mb_string_substring_a64(const uint16_t *a, int32_t b, int32_t c) __asm__("_" "mb_string_substring");
uint16_t * mb_string_substring_a64(const uint16_t *a, int32_t b, int32_t c) { return mb_string_substring(a, b, c); }
int32_t mb_string_index_of_a64(const uint16_t *a, const uint16_t *b) __asm__("_" "mb_string_index_of");
int32_t mb_string_index_of_a64(const uint16_t *a, const uint16_t *b) { return mb_string_index_of(a, b); }
void ** mb_string_split_a64(const uint16_t *a, const uint16_t *b, int32_t *c) __asm__("_" "mb_string_split");
void ** mb_string_split_a64(const uint16_t *a, const uint16_t *b, int32_t *c) { return mb_string_split(a, b, c); }
uint16_t * mb_string_trim_a64(const uint16_t *a, const uint16_t *b, int32_t c) __asm__("_" "mb_string_trim");
uint16_t * mb_string_trim_a64(const uint16_t *a, const uint16_t *b, int32_t c) { return mb_string_trim(a, b, c); }
uint16_t * mb_string_case_fold_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_case_fold");
uint16_t * mb_string_case_fold_a64(const uint16_t *a, int32_t b) { return mb_string_case_fold(a, b); }
uint16_t * mb_int_to_string_a64(int32_t a) __asm__("_" "mb_int_to_string");
uint16_t * mb_int_to_string_a64(int32_t a) { return mb_int_to_string(a); }
uint16_t * mb_int64_to_string_a64(int64_t a) __asm__("_" "mb_int64_to_string");
uint16_t * mb_int64_to_string_a64(int64_t a) { return mb_int64_to_string(a); }
uint16_t * mb_uint_to_string_a64(int32_t a) __asm__("_" "mb_uint_to_string");
uint16_t * mb_uint_to_string_a64(int32_t a) { return mb_uint_to_string(a); }
uint16_t * mb_uint64_to_string_a64(int64_t a) __asm__("_" "mb_uint64_to_string");
uint16_t * mb_uint64_to_string_a64(int64_t a) { return mb_uint64_to_string(a); }
uint16_t * mb_bool_to_string_a64(int32_t a) __asm__("_" "mb_bool_to_string");
uint16_t * mb_bool_to_string_a64(int32_t a) { return mb_bool_to_string(a); }
uint16_t * mb_float_to_string_a64(float a) __asm__("_" "mb_float_to_string");
uint16_t * mb_float_to_string_a64(float a) { return mb_float_to_string(a); }
uint16_t * mb_double_to_string_a64(double a) __asm__("_" "mb_double_to_string");
uint16_t * mb_double_to_string_a64(double a) { return mb_double_to_string(a); }
int32_t mb_parse_int_a64(const uint16_t *a) __asm__("_" "mb_parse_int");
int32_t mb_parse_int_a64(const uint16_t *a) { return mb_parse_int(a); }
int64_t mb_parse_int64_a64(const uint16_t *a) __asm__("_" "mb_parse_int64");
int64_t mb_parse_int64_a64(const uint16_t *a) { return mb_parse_int64(a); }
int32_t mb_parse_uint_a64(const uint16_t *a) __asm__("_" "mb_parse_uint");
int32_t mb_parse_uint_a64(const uint16_t *a) { return mb_parse_uint(a); }
int64_t mb_parse_uint64_a64(const uint16_t *a) __asm__("_" "mb_parse_uint64");
int64_t mb_parse_uint64_a64(const uint16_t *a) { return mb_parse_uint64(a); }
double mb_parse_double_a64(const uint16_t *a) __asm__("_" "mb_parse_double");
double mb_parse_double_a64(const uint16_t *a) { return mb_parse_double(a); }
int32_t mb_parse_int_try_a64(const uint16_t *a, int32_t *b) __asm__("_" "mb_parse_int_try");
int32_t mb_parse_int_try_a64(const uint16_t *a, int32_t *b) { return mb_parse_int_try(a, b); }
int32_t mb_parse_int64_try_a64(const uint16_t *a, int64_t *b) __asm__("_" "mb_parse_int64_try");
int32_t mb_parse_int64_try_a64(const uint16_t *a, int64_t *b) { return mb_parse_int64_try(a, b); }
int32_t mb_parse_uint_try_a64(const uint16_t *a, int32_t *b) __asm__("_" "mb_parse_uint_try");
int32_t mb_parse_uint_try_a64(const uint16_t *a, int32_t *b) { return mb_parse_uint_try(a, b); }
int32_t mb_parse_uint64_try_a64(const uint16_t *a, int64_t *b) __asm__("_" "mb_parse_uint64_try");
int32_t mb_parse_uint64_try_a64(const uint16_t *a, int64_t *b) { return mb_parse_uint64_try(a, b); }
int32_t mb_parse_double_try_a64(const uint16_t *a, double *b) __asm__("_" "mb_parse_double_try");
int32_t mb_parse_double_try_a64(const uint16_t *a, double *b) { return mb_parse_double_try(a, b); }
uint16_t * mb_parse_error_a64() __asm__("_" "mb_parse_error");
uint16_t * mb_parse_error_a64() { return mb_parse_error(); }
uint16_t * mb_string_from_bytes_a64(const uint8_t *a) __asm__("_" "mb_string_from_bytes");
uint16_t * mb_string_from_bytes_a64(const uint8_t *a) { return mb_string_from_bytes(a); }
uint8_t * mb_bytes_from_string_a64(const uint16_t *a) __asm__("_" "mb_bytes_from_string");
uint8_t * mb_bytes_from_string_a64(const uint16_t *a) { return mb_bytes_from_string(a); }
int32_t mb_fs_read_file_a64(const uint16_t *a, uint16_t **b) __asm__("_" "mb_fs_read_file");
int32_t mb_fs_read_file_a64(const uint16_t *a, uint16_t **b) { return mb_fs_read_file(a, b); }
int32_t mb_fs_write_file_a64(const uint16_t *a, const uint8_t *b) __asm__("_" "mb_fs_write_file");
int32_t mb_fs_write_file_a64(const uint16_t *a, const uint8_t *b) { return mb_fs_write_file(a, b); }
int32_t mb_fs_exists_a64(const uint16_t *a) __asm__("_" "mb_fs_exists");
int32_t mb_fs_exists_a64(const uint16_t *a) { return mb_fs_exists(a); }
void mb_print_string_a64(const uint16_t *a) __asm__("_" "mb_print_string");
void  mb_print_string_a64(const uint16_t *a) { mb_print_string(a); }
void mb_println_string_a64(const uint16_t *a) __asm__("_" "mb_println_string");
void  mb_println_string_a64(const uint16_t *a) { mb_println_string(a); }
void moonbit_incref_a64(void *a) __asm__("_" "moonbit_incref");
void  moonbit_incref_a64(void *a) { moonbit_incref(a); }
void moonbit_decref_a64(void *a) __asm__("_" "moonbit_decref");
void  moonbit_decref_a64(void *a) { moonbit_decref(a); }
void moonbit_flush_cycles_a64() __asm__("_" "moonbit_flush_cycles");
void  moonbit_flush_cycles_a64() { moonbit_flush_cycles(); }
uint16_t * moonbit_make_string_raw_a64(int32_t a) __asm__("_" "moonbit_make_string_raw");
uint16_t * moonbit_make_string_raw_a64(int32_t a) { return moonbit_make_string_raw(a); }
uint8_t * moonbit_make_bytes_raw_a64(int32_t a) __asm__("_" "moonbit_make_bytes_raw");
uint8_t * moonbit_make_bytes_raw_a64(int32_t a) { return moonbit_make_bytes_raw(a); }
int32_t * moonbit_make_int32_array_raw_a64(int32_t a) __asm__("_" "moonbit_make_int32_array_raw");
int32_t * moonbit_make_int32_array_raw_a64(int32_t a) { return moonbit_make_int32_array_raw(a); }
int64_t * moonbit_make_int64_array_raw_a64(int32_t a) __asm__("_" "moonbit_make_int64_array_raw");
int64_t * moonbit_make_int64_array_raw_a64(int32_t a) { return moonbit_make_int64_array_raw(a); }
float * moonbit_make_float_array_raw_a64(int32_t a) __asm__("_" "moonbit_make_float_array_raw");
float * moonbit_make_float_array_raw_a64(int32_t a) { return moonbit_make_float_array_raw(a); }
double * moonbit_make_double_array_raw_a64(int32_t a) __asm__("_" "moonbit_make_double_array_raw");
double * moonbit_make_double_array_raw_a64(int32_t a) { return moonbit_make_double_array_raw(a); }
void ** moonbit_make_ref_array_raw_a64(int32_t a) __asm__("_" "moonbit_make_ref_array_raw");
void ** moonbit_make_ref_array_raw_a64(int32_t a) { return moonbit_make_ref_array_raw(a); }
uint16_t * moonbit_add_string_a64(uint16_t *a, uint16_t *b) __asm__("_" "moonbit_add_string");
uint16_t * moonbit_add_string_a64(uint16_t *a, uint16_t *b) { return moonbit_add_string(a, b); }
void * moonbit_malloc_array_a64(enum moonbit_block_kind a, int b, int32_t c) __asm__("_" "moonbit_malloc_array");
void * moonbit_malloc_array_a64(enum moonbit_block_kind a, int b, int32_t c) { return moonbit_malloc_array(a, b, c); }
void moonbit_allocator_init_a64() __asm__("_" "moonbit_allocator_init");
void  moonbit_allocator_init_a64() { moonbit_allocator_init(); }
uint8_t * moonbit_rt_get_env_var_a64(uint8_t *a, int32_t *b) __asm__("_" "moonbit_rt_get_env_var");
uint8_t * moonbit_rt_get_env_var_a64(uint8_t *a, int32_t *b) { return moonbit_rt_get_env_var(a, b); }
void moonbit_rt_set_env_var_a64(uint8_t *a, uint8_t *b) __asm__("_" "moonbit_rt_set_env_var");
void  moonbit_rt_set_env_var_a64(uint8_t *a, uint8_t *b) { moonbit_rt_set_env_var(a, b); }
void moonbit_rt_unset_env_var_a64(uint8_t *a) __asm__("_" "moonbit_rt_unset_env_var");
void  moonbit_rt_unset_env_var_a64(uint8_t *a) { moonbit_rt_unset_env_var(a); }
#endif
