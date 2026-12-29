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

/* --- `int32_t mb_regex_search(const uint16_t *s, int32_t start,
 *     int32_t len, const uint16_t *pat)` for `value =~ re"..."`:
 * a backtracking regex search over the `len` UTF-16 code units of
 * `s` starting at `start` (the receiver's window; `s` is the
 * underlying String payload). Returns 1 when the pattern matches
 * anywhere in the window (search semantics, as core
 * `Regex::execute`), 0 otherwise. Neither operand is decref'd.
 *
 * Supported syntax: literals, `.`, character classes
 * (`[abc]`, `[^abc]`, ranges, `\d \w \s \D \W \S` and escaped
 * members), groups `(...)` and `(?:...)`, alternation `|`,
 * anchors `^` / `$` (window start / window end), escapes
 * (`\n \r \t \f \v \0 \\ \. \* \+ \? \( \) \| \[ \] \{ \} \^ \$ \/
 * \- and `\xHH` / `\uHHHH`), and greedy/lazy quantifiers
 * `* + ? {n} {n,} {n,m}` with an optional `?` lazy marker.
 * Unsupported constructs (lookahead, backreferences, `\b`,
 * named groups, ...) abort, as does a malformed pattern. */

typedef struct {
  const uint16_t *s;      /* receiver payload */
  int32_t start;          /* window start */
  int32_t len;            /* window length in code units */
  const uint16_t *pat;    /* pattern payload */
  int32_t plen;           /* pattern length in code units */
  int32_t pi;             /* pattern cursor */
  int32_t last_end;       /* end position of the last matched branch */
  int32_t *caps;          /* capture slots, two per group (start,end),
                             absolute offsets into `s`; NULL when
                             captures are not recorded */
  int32_t cap_count;      /* number of capturing groups */
  int32_t group_pos[32];  /* pattern index of each group's `(` */
  int32_t group_count;    /* filled by re_scan_groups */
  int case_insensitive;   /* inside a `(?i:...)` group */
} ReMatch;

/* Save/restore the whole capture array around a speculative
 * attempt so a failed branch leaves no stale captures. */
static void re_save_caps(const ReMatch *m, int32_t *dst) {
  if (m->caps) {
    for (int32_t i = 0; i < 2 * m->cap_count; i++) dst[i] = m->caps[i];
  }
}
static void re_restore_caps(ReMatch *m, const int32_t *src) {
  if (m->caps) {
    for (int32_t i = 0; i < 2 * m->cap_count; i++) m->caps[i] = src[i];
  }
}
static void re_init_caps(ReMatch *m) {
  if (m->caps) {
    for (int32_t i = 0; i < 2 * m->cap_count; i++) m->caps[i] = -1;
  }
}

/* Pre-scan the pattern for capturing groups (skipping escapes
 * and character classes) and record each group's `(` index in
 * opening order. Non-capturing `(?:...)` groups are skipped. */
static void re_scan_groups(ReMatch *m) {
  m->group_count = 0;
  int32_t i = 0;
  while (i < m->plen) {
    uint16_t ch = m->pat[i];
    if (ch == '\\') { i += (i + 1 < m->plen) ? 2 : 1; continue; }
    if (ch == '[') {
      i++;
      if (i < m->plen && m->pat[i] == '^') i++;
      if (i < m->plen && m->pat[i] == ']') i++;
      while (i < m->plen && m->pat[i] != ']') {
        if (m->pat[i] == '\\' && i + 1 < m->plen) i++;
        i++;
      }
      /* An unterminated class is malformed; the matcher itself
       * aborts on it. Stop the scan here so the pre-scan never
       * reads past the pattern. */
      if (i < m->plen) i++; /* ']' */
      else break;
      continue;
    }
    if (ch == '(') {
      int capturing = !(i + 2 < m->plen && m->pat[i + 1] == '?' &&
                        m->pat[i + 2] == ':') &&
                      !(i + 3 < m->plen && m->pat[i + 1] == '?' &&
                        m->pat[i + 2] == 'i' && m->pat[i + 3] == ':');
      if (capturing) {
        if (m->group_count >= 32) abort();
        m->group_pos[m->group_count++] = i;
      }
    }
    i++;
  }
  m->cap_count = m->group_count;
}

static int32_t re_group_index(const ReMatch *m, int32_t open_pi) {
  for (int32_t i = 0; i < m->group_count; i++) {
    if (m->group_pos[i] == open_pi) return i;
  }
  return -1;
}

static int re_eof(ReMatch *m) { return m->pi >= m->plen; }
static uint16_t re_peek(ReMatch *m) { return m->pi < m->plen ? m->pat[m->pi] : 0; }
static uint16_t re_next(ReMatch *m) { return m->pi < m->plen ? m->pat[m->pi++] : 0; }

/* Code unit at absolute window offset `i` (relative to start),
 * or -1 when outside the window. */
static int32_t re_unit(ReMatch *m, int32_t i) {
  if (i < 0 || i >= m->len) return -1;
  return (int32_t)m->s[m->start + i];
}

static int re_is_digit(uint16_t c) { return c >= '0' && c <= '9'; }
static int re_is_word(uint16_t c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
         (c >= '0' && c <= '9') || c == '_';
}
static int re_is_space(uint16_t c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v';
}
static int re_is_hex(uint16_t c, int32_t *v) {
  if (c >= '0' && c <= '9') { if (v) *v = c - '0'; return 1; }
  if (c >= 'a' && c <= 'f') { if (v) *v = c - 'a' + 10; return 1; }
  if (c >= 'A' && c <= 'F') { if (v) *v = c - 'A' + 10; return 1; }
  return 0;
}
static int re_is_print(uint16_t c) { return c >= 0x20 && c <= 0x7E; }
static int re_is_alnum(uint16_t c) {
  return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') ||
         (c >= 'A' && c <= 'Z');
}

/* Parse one escape after a consumed `\`; returns the unit it
 * denotes, or -1 when it denotes a character class (`\d` etc.). */
static int re_parse_escape(ReMatch *m) {
  uint16_t c = re_next(m);
  switch (c) {
    case 'n': return '\n';
    case 'r': return '\r';
    case 't': return '\t';
    case 'f': return '\f';
    case 'v': return '\v';
    case '0': return 0;
    case '\\': case '.': case '*': case '+': case '?':
    case '(': case ')': case '|': case '[': case ']':
    case '{': case '}': case '^': case '$': case '/':
    case '-': case '"': case '\'': return (int32_t)c;
    case 'x': {
      int32_t v = 0, d;
      if (!re_is_hex(re_next(m), &d)) abort();
      v = d * 16;
      if (!re_is_hex(re_next(m), &d)) abort();
      return v + d;
    }
    case 'u': {
      int32_t v = 0, d, i;
      for (i = 0; i < 4; i++) {
        if (!re_is_hex(re_next(m), &d)) abort();
        v = v * 16 + d;
      }
      return v;
    }
    case 'd': case 'D': case 'w': case 'W': case 's': case 'S':
      return -1;
    default:
      /* Unknown escape: treat as the literal character. */
      return (int32_t)c;
  }
}

