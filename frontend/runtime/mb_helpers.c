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

/* `int32_t mb_regex_match(const uint16_t *target, int32_t start,
 * int32_t length, const uint16_t *pattern, int32_t pattern_length)`
 * for the inline `"%regex.match"` primitive (`target =~ re"..."`):
 * anchored full-string match of the target's UTF-16 code units
 * against the pattern. The pattern is validated against the
 * supported subset by the frontend's `regex_supported` (see
 * `frontend/typecheck.mbt`); this matcher accepts the same
 * language and returns 0/1. Matching is over Unicode scalar
 * values: a leading+trailing surrogate pair in the target decodes
 * to one scalar; a lone surrogate decodes to its raw unit value
 * (patterns never match a lone surrogate, since ranges are
 * scalar-bounded by the validator).
 *
 * Supported syntax: `^` / `$` anchors (tolerated, redundant with
 * the anchored match), literals, `\.` / `\n` / `\t` / `\r` /
 * `\/` escapes, `\xHH`, `\uXXXX`, `\u{...}` escapes, `.` (any
 * scalar except `\n`), character classes `[...]` with ranges,
 * negation and the same escapes, non-capturing groups `(?:...)`,
 * alternation `|`, and quantifiers `*` `+` `?` (greedy, with
 * backtracking). `()` capturing groups, lookaround, backreferences
 * and counted repetitions `{m,n}` are rejected by the validator. */

typedef struct {
  const uint16_t *units;
  int32_t len;
} RegexInput;

static int32_t regex_decode_scalar(RegexInput *in, int32_t *pos) {
  uint16_t c1 = in->units[*pos];
  if (c1 >= 0xD800 && c1 <= 0xDBFF && *pos + 1 < in->len) {
    uint16_t c2 = in->units[*pos + 1];
    if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
      *pos += 2;
      return (int32_t)((c1 - 0xD800) * 0x400 + (c2 - 0xDC00) + 0x10000);
    }
  }
  (*pos)++;
  return (int32_t)c1;
}

typedef struct {
  const uint16_t *pat;
  int32_t len;
  int32_t pos;
} RegexParser;

static int32_t regex_peek(RegexParser *p) {
  return p->pos < p->len ? (int32_t)p->pat[p->pos] : -1;
}

static int32_t regex_next(RegexParser *p) {
  return p->pos < p->len ? (int32_t)p->pat[p->pos++] : -1;
}