typedef struct {
  int32_t lo, hi;         /* inclusive range; lo < 0 marks a class */
  int cls;                /* 'd','D','w','W','s','S' when lo < 0 */
} ReRange;

static int re_range_matches(const ReRange *r, uint16_t c) {
  if (r->lo >= 0) return (int32_t)c >= r->lo && (int32_t)c <= r->hi;
  int base;
  switch (r->cls) {
    case 'd': base = re_is_digit(c); break;
    case 'w': base = re_is_word(c); break;
    case 's': base = re_is_space(c); break;
    case 'a': base = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); break;
    case 'l': base = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'); break;
    case 'x': base = re_is_hex(c, NULL) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F'); break;
    case 'u': base = c >= 0x21 && c <= 0x7E; break;
    case 'p': base = re_is_print(c) && !re_is_alnum(c); break;
    case 'b': base = c == ' ' || c == '\t'; break;
    case 'c': base = c < 0x20 || (c >= 0x7F && c < 0xA0); break;
    case 'g': base = re_is_print(c) && c != ' '; break;
    case 'L': base = c >= 'a' && c <= 'z'; break;
    case 'U': base = c >= 'A' && c <= 'Z'; break;
    default: base = 0; break;
  }
  return r->cls >= 'A' && r->cls <= 'Z' ? !base : base;
}

/* POSIX character-class names (`[[:digit:]]` inside a class):
 * returns 1 and fills `*r` with the class predicate, 0 when the
 * next text is not a known POSIX name. */
static int re_parse_posix_class(ReMatch *m, ReRange *r) {
  static const struct { const char *name; int32_t lo; int32_t hi; int32_t cls; } tab[] = {
    { "digit", 0, 0, 'd' }, { "alpha", 0, 0, 0 }, { "alnum", 0, 0, 0 },
    { "space", 0, 0, 's' }, { "xdigit", 0, 0, 0 }, { "punct", 0, 0, 0 },
    { "blank", 0, 0, 0 }, { "cntrl", 0, 0, 0 }, { "graph", 0, 0, 0 },
    { "print", 0, 0, 0 }, { "lower", 0, 0, 0 }, { "upper", 0, 0, 0 },
    { NULL, 0, 0, 0 },
  };
  int i;
  for (i = 0; tab[i].name; i++) {
    int32_t n = (int32_t)strlen(tab[i].name);
    int32_t k;
    if (m->pi + n + 2 > m->plen) continue;
    for (k = 0; k < n; k++) {
      if (m->pat[m->pi + k] != (uint16_t)tab[i].name[k]) break;
    }
    if (k == n &&
        m->pat[m->pi + n] == ':' && m->pat[m->pi + n + 1] == ']') {
      m->pi += n + 2;
      r->lo = -1; r->hi = -1;
      switch (tab[i].name[0]) {
        case 'd': r->cls = 'd'; break;
        case 's': r->cls = 's'; break;
        case 'a': /* alpha (letters) | alnum (letters+digits) */
          r->cls = tab[i].name[1] == 'l' && tab[i].name[2] == 'n' ? 'l' : 'a';
          break;
        case 'x': r->cls = 'x'; break;
        case 'p': r->cls = tab[i].name[1] == 'u' ? 'u' : 'p'; break;
        case 'b': r->cls = 'b'; break;
        case 'c': r->cls = 'c'; break;
        case 'g': r->cls = 'g'; break;
        case 'l': r->cls = 'L'; break;
        case 'u': r->cls = 'U'; break;
        default: r->cls = 0; break;
      }
      return 1;
    }
  }
  return 0;
}

/* Parse one class member (literal, escape, or class escape);
 * on return `*is_class` is 1 and `*out` is a class when the
 * member was `\d` etc., otherwise `*out` is a plain range. */
static ReRange re_parse_class_member(ReMatch *m, int *is_class) {
  ReRange r;
  *is_class = 0;
  if (re_peek(m) == '\\') {
    re_next(m);
    int v = re_parse_escape(m);
    if (v < 0) {
      r.lo = -1; r.hi = -1; r.cls = (int)m->pat[m->pi - 1];
      *is_class = 1;
    } else {
      r.lo = v; r.hi = v; r.cls = 0;
    }
  } else {
    r.lo = (int32_t)re_next(m); r.hi = r.lo; r.cls = 0;
  }
  return r;
}

/* Parse a character class after `[`; `negated` when `^` followed. */
static int re_parse_class(ReMatch *m, ReRange *ranges, int *n_out, int *neg_out) {
  int neg = 0;
  if (re_peek(m) == '^') { neg = 1; re_next(m); }
  int n = 0;
  if (re_peek(m) == ']') { /* literal ']' as first member */
    ranges[n].lo = ']'; ranges[n].hi = ']'; ranges[n].cls = 0; n++;
    re_next(m);
  }
  while (!re_eof(m) && re_peek(m) != ']') {
    int is_class;
    ReRange r;
    if (re_peek(m) == '[' && m->pi + 1 < m->plen && m->pat[m->pi + 1] == ':') {
      re_next(m); /* consume '[' */
      re_next(m); /* consume ':' */
      if (re_parse_posix_class(m, &r)) {
        if (n < 64) ranges[n++] = r;
        continue;
      }
      /* Not a POSIX name: fall through and treat `[` literally. */
    }
    r = re_parse_class_member(m, &is_class);
    if (!is_class && re_peek(m) == '-' && m->pi + 1 < m->plen &&
        m->pat[m->pi + 1] != ']') {
      re_next(m); /* '-' */
      int is_class2;
      ReRange r2 = re_parse_class_member(m, &is_class2);
      if (is_class2) abort();
      r.hi = r2.lo;
      if (m->case_insensitive && r.lo >= 0 && r.hi >= 0 &&
          ((r.lo >= 'a' && r.lo <= 'z' && r.hi >= 'a' && r.hi <= 'z') ||
           (r.lo >= 'A' && r.lo <= 'Z' && r.hi >= 'A' && r.hi <= 'Z'))) {
        /* Expand an ASCII letter range into both cases. */
        if (n < 63) {
          ranges[n] = r;
          n++;
          ranges[n].lo = r.lo + (r.lo >= 'a' ? -32 : 32);
          ranges[n].hi = r.hi + (r.lo >= 'a' ? -32 : 32);
          ranges[n].cls = 0;
          n++;
          continue;
        }
      }
    }
    if (n < 64) ranges[n++] = r;
  }
  if (m->case_insensitive) {
    /* Fold ASCII case in the class: expand each ASCII letter
     * range into both cases, so matching needs no flag. Class
     * members (cls < 0) are already case-agnostic. */
    int i = 0;
    while (i < n) {
      int32_t lo = ranges[i].lo, hi = ranges[i].hi;
      if (lo >= 0 && hi == lo &&
          ((lo >= 'a' && lo <= 'z') || (lo >= 'A' && lo <= 'Z')) &&
          n < 64) {
        ranges[n].lo = lo + (lo >= 'a' ? -32 : 32);
        ranges[n].hi = ranges[n].lo;
        ranges[n].cls = 0;
        n++;
      }
      i++;
    }
  }
  if (re_eof(m) || re_next(m) != ']') abort();
  *n_out = n;
  *neg_out = neg;
  return 1;
}

static int re_class_hit(const ReRange *ranges, int n, int neg, uint16_t c) {
  int hit = 0;
  for (int i = 0; i < n; i++) {
    if (re_range_matches(&ranges[i], c)) { hit = 1; break; }
  }
  return neg ? !hit : hit;
}

static int re_match_alt(ReMatch *m, int32_t pos, int depth);

/* ASCII case-insensitive unit comparison when inside a `(?i:...)`
 * group; exact otherwise. */
static int re_unit_eq(ReMatch *m, uint16_t got, int32_t want) {
  if (!m->case_insensitive) return (int32_t)got == want;
  if (got >= 'a' && got <= 'z') got = (uint16_t)(got - 32);
  if (want >= 'a' && want <= 'z') want -= 32;
  return (int32_t)got == want;
}

/* Match one atom at `pos`; on success set `*end` past the atom
 * and return 1. Anchors consume nothing and never advance `pos`.
 * Returns 0 when the atom does not match (or is an anchor that
 * fails). */
static int re_match_atom(ReMatch *m, int32_t pos, int32_t *end, int depth) {
  uint16_t c = re_peek(m);
  if (c == '(') {
    int32_t open_pi = m->pi;
    int32_t cap_idx = -1;
    int32_t saved_caps[64];
    re_next(m);
    int saved_ci = m->case_insensitive;
    if (re_peek(m) == '?' && m->pi + 1 < m->plen && m->pat[m->pi + 1] == ':') {
      m->pi += 2; /* non-capturing group */
    } else if (re_peek(m) == '?' && m->pi + 1 < m->plen &&
               m->pat[m->pi + 1] == 'i' && m->pi + 2 < m->plen &&
               m->pat[m->pi + 2] == ':') {
      m->pi += 3; /* case-insensitive group */
      m->case_insensitive = 1;
    } else if (re_peek(m) == '?' && m->pi + 1 < m->plen &&
               m->pat[m->pi + 1] == '<') {
      /* Named capture `(?<name>...)`: consume the name; the group
       * is still a capturing group in opening order. */
      m->pi += 2;
      while (m->pi < m->plen && m->pat[m->pi] != '>') m->pi++;
      if (m->pi >= m->plen) abort();
      m->pi++; /* '>' */
    } else if (re_peek(m) == '?') {
      abort(); /* lookahead / backreferences unsupported */
    }
    if (m->caps) {
      cap_idx = re_group_index(m, open_pi);
      re_save_caps(m, saved_caps);
    }
    if (re_match_alt(m, pos, depth + 1)) {
      if (re_eof(m) || re_next(m) != ')') abort();
      *end = m->last_end; /* the position the inner match ended at */
      m->case_insensitive = saved_ci;
      if (m->caps && cap_idx >= 0) {
        m->caps[2 * cap_idx] = m->start + pos;
        m->caps[2 * cap_idx + 1] = m->start + *end;
      }
      return 1;
    }
    m->case_insensitive = saved_ci;
    if (m->caps) re_restore_caps(m, saved_caps);
    return 0;
  }
  if (c == '^') {
    re_next(m);
    *end = pos;
    m->last_end = pos;
    return pos == 0 ? 1 : 0;
  }
  if (c == '$') {
    re_next(m);
    *end = pos;
    m->last_end = pos;
    return pos == m->len ? 1 : 0;
  }
  if (c == '.') {
    re_next(m);
    if (pos >= m->len) return 0;
    *end = pos + 1;
    return 1;
  }
  if (c == '[') {
    re_next(m);
    ReRange ranges[64];
    int n = 0, neg = 0;
    re_parse_class(m, ranges, &n, &neg);
    if (pos >= m->len) return 0;
    if (!re_class_hit(ranges, n, neg, m->s[m->start + pos])) return 0;
    *end = pos + 1;
    return 1;
  }
  if (c == '\\') {
    re_next(m);
    int v = re_parse_escape(m);
    if (v < 0) {
      if (pos >= m->len) return 0;
      ReRange r;
      r.lo = -1; r.hi = -1; r.cls = (int)m->pat[m->pi - 1];
      if (!re_range_matches(&r, m->s[m->start + pos])) return 0;
      *end = pos + 1;
      return 1;
    }
    if (pos >= m->len || !re_unit_eq(m, m->s[m->start + pos], v)) return 0;
    *end = pos + 1;
    return 1;
  }
  if (c == '*' || c == '+' || c == '?' || c == '{' || c == '|' || c == ')') {
    abort();
  }
  re_next(m);
  if (pos >= m->len || !re_unit_eq(m, m->s[m->start + pos], (int32_t)c)) return 0;
  *end = pos + 1;
  return 1;
}

/* Match one alternation branch (a sequence of quantified atoms)
 * against `pos`, recording the end position of the last consumed
 * atom in `m->last_end` so group atoms can report it. Returns 1
 * on success. `depth` is the group nesting: at depth 0 a `)`
 * aborts (unbalanced), inside a group it ends the branch. */
static int re_match_seq(ReMatch *m, int32_t pos, int depth) {
  if (re_eof(m)) {
    m->last_end = pos;
    return 1;
  }
  uint16_t c = re_peek(m);
  if (c == '|' || (c == ')' && depth > 0)) {
    m->last_end = pos;
    return 1;
  }
  if (c == ')') abort(); /* unbalanced */
  /* Parse the atom once (cursor advances), then apply a
   * quantifier if one follows. */
  int32_t save_pi = m->pi;
  int32_t first_end = 0;
  int atom_rc = re_match_atom(m, pos, &first_end, depth);
  if (atom_rc == 0) {
    /* A failed atom may still carry a `?` (or `*`) quantifier:
     * scan forward from the atom start to the end of its text
     * (matching parens for groups, skipping escapes and classes)
     * so the quantifier parse below sees it. */
    int32_t scan = save_pi;
    if (m->pat[scan] == '(') {
      int d = 0;
      while (scan < m->plen) {
        uint16_t ch = m->pat[scan];
        if (ch == '\\') { scan += 2; continue; }
        if (ch == '(') d++;
        else if (ch == ')') { d--; scan++; if (d == 0) break; continue; }
        scan++;
      }
      m->pi = scan;
    }
  }
  /* The atom consumed the pattern text; parse its quantifier. */
  int min = 1, max = 1;
  uint16_t q = re_peek(m);
  if (q == '*') { re_next(m); min = 0; max = 1000000; }
  else if (q == '+') { re_next(m); min = 1; max = 1000000; }
  else if (q == '?') { re_next(m); min = 0; max = 1; }
  else if (q == '{') {
    re_next(m);
    int32_t lo = 0, hi = 1000000;
    if (!re_is_digit(re_peek(m))) abort();
    while (re_is_digit(re_peek(m))) lo = lo * 10 + (re_next(m) - '0');
    if (re_peek(m) == ',') {
      re_next(m);
      if (re_is_digit(re_peek(m))) {
        hi = 0;
        while (re_is_digit(re_peek(m))) hi = hi * 10 + (re_next(m) - '0');
      }
    } else {
      hi = lo;
    }
    if (re_eof(m) || re_next(m) != '}') abort();
    min = (int)lo; max = (int)hi;
  }
  int lazy = 0;
  if (re_peek(m) == '?') { lazy = 1; re_next(m); }
  /* The pattern cursor now sits just past the atom+quantifier
   * text; record it so each continuation attempt starts there. */
  int32_t after_atom_pi = m->pi;
  /* Backtrack over repetitions: collect the end positions of
   * consecutive atom matches (re-matching the atom from
   * `save_pi` each time), then try repetition counts from `max`
   * down to `min` (greedy) or up (lazy), continuing the pattern
   * after the atom+quantifier text at each end position. */
  int32_t ends[1024];
  int32_t ends_caps[1024][64];
  int32_t zero_caps[64];
  if (m->caps) re_save_caps(m, zero_caps);
  int n_ends = 0;
  int32_t cur = pos;
  int rc = atom_rc;
  while (n_ends < 1024 && rc == 1 && n_ends < max) {
    ends[n_ends] = first_end;
    if (m->caps) re_save_caps(m, ends_caps[n_ends]);
    n_ends++;
    if (first_end == cur) break; /* empty match: stop looping */
    cur = first_end;
    m->pi = save_pi;
    first_end = 0;
    rc = re_match_atom(m, cur, &first_end, depth);
  }
  /* When the first atom attempt itself failed (atom_rc == 0),
   * n_ends stays 0 and only the k == 0 continuation is tried. */
  /* A repetition count k leaves the captures of the k-th
   * repetition in place; restore the snapshot taken after that
   * repetition before continuing, so a failed continuation does
   * not leak captures from a longer repetition. */
  for (int k = lazy ? min : n_ends; k >= min && k <= n_ends;
       k += lazy ? 1 : -1) {
    int32_t after = (k == 0) ? pos : ends[k - 1];
    if (m->caps && k > 0) re_restore_caps(m, ends_caps[k - 1]);
    else if (m->caps && k == 0) re_restore_caps(m, zero_caps);
    m->pi = after_atom_pi;
    if (re_match_seq(m, after, depth)) {
      return 1;
    }
  }
  return 0;
}