static int32_t regex_hex_value(int32_t c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

/* Decode one escape (the backslash was consumed). Returns the
 * scalar, or -1 when the escape is outside the supported subset
 * (the validator rejects those before the matcher runs). */
static int32_t regex_decode_escape(RegexParser *p) {
  int32_t c = regex_next(p);
  switch (c) {
    case '.': case '+': case '*': case '?': case '(': case ')':
    case '[': case ']': case '|': case '^': case '$': case '{':
    case '}': case '\\': case '/': case '"': return c;
    case 'n': return '\n';
    case 't': return '\t';
    case 'r': return '\r';
    case 'x': {
      int32_t value = 0;
      for (int i = 0; i < 2; i++) {
        int32_t d = regex_hex_value(regex_next(p));
        if (d < 0) return -1;
        value = value * 16 + d;
      }
      return value;
    }
    case 'u': {
      int32_t value = 0;
      if (regex_peek(p) == '{') {
        regex_next(p);
        int32_t digits = 0;
        while (regex_peek(p) >= 0 && regex_peek(p) != '}') {
          int32_t d = regex_hex_value(regex_next(p));
          if (d < 0) return -1;
          value = value * 16 + d;
          digits++;
          if (digits > 6) return -1;
        }
        if (regex_peek(p) != '}' || digits == 0) return -1;
        regex_next(p);
      } else {
        for (int i = 0; i < 4; i++) {
          int32_t d = regex_hex_value(regex_next(p));
          if (d < 0) return -1;
          value = value * 16 + d;
        }
      }
      return value;
    }
    default: return -1;
  }
}

typedef struct RegexNode RegexNode;
typedef struct {
  int32_t lo;
  int32_t hi;
} RegexRange;

struct RegexNode {
  int kind; /* 0 empty, 1 scalar, 2 any, 3 class, 4 group, 5 alt */
  int32_t scalar; /* kind 1 */
  int negated; /* kind 3, or quantifier code for kind 4 */
  int case_insensitive; /* from a `(?i:...)` group */
  RegexRange *ranges;
  int32_t range_count;
  RegexNode *child; /* kind 4 */
  RegexNode *left, *right; /* kind 5 */
};

static RegexNode *regex_new_node(int kind) {
  RegexNode *node = (RegexNode *)calloc(1, sizeof(RegexNode));
  node->kind = kind;
  return node;
}

static void regex_free_node(RegexNode *node) {
  if (!node) return;
  if (node->kind == 3) free(node->ranges);
  regex_free_node(node->child);
  regex_free_node(node->left);
  regex_free_node(node->right);
  free(node);
}

static RegexNode *regex_parse_alt(RegexParser *p);

typedef struct RegexFrame RegexFrame;
static int regex_scan_mode;
static int regex_match_node(RegexNode *node, RegexInput *in, int32_t pos, RegexFrame *rest);

/* Mark every scalar and class node in the subtree case-insensitive
 * (a `(?i:...)` group applies to its whole content). */
static void regex_mark_case_insensitive(RegexNode *node) {
  if (!node) return;
  if (node->kind == 1 || node->kind == 3) {
    node->case_insensitive = 1;
  }
  regex_mark_case_insensitive(node->child);
  regex_mark_case_insensitive(node->left);
  regex_mark_case_insensitive(node->right);
}

/* Parse one atom (literal, escape, `.`, class, or group). The
 * quantifier is applied by the caller. Returns NULL on an
 * unsupported construct. */
static RegexNode *regex_parse_atom(RegexParser *p) {
  int32_t c = regex_peek(p);
  if (c == '(') {
    regex_next(p);
    int case_insensitive = 0;
    if (regex_peek(p) == '?' && p->pos + 1 < p->len && p->pat[p->pos + 1] == ':') {
      p->pos += 2;
    } else if (regex_peek(p) == '?' && p->pos + 2 < p->len &&
               p->pat[p->pos + 1] == 'i' && p->pat[p->pos + 2] == ':') {
      p->pos += 3;
      case_insensitive = 1;
    } else if (regex_peek(p) == '?') {
      return NULL; /* capturing groups / lookaround */
    }
    RegexNode *inner = regex_parse_alt(p);
    if (!inner || regex_next(p) != ')') {
      regex_free_node(inner);
      return NULL;
    }
    if (case_insensitive) {
      regex_mark_case_insensitive(inner);
    }
    RegexNode *group = regex_new_node(4);
    group->child = inner;
    return group;
  }
  if (c == '[') {
    regex_next(p);
    RegexNode *node = regex_new_node(3);
    if (regex_peek(p) == '^') {
      node->negated = 1;
      regex_next(p);
    }
    int32_t capacity = 4;
    node->ranges = (RegexRange *)malloc(sizeof(RegexRange) * capacity);
    node->range_count = 0;
    int first = 1;
    while (regex_peek(p) >= 0 && (regex_peek(p) != ']' || first)) {
      first = 0;
      int32_t lo;
      if (regex_peek(p) == '\\') {
        regex_next(p);
        lo = regex_decode_escape(p);
      } else {
        lo = regex_next(p);
      }
      if (lo < 0) {
        regex_free_node(node);
        return NULL;
      }
      int32_t hi = lo;
      if (regex_peek(p) == '-' && p->pos + 1 < p->len && p->pat[p->pos + 1] != ']') {
        regex_next(p);
        if (regex_peek(p) == '\\') {
          regex_next(p);
          hi = regex_decode_escape(p);
        } else {
          hi = regex_next(p);
        }
        if (hi < 0 || hi < lo) {
          regex_free_node(node);
          return NULL;
        }
      }
      if (node->range_count == capacity) {
        capacity *= 2;
        node->ranges = (RegexRange *)realloc(node->ranges, sizeof(RegexRange) * capacity);
      }
      node->ranges[node->range_count].lo = lo;
      node->ranges[node->range_count].hi = hi;
      node->range_count++;
    }
    if (regex_next(p) != ']') {
      regex_free_node(node);
      return NULL;
    }
    return node;
  }
  if (c == '.') {
    regex_next(p);
    return regex_new_node(2);
  }
  if (c == '\\') {
    regex_next(p);
    int32_t scalar = regex_decode_escape(p);
    if (scalar < 0) return NULL;
    RegexNode *node = regex_new_node(1);
    node->scalar = scalar;
    return node;
  }
  if (c < 0 || c == '*' || c == '+' || c == '?' || c == '|' || c == ')') {
    return NULL;
  }
  regex_next(p);
  RegexNode *node = regex_new_node(1);
  node->scalar = c;
  return node;
}

typedef struct {
  RegexNode *node;
  int quantifier; /* 0 none, 1 *, 2 +, 3 ? */
} RegexTerm;

static RegexTerm *regex_parse_term(RegexParser *p) {
  RegexNode *node = regex_parse_atom(p);
  if (!node) return NULL;
  RegexTerm *term = (RegexTerm *)calloc(1, sizeof(RegexTerm));
  term->node = node;
  int32_t q = regex_peek(p);
  if (q == '*' || q == '+' || q == '?') {
    regex_next(p);
    term->quantifier = q == '*' ? 1 : q == '+' ? 2 : 3;
    if (regex_peek(p) == '?' || regex_peek(p) == '+') {
      regex_next(p); /* lazy/greedy marker: same match language */
    }
  }
  return term;
}

static RegexNode *regex_parse_alt(RegexParser *p);

static RegexNode *regex_parse_concat(RegexParser *p) {
  RegexNode *head = NULL;
  RegexNode *tail = NULL;
  while (regex_peek(p) >= 0 && regex_peek(p) != '|' && regex_peek(p) != ')') {
    int32_t c = regex_peek(p);
    if (c == '^') {
      regex_next(p); /* start anchor: redundant in an anchored/scan match */
      continue;
    }
    if (c == '$') {
      /* End-of-input assertion (kind 6): only matches at the end
       * of the input. Required for prefix scans, where a skipped
       * `$` would let the pattern match a non-final prefix. */
      regex_next(p);
      RegexNode *anchor = regex_new_node(6);
      if (!head) {
        head = tail = anchor;
      } else {
        RegexNode *seq = regex_new_node(5);
        seq->left = head;
        seq->right = anchor;
        seq->negated = 2;
        head = tail = seq;
      }
      continue;
    }
    if (c == '{') {
      return NULL; /* counted repetitions are not supported */
    }
    RegexTerm *term = regex_parse_term(p);
    if (!term) {
      regex_free_node(head);
      return NULL;
    }
    if (term->quantifier == 0) {
      if (!head) {
        head = tail = term->node;
      } else {
        /* Concatenation is encoded as a chain of groups: store
         * the next node in `child` of a synthetic group node.
         * Simpler: build a sequence via nested `left` chains. */
        RegexNode *seq = regex_new_node(5);
        seq->left = head;
        seq->right = term->node;
        /* Mark as sequence by using kind 5 with leftmost flag
         * encoded in `negated` (unused for alternation). */
        seq->negated = 2;
        head = tail = seq;
      }
    } else {
      /* Quantified atom: encode as a group with quantifier
       * stored in `negated` (1 = *, 2 = +, 3 = ?). */
      RegexNode *qnode = regex_new_node(4);
      qnode->child = term->node;
      qnode->negated = term->quantifier;
      if (!head) {
        head = tail = qnode;
      } else {
        RegexNode *seq = regex_new_node(5);
        seq->left = head;
        seq->right = qnode;
        seq->negated = 2;
        head = tail = seq;
      }
    }
    free(term);
  }
  return head ? head : regex_new_node(0);
}

static RegexNode *regex_parse_alt(RegexParser *p) {
  RegexNode *first = regex_parse_concat(p);
  if (!first) return NULL;
  while (regex_peek(p) == '|') {
    regex_next(p);
    RegexNode *rest = regex_parse_concat(p);
    if (!rest) {
      regex_free_node(first);
      return NULL;
    }
    RegexNode *alt = regex_new_node(5);
    alt->left = first;
    alt->right = rest;
    alt->negated = 0;
    first = alt;
  }
  return first;
}

/* ASCII case fold for `(?i:...)` groups: letters compare
 * case-insensitively, everything else exactly. */
static int32_t regex_fold(int32_t scalar) {
  if (scalar >= 'A' && scalar <= 'Z') return scalar + 32;
  return scalar;
}

static int regex_class_matches(RegexNode *node, int32_t scalar) {
  if (node->case_insensitive) {
    scalar = regex_fold(scalar);
  }
  int found = 0;
  for (int32_t i = 0; i < node->range_count; i++) {
    int32_t lo = node->case_insensitive ? regex_fold(node->ranges[i].lo)
                                        : node->ranges[i].lo;
    int32_t hi = node->case_insensitive ? regex_fold(node->ranges[i].hi)
                                        : node->ranges[i].hi;
    if (scalar >= lo && scalar <= hi) {
      found = 1;
      break;
    }
  }
  return node->negated ? !found : found;
}

/* Backtracking matcher in continuation-passing style over an
 * explicit frame chain. A frame is either a pattern node to
 * match next, or a repetition frame for a quantified child:
 *
 *   typedef struct RegexFrame {
 *     RegexNode *node;      // pattern node (node frame)
 *     RegexNode *child;     // quantified child (rep frame)
 *     int quantifier;       // 1 '*', 2 '+', 3 '?' (rep frame)
 *     int32_t count;        // repetitions so far (rep frame)
 *     int32_t last_pos;     // input position before the last
 *                           // repetition (-1 at loop entry)
 *     struct RegexFrame *next;
 *   } RegexFrame;
 *
 * `regex_match_node` matches `node` at `pos`, then runs the
 * continuation chain `rest`. A quantified group pushes a rep
 * frame; the rep frame greedily tries one more repetition by
 * matching the child followed by a fresh rep frame (count+1),
 * and falls back to the continuation when the minimum count is
 * satisfied. A repetition that does not advance the input stops
 * the loop, avoiding infinite recursion on empty-matching
 * children. All frames are heap-allocated and freed on return. */

typedef struct RegexFrame {
  RegexNode *node;
  RegexNode *child;
  int quantifier;
  int32_t count;
  int32_t last_pos;
  struct RegexFrame *next;
} RegexFrame;

static RegexFrame *regex_frame_node(RegexNode *node, RegexFrame *next) {
  RegexFrame *f = (RegexFrame *)calloc(1, sizeof(RegexFrame));
  f->node = node;
  f->next = next;
  return f;
}

static RegexFrame *regex_frame_rep(RegexNode *child, int quantifier,
                                   int32_t count, int32_t last_pos,
                                   RegexFrame *next) {
  RegexFrame *f = (RegexFrame *)calloc(1, sizeof(RegexFrame));
  f->child = child;
  f->quantifier = quantifier;
  f->count = count;
  f->last_pos = last_pos;
  f->next = next;
  return f;
}

static int regex_match_frames(RegexFrame *frames, RegexInput *in, int32_t pos);

static int regex_match_node(RegexNode *node, RegexInput *in, int32_t pos,
                            RegexFrame *rest) {
  switch (node->kind) {
    case 0: /* empty */
      return regex_match_frames(rest, in, pos);
    case 1: /* scalar */
      if (pos < in->len) {
        int32_t got = regex_decode_scalar(in, &pos);
        if (node->case_insensitive) {
          got = regex_fold(got);
        }
        if (got == (node->case_insensitive ? regex_fold(node->scalar)
                                           : node->scalar)) {
          return regex_match_frames(rest, in, pos);
        }
      }
      return 0;
    case 2: /* any except newline */
      if (pos < in->len) {
        int32_t scalar = regex_decode_scalar(in, &pos);
        if (scalar != '\n') return regex_match_frames(rest, in, pos);
      }
      return 0;
    case 3: /* class */
      if (pos < in->len) {
        int32_t scalar = regex_decode_scalar(in, &pos);
        if (regex_class_matches(node, scalar)) {
          return regex_match_frames(rest, in, pos);
        }
      }
      return 0;
    case 6: /* end-of-input assertion */
      if (pos == in->len) {
        return regex_match_frames(rest, in, pos);
      }
      return 0;
    case 4: /* group, optionally quantified */
      if (node->negated == 0) {
        return regex_match_node(node->child, in, pos, rest);
      }
      {
        RegexFrame *rep = regex_frame_rep(node->child, node->negated, 0, -1, rest);
        int ok = regex_match_frames(rep, in, pos);
        free(rep);
        return ok;
      }
    case 5: /* alternation (negated == 0) or sequence (negated == 2) */
      if (node->negated == 2) {
        RegexFrame *cont = regex_frame_node(node->right, rest);
        int ok = regex_match_node(node->left, in, pos, cont);
        free(cont);
        return ok;
      }
      if (regex_scan_mode) {
        /* A scan must explore every alternative: the first one
         * that succeeds may end earlier than another. */
        (void)regex_match_node(node->left, in, pos, rest);
        return regex_match_node(node->right, in, pos, rest);
      }
      return regex_match_node(node->left, in, pos, rest) ||
             regex_match_node(node->right, in, pos, rest);
  }
  return 0;
}

static int32_t regex_scan_best;

static int regex_match_frames(RegexFrame *frames, RegexInput *in, int32_t pos) {
  if (!frames) return pos == in->len;
  if (frames->count == -1) {
    /* Scan hook (see `mb_regex_scan`): record the longest
     * position reached and accept. */
    if (pos > regex_scan_best) regex_scan_best = pos;
    return 1;
  }
  if (frames->child) {
    /* Repetition frame. */
    int32_t min = frames->quantifier == 2 ? 1 : 0;
    int32_t max = frames->quantifier == 3 ? 1 : 1000000;
    /* Greedy: try one more repetition (when allowed and the
     * previous repetition advanced), then fall back. */
    if (frames->count < max && frames->last_pos != pos) {
      RegexFrame *rep = regex_frame_rep(frames->child, frames->quantifier,
                                        frames->count + 1, pos, frames->next);
      int ok = regex_match_node(frames->child, in, pos, rep);
      free(rep);
      if (!regex_scan_mode && ok) {
        return 1;
      }
      /* A scan explores the fallback too: stopping at the first
       * success may miss a longer match through a shorter child. */
    }
    if (frames->count >= min) {
      return regex_match_frames(frames->next, in, pos);
    }
    return 0;
  }
  return regex_match_node(frames->node, in, pos, frames->next);
}

int32_t mb_regex_match(const uint16_t *target, int32_t start, int32_t length,
                       const uint16_t *pattern, int32_t pattern_length) {
  RegexParser parser;
  parser.pat = pattern;
  parser.len = pattern_length;
  parser.pos = 0;
  RegexNode *root = regex_parse_alt(&parser);
  if (!root || parser.pos != pattern_length) {
    regex_free_node(root);
    return 0;
  }
  RegexInput in;
  in.units = target + start;
  in.len = length;
  regex_scan_mode = 0;
  int ok = regex_match_node(root, &in, 0, NULL);
  regex_free_node(root);
  return ok;
}

/* Scan matcher used by `lexscan` / `lexmatch`: like
 * `mb_regex_match` but a prefix match — the pattern need only
 * match a prefix of the input, and the result is the length in
 * UTF-16 code units of the longest prefix it matches (the
 * `with longest` rule), or -1 when it matches no prefix.
 * `^` anchors are honoured as start-of-input (the scan always
 * starts at `start`), and `$` matches only at the end of the
 * input. `mb_regex_match` is the anchored special case of this
 * with `end_of_input` required; here the continuation at the
 * root accepts any position and records the best one. */

int32_t mb_regex_scan(const uint16_t *target, int32_t start, int32_t length,
                      const uint16_t *pattern, int32_t pattern_length) {
  RegexParser parser;
  parser.pat = pattern;
  parser.len = pattern_length;
  parser.pos = 0;
  RegexNode *root = regex_parse_alt(&parser);
  if (!root || parser.pos != pattern_length) {
    regex_free_node(root);
    return -1;
  }
  RegexInput in;
  in.units = target + start;
  in.len = length;
  regex_scan_best = -1;
  regex_scan_mode = 1;
  /* The root call runs the pattern with a recording continuation
   * instead of the end-of-input test: `regex_match_node` with a
   * NULL `rest` would require `pos == in->len`, so the scan
   * instead walks the node with a frame whose continuation is
   * the recording hook. The hook is detected by `count == -1`
   * in `regex_match_frames` (parsed patterns never create such
   * a frame: repetition frames start at `count == 0`). */
  RegexFrame hook;
  hook.node = NULL;
  hook.child = NULL;
  hook.quantifier = 0;
  hook.count = -1;
  hook.last_pos = -1;
  hook.next = NULL;
  int ok = regex_match_node(root, &in, 0, &hook);
  (void)ok;
  regex_scan_mode = 0;
  int32_t best = regex_scan_best;
  regex_free_node(root);
  return best;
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

/* `int mb_string_has_suffix(...)` — 1 when the `len` code units of
 * `a` ending at `a_end` equal those of `b` ending at `b_end`.
 * Takes ownership of both owned references and decrefs them. A
 * suffix longer than `a` (or than `b`) is a plain `0` match,
 * mirroring core's `guard str_len <= self_len else { return
 * false }`; negative offsets/lengths still abort. */
int mb_string_has_suffix(const uint16_t *a, int32_t a_end,
                         const uint16_t *b, int32_t b_end, int32_t len) {
  int equal = 1;
  if (len < 0 || a_end < 0 || b_end < 0 ||
      a_end > mb_length(a) || b_end > mb_length(b)) {
    abort();
  }
  if (len > a_end || len > b_end) {
    moonbit_decref((void *)a);
    moonbit_decref((void *)b);
    return 0;
  }
  for (int32_t i = 0; i < len; i++) {
    if (a[a_end - len + i] != b[b_end - len + i]) {
      equal = 0;
      break;
    }
  }
  moonbit_decref((void *)a);
  moonbit_decref((void *)b);
  return equal;
}

/* `int mb_string_contains_code_unit(const uint16_t *s, int32_t start,
 *     int32_t end, int32_t code)` — 1 when the UTF-16 code unit
 * `code` occurs in `s[start, end)` (core
 * `StringView::contains_code_unit`, `builtin/string_methods.mbt`).
 * Takes ownership of `s`. */
int mb_string_contains_code_unit(const uint16_t *s, int32_t start,
                                 int32_t end, int32_t code) {
  if (start < 0 || end < start || end > mb_length(s)) {
    abort();
  }
  int found = 0;
  for (int32_t i = start; i < end; i++) {
    if (s[i] == (uint16_t)code) {
      found = 1;
      break;
    }
  }
  moonbit_decref((void *)s);
  return found;
}

/* `int mb_string_contains_any(const uint16_t *s, int32_t start,
 *     int32_t end, const uint16_t *chars, int32_t chars_start,
 *     int32_t chars_end)` — 1 when any code unit of `s[start, end)`
 * occurs in `chars[chars_start, chars_end)` (core
 * `String::contains_any` / `StringView::contains_any`,
 * `builtin/string_methods.mbt`). Takes ownership of both
 * backing Strings. */
int mb_string_contains_any(const uint16_t *s, int32_t start, int32_t end,
                           const uint16_t *chars, int32_t chars_start,
                           int32_t chars_end) {
  if (start < 0 || end < start || end > mb_length(s) ||
      chars_start < 0 || chars_end < chars_start ||
      chars_end > mb_length(chars)) {
    abort();
  }
  int found = 0;
  for (int32_t i = start; i < end && !found; i++) {
    for (int32_t j = chars_start; j < chars_end; j++) {
      if (s[i] == chars[j]) {
        found = 1;
        break;
      }
    }
  }
  moonbit_decref((void *)s);
  moonbit_decref((void *)chars);
  return found;
}

/* `uint16_t *mb_byte_to_hex(int32_t b)` — fresh owned String
 * holding the two lowercase hexadecimal digits of the byte `b`
 * (core `Byte::to_hex`, `builtin/show.mbt`). */
uint16_t *mb_byte_to_hex(int32_t b) {
  static const char digits[] = "0123456789abcdef";
  uint16_t *payload = moonbit_make_string_raw(2);
  payload[0] = (uint16_t)digits[(b >> 4) & 0xF];
  payload[1] = (uint16_t)digits[b & 0xF];
  return payload;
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

/* `uint16_t *mb_bytes_to_string(const uint8_t *b, int32_t offset,
 *     int32_t len)` — fresh owned String holding the `len` bytes of
 * `b` starting at `offset`, reinterpreted as UTF-16 code units
 * (core `Bytes::to_unchecked_string`). Takes ownership of `b`. */
uint16_t *mb_bytes_to_string(const uint8_t *b, int32_t offset,
                             int32_t len) {
  if (offset < 0 || len < 0 || offset + len > mb_length(b)) {
    abort();
  }
  uint16_t *payload = moonbit_make_string_raw(len);
  memcpy(payload, b + offset, (size_t)len * sizeof(uint16_t));
  moonbit_decref((void *)b);
  return payload;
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
 *     int32_t chars_len, int32_t mode)` — fresh owned String holding
 * `s` without the leading (`mode >= 1`) and/or trailing (`mode !=
 * 1`) code units that occur in `chars`: `mode` 0 trims both ends
 * (`trim`), 1 leading only (`trim_start`), 2 trailing only
 * (`trim_end`). Takes ownership of both references. */
uint16_t *mb_string_trim(const uint16_t *s, const uint16_t *chars,
                         int32_t chars_len, int32_t mode) {
  int32_t len = mb_length(s);
  int32_t start = 0;
  if (mode != 2) {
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
  }
  int32_t end = len;
  if (mode != 1) {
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
int32_t mb_regex_match_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e) __asm__("_" "mb_regex_match");
int32_t mb_regex_match_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e) { return mb_regex_match(a, b, c, d, e); }
int32_t mb_regex_scan_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e) __asm__("_" "mb_regex_scan");
int32_t mb_regex_scan_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e) { return mb_regex_scan(a, b, c, d, e); }
int32_t mb_string_unsafe_char_at_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_unsafe_char_at");
int32_t mb_string_unsafe_char_at_a64(const uint16_t *a, int32_t b) { return mb_string_unsafe_char_at(a, b); }
int mb_bytes_equal_a64(const uint8_t *a, const uint8_t *b) __asm__("_" "mb_bytes_equal");
int mb_bytes_equal_a64(const uint8_t *a, const uint8_t *b) { return mb_bytes_equal(a, b); }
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
uint16_t * mb_bytes_to_string_a64(const uint8_t *a, int32_t b, int32_t c) __asm__("_" "mb_bytes_to_string");
uint16_t * mb_bytes_to_string_a64(const uint8_t *a, int32_t b, int32_t c) { return mb_bytes_to_string(a, b, c); }
int mb_string_contains_any_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) __asm__("_" "mb_string_contains_any");
int mb_string_contains_any_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) { return mb_string_contains_any(a, b, c, d, e, f); }
int32_t mb_string_index_of_a64(const uint16_t *a, const uint16_t *b) __asm__("_" "mb_string_index_of");
int32_t mb_string_index_of_a64(const uint16_t *a, const uint16_t *b) { return mb_string_index_of(a, b); }
void ** mb_string_split_a64(const uint16_t *a, const uint16_t *b, int32_t *c) __asm__("_" "mb_string_split");
void ** mb_string_split_a64(const uint16_t *a, const uint16_t *b, int32_t *c) { return mb_string_split(a, b, c); }
uint16_t * mb_string_trim_a64(const uint16_t *a, const uint16_t *b, int32_t c, int32_t d) __asm__("_" "mb_string_trim");
uint16_t * mb_string_trim_a64(const uint16_t *a, const uint16_t *b, int32_t c, int32_t d) { return mb_string_trim(a, b, c, d); }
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