/* Scan from `from` for the next `|` or `)` at nesting depth 0
 * (relative to `from`), skipping escapes. Returns the index of
 * that delimiter, or `m->plen` when none remains. */
static int32_t re_next_delim(ReMatch *m, int32_t from) {
  int d = 0;
  int32_t p = from;
  while (p < m->plen) {
    uint16_t ch = m->pat[p];
    if (ch == '\\') { p += 2; continue; }
    if (ch == '(') d++;
    else if (ch == ')') {
      if (d == 0) return p;
      d--;
    } else if (ch == '|' && d == 0) {
      return p;
    }
    p++;
  }
  return m->plen;
}

/* Match an alternation: try each `|`-separated branch in order
 * from `pos`. The first branch that matches wins (no
 * cross-branch backtracking: the remaining alternatives are
 * skipped so a group atom can consume its closing `)`); a
 * failed branch advances to the next `|`. */
static int re_match_alt(ReMatch *m, int32_t pos, int depth) {
  for (;;) {
    int32_t save_pi = m->pi;
    int32_t saved_caps[64];
    if (m->caps) re_save_caps(m, saved_caps);
    if (re_match_seq(m, pos, depth)) {
      /* Skip the remaining alternatives of this alternation: the
       * cursor stops at the closing `)` (or end of pattern) so a
       * group atom can consume it. */
      if (depth > 0) {
        int d = 0;
        while (m->pi < m->plen) {
          uint16_t ch = m->pat[m->pi];
          if (ch == '\\') { m->pi += 2; continue; }
          if (ch == '(') d++;
          else if (ch == ')') {
            if (d == 0) break;
            d--;
          }
          m->pi++;
        }
      }
      return 1;
    }
    if (m->caps) re_restore_caps(m, saved_caps);
    int32_t d = re_next_delim(m, save_pi);
    if (d >= m->plen || m->pat[d] != '|') return 0;
    m->pi = d + 1;
  }
}

int32_t mb_regex_search(const uint16_t *s, int32_t start, int32_t len,
                        const uint16_t *pat) {
  ReMatch m;
  m.s = s; m.start = start; m.len = len;
  m.pat = pat; m.plen = mb_length(pat);
  m.pi = 0; m.last_end = 0; m.caps = NULL; m.cap_count = 0;
  m.group_count = 0; m.case_insensitive = 0;
  for (int32_t anchor = 0; anchor <= len; anchor++) {
    m.pi = 0;
    m.last_end = anchor;
    /* Only try an unanchored start when the pattern does not
     * begin with `^`; a leading `^` is enforced by the atom. */
    if (re_match_alt(&m, anchor, 0)) return 1;
    if (m.pi == 0 && re_peek(&m) == '^') break;
  }
  return 0;
}

/* `int32_t mb_regex_match_at(const uint16_t *s, int32_t cursor,
 *     int32_t end, const uint16_t *pat, int32_t *caps,
 *     int32_t cap_count)` for `lexscan`: an anchored match of `pat`
 * against `s[cursor..end)` (all offsets absolute into `s`). `^`
 * anchors at `cursor`, not at the window start, by matching at
 * relative position 0 of the `cursor..end` window. On success
 * returns the match end (absolute) and fills `caps` (two slots per
 * capturing group, in opening order; -1 for groups that did not
 * participate); on failure returns -1. `caps` may be NULL when
 * `cap_count` is 0. */
int32_t mb_regex_match_at(const uint16_t *s, int32_t cursor, int32_t end,
                          const uint16_t *pat, int32_t *caps,
                          int32_t cap_count) {
  ReMatch m;
  m.s = s; m.start = cursor; m.len = end - cursor;
  m.pat = pat; m.plen = mb_length(pat);
  m.pi = 0; m.last_end = 0;
  m.group_count = 0; m.case_insensitive = 0;
  re_scan_groups(&m);
  /* Always track captures internally in a scratch buffer sized for
   * every group in the pattern: backtracking snapshots depend on
   * them, and the caller may only ask for the first `cap_count`
   * groups (a `lexscan` case without `as` bindings asks for 0). */
  static int32_t scratch[64];
  m.caps = scratch; m.cap_count = m.group_count;
  re_init_caps(&m);
  if (re_match_alt(&m, 0, 0)) {
    if (caps) {
      int32_t n = cap_count < m.group_count ? cap_count : m.group_count;
      for (int32_t i = 0; i < 2 * n; i++) caps[i] = scratch[i];
    }
    return m.start + m.last_end;
  }
  return -1;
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

/* `int mb_bytes_range_equal_borrowed(...)` — 1 when the `len`
 * bytes of `a` starting at `a_start` equal those of `b` starting
 * at `b_start`. Borrows both buffers: no reference is taken or
 * released, and out-of-range inputs simply report 0 (callers
 * guard the bounds first). */
int mb_bytes_range_equal_borrowed(const uint8_t *a, int32_t a_start,
                                  const uint8_t *b, int32_t b_start,
                                  int32_t len) {
  if (len < 0 || a_start < 0 || b_start < 0 ||
      a_start + len > mb_length(a) || b_start + len > mb_length(b)) {
    return 0;
  }
  for (int32_t i = 0; i < len; i++) {
    if (a[a_start + i] != b[b_start + i]) {
      return 0;
    }
  }
  return 1;
}

/* `int mb_string_view_range_equal(...)` — 1 when the `len` code
 * units of `a` starting at `a_start` equal those of `b` starting
 * at `b_start`. Borrows both strings: no reference is taken or
 * released, and out-of-range inputs simply report 0 (callers
 * guard the bounds first). */
int mb_string_view_range_equal(const uint16_t *a, int32_t a_start,
                               const uint16_t *b, int32_t b_start,
                               int32_t len) {
  if (len < 0 || a_start < 0 || b_start < 0 ||
      a_start + len > mb_length(a) || b_start + len > mb_length(b)) {
    return 0;
  }
  for (int32_t i = 0; i < len; i++) {
    if (a[a_start + i] != b[b_start + i]) {
      return 0;
    }
  }
  return 1;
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

/* `int32_t mb_string_view_index_of(const uint16_t *str,
 *     int32_t haystack_start, int32_t haystack_end,
 *     const uint16_t *sep, int32_t sep_start, int32_t sep_end)` —
 * UTF-16 code-unit offset (absolute, into `str`) of the first
 * occurrence of the separator window `sep[sep_start:sep_end]`
 * within the haystack window `str[haystack_start:haystack_end]`,
 * or -1 when absent. Borrows both strings: no reference is
 * taken or released. Used by the lazy `StringView::split`
 * iterator cursor. */
int32_t mb_string_view_index_of(const uint16_t *str,
                                int32_t haystack_start,
                                int32_t haystack_end,
                                const uint16_t *sep,
                                int32_t sep_start,
                                int32_t sep_end) {
  int32_t sep_len = sep_end - sep_start;
  if (sep_len <= 0) {
    return -1;
  }
  if (sep_len > haystack_end - haystack_start) {
    return -1;
  }
  for (int32_t i = haystack_start; i + sep_len <= haystack_end; i++) {
    int32_t j = 0;
    while (j < sep_len && str[i + j] == sep[sep_start + j]) {
      j++;
    }
    if (j == sep_len) {
      return i;
    }
  }
  return -1;
}

/* `int32_t mb_string_view_rev_index_of(const uint16_t *str,
 *     int32_t haystack_start, int32_t haystack_end,
 *     const uint16_t *sep, int32_t sep_start, int32_t sep_end)` —
 * UTF-16 code-unit offset (absolute, into `str`) of the LAST
 * occurrence of the separator window `sep[sep_start:sep_end]`
 * within the haystack window `str[haystack_start:haystack_end]`,
 * or -1 when absent. An empty separator matches at
 * `haystack_end` (core `StringView::rev_find` semantics).
 * Borrows both strings: no reference is taken or released. */
int32_t mb_string_view_rev_index_of(const uint16_t *str,
                                    int32_t haystack_start,
                                    int32_t haystack_end,
                                    const uint16_t *sep,
                                    int32_t sep_start,
                                    int32_t sep_end) {
  int32_t sep_len = sep_end - sep_start;
  if (sep_len <= 0) {
    return haystack_end;
  }
  if (sep_len > haystack_end - haystack_start) {
    return -1;
  }
  for (int32_t i = haystack_end - sep_len; i >= haystack_start; i--) {
    int32_t j = 0;
    while (j < sep_len && str[i + j] == sep[sep_start + j]) {
      j++;
    }
    if (j == sep_len) {
      return i;
    }
  }
  return -1;
}

/* `int32_t mb_string_view_trim(const uint16_t *str,
 *     int32_t start, int32_t end,
 *     const uint16_t *chars, int32_t chars_start, int32_t chars_end,
 *     int32_t trim_end)` — the bound after trimming the view
 * `str[start:end]` against the char set `chars[chars_start:chars_end]`.
 * With `trim_end == 1` the result is the first index in `[start, end]`
 * whose code unit is not in the set, scanning from `end` down (the
 * new end bound); with `trim_end == 0` it is the first index from
 * `start` up whose code unit is not in the set (the new start
 * bound). Borrows both strings: no reference is taken or released. */
int32_t mb_string_view_trim(const uint16_t *str,
                            int32_t start, int32_t end,
                            const uint16_t *chars,
                            int32_t chars_start, int32_t chars_end,
                            int32_t trim_end) {
  int32_t i;
  if (trim_end) {
    i = end;
    while (i > start) {
      int32_t j = chars_start;
      while (j < chars_end && chars[j] != str[i - 1]) {
        j++;
      }
      if (j == chars_end) {
        break;
      }
      i--;
    }
    return i;
  }
  i = start;
  while (i < end) {
    int32_t j = chars_start;
    while (j < chars_end && chars[j] != str[i]) {
      j++;
    }
    if (j == chars_end) {
      break;
    }
    i++;
  }
  return i;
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

/* `int mb_char_is_printable(int32_t code)` — core `Char::is_printable`
 * (builtin/char.mbt): control characters (Cc), private use (Co),
 * format characters (Cf), surrogates (Cs), line/paragraph
 * separators (Zl, Zp) and noncharacters are not printable. The
 * range table mirrors the core definition exactly. */
static int mb_in_range(int32_t code, int32_t lo, int32_t hi) {
  return code >= lo && code <= hi;
}

int mb_char_is_printable(int32_t code) {
  if (code <= 0x1F || mb_in_range(code, 0x7F, 0x9F)) {
    return 0;
  }
  if (mb_in_range(code, 0xE000, 0xF8FF) ||
      mb_in_range(code, 0xF0000, 0xFFFFD) ||
      mb_in_range(code, 0x100000, 0x10FFFD)) {
    return 0;
  }
  if (code == 0x00AD || mb_in_range(code, 0x0600, 0x0605) ||
      code == 0x061C || code == 0x06DD || code == 0x070F ||
      mb_in_range(code, 0x0890, 0x0891) || code == 0x08E2 ||
      code == 0x180E || mb_in_range(code, 0x200B, 0x200F) ||
      mb_in_range(code, 0x202A, 0x202E) ||
      mb_in_range(code, 0x2060, 0x2064) ||
      mb_in_range(code, 0x2066, 0x206F) || code == 0xFEFF ||
      mb_in_range(code, 0xFFF9, 0xFFFB) || code == 0x110BD ||
      code == 0x110CD || mb_in_range(code, 0x13430, 0x1343F) ||
      mb_in_range(code, 0x1BCA0, 0x1BCA3) ||
      mb_in_range(code, 0x1D173, 0x1D17A) || code == 0xE0001 ||
      mb_in_range(code, 0xE0020, 0xE007F)) {
    return 0;
  }
  if (mb_in_range(code, 0xD800, 0xDFFF)) {
    return 0;
  }
  if (code == 0x2028 || code == 0x2029) {
    return 0;
  }
  if (mb_in_range(code, 0xFDD0, 0xFDEF) || mb_in_range(code, 0xFFFE, 0xFFFF) ||
      mb_in_range(code, 0x1FFFE, 0x1FFFF) ||
      mb_in_range(code, 0x2FFFE, 0x2FFFF) ||
      mb_in_range(code, 0x3FFFE, 0x3FFFF) ||
      mb_in_range(code, 0x4FFFE, 0x4FFFF) ||
      mb_in_range(code, 0x5FFFE, 0x5FFFF) ||
      mb_in_range(code, 0x6FFFE, 0x6FFFF) ||
      mb_in_range(code, 0x7FFFE, 0x7FFFF) ||
      mb_in_range(code, 0x8FFFE, 0x8FFFF) ||
      mb_in_range(code, 0x9FFFE, 0x9FFFF) ||
      mb_in_range(code, 0xAFFFE, 0xAFFFF) ||
      mb_in_range(code, 0xBFFFE, 0xBFFFF) ||
      mb_in_range(code, 0xCFFFE, 0xCFFFF) ||
      mb_in_range(code, 0xDFFFE, 0xDFFFF) ||
      mb_in_range(code, 0xEFFFE, 0xEFFFF) ||
      mb_in_range(code, 0xFFFFE, 0xFFFFF) ||
      mb_in_range(code, 0x10FFFE, 0x10FFFF)) {
    return 0;
  }
  return 1;
}

static void mb_put_hex2(uint16_t *dst, int32_t pos, uint8_t byte) {
  static const char digits[] = "0123456789abcdef";
  dst[pos] = (uint16_t)digits[byte >> 4];
  dst[pos + 1] = (uint16_t)digits[byte & 0xF];
}

static int32_t mb_char_escape_len(int32_t code, int32_t quote) {
  int32_t len = 0;
  if (quote) {
    len += 1;
  }
  switch (code) {
    case '\'':
    case '\\':
      len += 2;
      break;
    case '\n':
    case '\r':
    case '\b':
    case '\t':
      len += 2;
      break;
    default:
      if (code >= 0x20 && code <= 0x7E) {
        len += 1;
      } else if (mb_char_is_printable(code)) {
        len += 1;
      } else if (code <= 0xFF) {
        len += 6;
      } else if (code <= 0xFFFF) {
        len += 8;
      } else {
        len += 10;
      }
      break;
  }
  if (quote) {
    len += 1;
  }
  return len;
}

static int32_t mb_write_char_escape(uint16_t *dst, int32_t pos,
                                    int32_t code, int32_t quote) {
  if (quote) {
    dst[pos++] = '\'';
  }
  switch (code) {
    case '\'':
    case '\\':
      dst[pos++] = '\\';
      dst[pos++] = (uint16_t)code;
      break;
    case '\n':
      dst[pos++] = '\\';
      dst[pos++] = 'n';
      break;
    case '\r':
      dst[pos++] = '\\';
      dst[pos++] = 'r';
      break;
    case '\b':
      dst[pos++] = '\\';
      dst[pos++] = 'b';
      break;
    case '\t':
      dst[pos++] = '\\';
      dst[pos++] = 't';
      break;
    default:
      if (code >= 0x20 && code <= 0x7E) {
        dst[pos++] = (uint16_t)code;
      } else if (mb_char_is_printable(code)) {
        dst[pos++] = (uint16_t)code;
      } else if (code <= 0xFF) {
        dst[pos++] = '\\';
        dst[pos++] = 'u';
        dst[pos++] = '{';
        mb_put_hex2(dst, pos, (uint8_t)code);
        pos += 2;
        dst[pos++] = '}';
      } else if (code <= 0xFFFF) {
        dst[pos++] = '\\';
        dst[pos++] = 'u';
        dst[pos++] = '{';
        mb_put_hex2(dst, pos, (uint8_t)(code >> 8));
        pos += 2;
        mb_put_hex2(dst, pos, (uint8_t)code);
        pos += 2;
        dst[pos++] = '}';
      } else {
        dst[pos++] = '\\';
        dst[pos++] = 'u';
        dst[pos++] = '{';
        mb_put_hex2(dst, pos, (uint8_t)(code >> 16));
        pos += 2;
        mb_put_hex2(dst, pos, (uint8_t)(code >> 8));
        pos += 2;
        mb_put_hex2(dst, pos, (uint8_t)code);
        pos += 2;
        dst[pos++] = '}';
      }
      break;
  }
  if (quote) {
    dst[pos++] = '\'';
  }
  return pos;
}

/* `uint16_t *mb_char_escape(int32_t code, int32_t quote)` — core
 * `Char::escape` (builtin/char.mbt): the quoted/escaped
 * representation of one code point. Fresh owned String. */
uint16_t *mb_char_escape(int32_t code, int32_t quote) {
  uint16_t *payload = moonbit_make_string_raw(mb_char_escape_len(code, quote));
  mb_write_char_escape(payload, 0, code, quote);
  return payload;
}

static int32_t mb_string_escape_unit_len(uint16_t unit) {
  switch (unit) {
    case '"':
    case '\\':
    case '\n':
    case '\r':
    case '\b':
    case '\t':
      return 2;
    default:
      return unit < 0x20 ? 6 : 1;
  }
}

/* `uint16_t *mb_string_escape(const uint16_t *s, int32_t quote)` —
 * core `String::escape` (builtin/show.mbt): the quoted/escaped
 * representation of the whole string. Takes ownership of `s`. */
uint16_t *mb_string_escape(const uint16_t *s, int32_t quote) {
  int32_t len = mb_length(s);
  int32_t total = 0;
  if (quote) {
    total += 1;
  }
  for (int32_t i = 0; i < len; i++) {
    total += mb_string_escape_unit_len(s[i]);
  }
  if (quote) {
    total += 1;
  }
  uint16_t *payload = moonbit_make_string_raw(total);
  int32_t pos = 0;
  if (quote) {
    payload[pos++] = '"';
  }
  for (int32_t i = 0; i < len; i++) {
    uint16_t unit = s[i];
    switch (unit) {
      case '"':
      case '\\':
        payload[pos++] = '\\';
        payload[pos++] = unit;
        break;
      case '\n':
        payload[pos++] = '\\';
        payload[pos++] = 'n';
        break;
      case '\r':
        payload[pos++] = '\\';
        payload[pos++] = 'r';
        break;
      case '\b':
        payload[pos++] = '\\';
        payload[pos++] = 'b';
        break;
      case '\t':
        payload[pos++] = '\\';
        payload[pos++] = 't';
        break;
      default:
        if (unit < 0x20) {
          payload[pos++] = '\\';
          payload[pos++] = 'u';
          payload[pos++] = '{';
          mb_put_hex2(payload, pos, (uint8_t)unit);
          pos += 2;
          payload[pos++] = '}';
        } else {
          payload[pos++] = unit;
        }
        break;
    }
  }
  if (quote) {
    payload[pos++] = '"';
  }
  moonbit_decref((void *)s);
  return payload;
}

/* `uint16_t *mb_debug_render_repr(const void *repr)` — single-line
 * rendering of a `Repr` enum value (the synthesized `Repr` enum of
 * `builtin_repr_decl`), used by `debug_inspect` in place of the
 * `debug` package's pretty-printer chain (`render_pruned` /
 * `prune_info` / `print_content`), which is outside the subset.
 * Fidelity boundary: every node renders on one line regardless of
 * length (core's 70-column threshold may wrap), and no depth
 * pruning is applied (`debug_inspect` passes `max_depth=None`).
 *
 * Layout, matching `builtin_repr_decl`'s declaration order (tag =
 * low byte of the object's header meta):
 *   0 UnitLit, 1 Integer(String), 2 DoubleLit(double),
 *   3 FloatLit(float), 4 BoolLit(i1), 5 CharLit(i32),
 *   6 StringLit(String), 7 Tuple(Array), 8 Array(Array),
 *   9 Record(Array), 10 Enum(String, Array),
 *   11 Map(Array), 12 RecordField(String, Repr),
 *   13 EnumLabeledArg(String, Repr), 14 Opaque(String, Repr),
 *   15 Literal(String), 16 MapEntry(Repr, Repr), 17 Omitted.
 * Payload fields follow `variant_payload_type`/`field_type_for_ty`:
 * `TyNamed`/`TyNamedArgs` fields are pointers, `TyBool` is i1,
 * `TyChar` is i32, `TyDouble`/`TyFloat` are f64/f32. The input
 * `Repr` is borrowed, not consumed; child pointers are read, never
 * decref'd. Fresh owned Strings are built with
 * `moonbit_make_string_raw` and joined with `moonbit_add_string`
 * (operands are decref'd after each join). */
static uint16_t *mb_repr_string_from_ascii(const char *s) {
  int32_t len = (int32_t)strlen(s);
  uint16_t *payload = moonbit_make_string_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(uint8_t)s[i];
  }
  return payload;
}

static uint16_t *mb_repr_join(uint16_t *a, uint16_t *b) {
  uint16_t *merged = moonbit_add_string(a, b);
  moonbit_decref(a);
  moonbit_decref(b);
  return merged;
}

static uint16_t *mb_repr_join3(uint16_t *a, uint16_t *b, uint16_t *c) {
  uint16_t *merged = mb_repr_join(a, b);
  return mb_repr_join(merged, c);
}

static int32_t mb_repr_tag(const void *repr) {
  return ((const struct moonbit_object *)repr - 1)->meta & 255;
}

static int32_t mb_repr_array_len(const void *array) {
  return ((const struct moonbit_object *)array - 1)->meta;
}

static uint16_t *mb_repr_render(const void *repr);

static uint16_t *mb_repr_render_children(const void *array) {
  int32_t len = mb_repr_array_len(array);
  uint16_t *result = mb_repr_string_from_ascii("");
  for (int32_t i = 0; i < len; i++) {
    if (i > 0) {
      result = mb_repr_join(result, mb_repr_string_from_ascii(", "));
    }
    result = mb_repr_join(result, mb_repr_render(((void **)array)[i]));
  }
  return result;
}

static uint16_t *mb_repr_render(const void *repr) {
  const uint8_t *p = (const uint8_t *)repr;
  switch (mb_repr_tag(repr)) {
    case 0: /* UnitLit */
      return mb_repr_string_from_ascii("()");
    case 1: { /* Integer(String) */
      const uint16_t *s = (const uint16_t *)*(const uint16_t *const *)p;
      moonbit_incref((void *)s);
      return (uint16_t *)s;
    }
    case 2: /* DoubleLit(double) */
      return mb_double_to_string(*(const double *)p);
    case 3: /* FloatLit(float) */
      return mb_float_to_string(*(const float *)p);
    case 4: /* BoolLit(i1) */
      return mb_bool_to_string(*(const uint8_t *)p);
    case 5: /* CharLit(i32) */
      return mb_char_escape(*(const int32_t *)p, 1);
    case 6: { /* StringLit(String) */
      const uint16_t *s = (const uint16_t *)*(const uint16_t *const *)p;
      moonbit_incref((void *)s);
      return mb_string_escape((const uint16_t *)s, 1);
    }
    case 7: /* Tuple(Array[Repr]) */
      return mb_repr_join3(mb_repr_string_from_ascii("("),
                           mb_repr_render_children(*(void *const *)p),
                           mb_repr_string_from_ascii(")"));
    case 8: /* Array(Array[Repr]) */
      return mb_repr_join3(mb_repr_string_from_ascii("["),
                           mb_repr_render_children(*(void *const *)p),
                           mb_repr_string_from_ascii("]"));
    case 9: /* Record(Array[Repr]) */
      return mb_repr_join3(mb_repr_string_from_ascii("{"),
                           mb_repr_render_children(*(void *const *)p),
                           mb_repr_string_from_ascii("}"));
    case 10: { /* Enum(String, Array[Repr]) */
      const uint16_t *name = (const uint16_t *)*(const uint16_t *const *)p;
      void **children = (void **)*(const uint16_t *const *)(p + sizeof(void *));
      if (mb_repr_array_len(children) == 0) {
        moonbit_incref((void *)name);
        return (uint16_t *)name;
      }
      moonbit_incref((void *)name);
      uint16_t *result = mb_repr_join((uint16_t *)name,
                                      mb_repr_string_from_ascii("("));
      result = mb_repr_join(result, mb_repr_render_children(children));
      return mb_repr_join(result, mb_repr_string_from_ascii(")"));
    }
    case 11: /* Map(Array[Repr]) */
      return mb_repr_join3(mb_repr_string_from_ascii("{"),
                           mb_repr_render_children(*(void *const *)p),
                           mb_repr_string_from_ascii("}"));
    case 12: { /* RecordField(String, Repr) */
      const uint16_t *name = (const uint16_t *)*(const uint16_t *const *)p;
      void *child = *(void *const *)(p + sizeof(void *));
      moonbit_incref((void *)name);
      uint16_t *result = mb_repr_join((uint16_t *)name,
                                      mb_repr_string_from_ascii(": "));
      return mb_repr_join(result, mb_repr_render(child));
    }
    case 13: { /* EnumLabeledArg(String, Repr) */
      const uint16_t *name = (const uint16_t *)*(const uint16_t *const *)p;
      void *child = *(void *const *)(p + sizeof(void *));
      moonbit_incref((void *)name);
      uint16_t *result = mb_repr_join((uint16_t *)name,
                                      mb_repr_string_from_ascii("="));
      return mb_repr_join(result, mb_repr_render(child));
    }
    case 14: { /* Opaque(String, Repr) */
      const uint16_t *name = (const uint16_t *)*(const uint16_t *const *)p;
      void *child = *(void *const *)(p + sizeof(void *));
      moonbit_incref((void *)name);
      uint16_t *result = mb_repr_join((uint16_t *)name,
                                      mb_repr_string_from_ascii(": "));
      result = mb_repr_join(result, mb_repr_render(child));
      return mb_repr_join3(mb_repr_string_from_ascii("<"), result,
                           mb_repr_string_from_ascii(">"));
    }
    case 15: { /* Literal(String) */
      const uint16_t *s = (const uint16_t *)*(const uint16_t *const *)p;
      moonbit_incref((void *)s);
      return (uint16_t *)s;
    }
    case 16: { /* MapEntry(Repr, Repr) */
      void *key = *(void *const *)p;
      void *value = *(void *const *)(p + sizeof(void *));
      uint16_t *result = mb_repr_join(mb_repr_render(key),
                                      mb_repr_string_from_ascii(": "));
      return mb_repr_join(result, mb_repr_render(value));
    }
    case 17: /* Omitted */
      return mb_repr_string_from_ascii("...");
    default:
      abort();
  }
}

uint16_t *mb_debug_render_repr(const void *repr) {
  return mb_repr_render(repr);
}

/* `uint16_t *mb_json_stringify(const void *json)` — compact
 * rendering of a `Json` enum value (core `json/json.mbt`
 * `Json::stringify(escape_slash=false, indent=0)`), used by
 * `json_inspect` in place of the `json` package's explicit-stack
 * `WriteFrame` walker, which is outside the subset. The input
 * `Json` is borrowed, not consumed; child pointers are read,
 * never decref'd. Layout, matching `builtin_json_decl`'s
 * declaration order (tag = low byte of the object's header
 * meta): 0 Null, 1 True, 2 False, 3 Number(double, Option),
 * 4 String(String), 5 Array(Array[Json]), 6 Object(Map). The
 * Number `repr` field is honored when `Some` (core writes it
 * verbatim); `None` falls back to the Double rendering.
 * Strings and object keys are quoted through `mb_string_escape`
 * (which consumes its input, so the string is incref'd first). */
static uint16_t *mb_json_render(const void *json);

static uint16_t *mb_json_string_from_ascii(const char *s) {
  int32_t len = (int32_t)strlen(s);
  uint16_t *payload = moonbit_make_string_raw(len);
  for (int32_t i = 0; i < len; i++) {
    payload[i] = (uint16_t)(uint8_t)s[i];
  }
  return payload;
}

static uint16_t *mb_json_join(uint16_t *a, uint16_t *b) {
  uint16_t *merged = moonbit_add_string(a, b);
  moonbit_decref(a);
  moonbit_decref(b);
  return merged;
}

static uint16_t *mb_json_render_array(const void *array) {
  int32_t len = ((const struct moonbit_object *)array - 1)->meta;
  uint16_t *result = mb_json_string_from_ascii("[");
  for (int32_t i = 0; i < len; i++) {
    if (i > 0) {
      result = mb_json_join(result, mb_json_string_from_ascii(","));
    }
    result = mb_json_join(result, mb_json_render(((void **)array)[i]));
  }
  return mb_json_join(result, mb_json_string_from_ascii("]"));
}

static uint16_t *mb_json_render(const void *json) {
  int32_t tag = ((const struct moonbit_object *)json - 1)->meta & 255;
  const void *p = json;
  switch (tag) {
    case 0: /* Null */
      return mb_json_string_from_ascii("null");
    case 1: /* True */
      return mb_json_string_from_ascii("true");
    case 2: /* False */
      return mb_json_string_from_ascii("false");
    case 3: { /* Number(double, Option[String]) */
      const void *repr_opt = *(void *const *)(p + sizeof(double));
      if (((const struct moonbit_object *)repr_opt - 1)->meta & 255) {
        /* Option tag 1 is `None` (declaration order Some, None);
         * tag 0 is `Some` (field 0). */
        return mb_double_to_string(*(const double *)p);
      }
      const uint16_t *s =
          (const uint16_t *)*(const uint16_t *const *)repr_opt;
      moonbit_incref((void *)s);
      return (uint16_t *)s;
    }
    case 4: { /* String(String) */
      const uint16_t *s = (const uint16_t *)*(const uint16_t *const *)p;
      moonbit_incref((void *)s);
      return mb_string_escape(s, 1);
    }
    case 5: /* Array(Array[Json]) */
      return mb_json_render_array(*(void *const *)p);
    case 6: { /* Object(Map[String, Json]) */
      void **members = (void **)*(void *const *)p;
      int32_t len = ((const struct moonbit_object *)members - 1)->meta;
      uint16_t *result = mb_json_string_from_ascii("{");
      for (int32_t i = 0; i < len; i++) {
        if (i > 0) {
          result = mb_json_join(result, mb_json_string_from_ascii(","));
        }
        void *entry = members[i];
        const uint16_t *key =
            (const uint16_t *)*(const uint16_t *const *)entry;
        moonbit_incref((void *)key);
        uint16_t *key_text = mb_string_escape(key, 1);
        result = mb_json_join(result, key_text);
        result = mb_json_join(result, mb_json_string_from_ascii(":"));
        result = mb_json_join(
            result, mb_json_render(*(void *const *)(entry + sizeof(void *))));
      }
      return mb_json_join(result, mb_json_string_from_ascii("}"));
    }
    default:
      abort();
  }
}

uint16_t *mb_json_stringify(const void *json) {
  return mb_json_render(json);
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
int mb_string_view_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) __asm__("_" "mb_string_view_range_equal");
int mb_string_view_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) { return mb_string_view_range_equal(a, b, c, d, e); }
int mb_string_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) __asm__("_" "mb_string_range_equal");
int mb_string_range_equal_a64(const uint16_t *a, int32_t b, const uint16_t *c, int32_t d, int32_t e) { return mb_string_range_equal(a, b, c, d, e); }
int mb_bytes_range_equal_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) __asm__("_" "mb_bytes_range_equal");
int mb_bytes_range_equal_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) { return mb_bytes_range_equal(a, b, c, d, e); }
int mb_bytes_range_equal_borrowed_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) __asm__("_" "mb_bytes_range_equal_borrowed");
int mb_bytes_range_equal_borrowed_a64(const uint8_t *a, int32_t b, const uint8_t *c, int32_t d, int32_t e) { return mb_bytes_range_equal_borrowed(a, b, c, d, e); }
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
int32_t mb_string_view_rev_index_of_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) __asm__("_" "mb_string_view_rev_index_of");
int32_t mb_string_view_rev_index_of_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) { return mb_string_view_rev_index_of(a, b, c, d, e, f); }
int32_t mb_string_view_index_of_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) __asm__("_" "mb_string_view_index_of");
int32_t mb_string_view_index_of_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f) { return mb_string_view_index_of(a, b, c, d, e, f); }
int32_t mb_string_view_trim_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f, int32_t g) __asm__("_" "mb_string_view_trim");
int32_t mb_string_view_trim_a64(const uint16_t *a, int32_t b, int32_t c, const uint16_t *d, int32_t e, int32_t f, int32_t g) { return mb_string_view_trim(a, b, c, d, e, f, g); }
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
uint16_t * mb_char_escape_a64(int32_t a, int32_t b) __asm__("_" "mb_char_escape");
uint16_t * mb_char_escape_a64(int32_t a, int32_t b) { return mb_char_escape(a, b); }
uint16_t * mb_string_escape_a64(const uint16_t *a, int32_t b) __asm__("_" "mb_string_escape");
uint16_t * mb_string_escape_a64(const uint16_t *a, int32_t b) { return mb_string_escape(a, b); }
uint16_t * mb_debug_render_repr_a64(const void *a) __asm__("_" "mb_debug_render_repr");
uint16_t * mb_debug_render_repr_a64(const void *a) { return mb_debug_render_repr(a); }
uint16_t * mb_json_stringify_a64(const void *a) __asm__("_" "mb_json_stringify");
uint16_t * mb_json_stringify_a64(const void *a) { return mb_json_stringify(a); }
#endif
