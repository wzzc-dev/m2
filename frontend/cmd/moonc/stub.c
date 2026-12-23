/*
 * Host-side file IO for the moonc shim. The shim is a normal MoonBit
 * executable; these helpers bridge it to the host filesystem so it
 * can read .mbt sources and write .core/.mi/.c artifacts. All text
 * crosses the boundary as MoonBit UTF-16 strings (length passed
 * explicitly); the C side converts to/from UTF-8 bytes.
 */
#include <moonbit.h>
#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *utf16_to_utf8(const uint16_t *src, int32_t len, size_t *out_len) {
  /* Reserve room for the NUL terminator: callers pass the buffer to
   * fopen, which scans for a zero byte. */
  size_t cap = 64, n = 0;
  char *buf = malloc(cap);
  for (int32_t i = 0; i < len; i++) {
    uint32_t cp = src[i];
    if (cp < 0x80) {
      if (n + 2 >= cap) { cap *= 2; buf = realloc(buf, cap); }
      buf[n++] = (char)cp;
    } else if (cp < 0x800) {
      if (n + 3 >= cap) { cap *= 2; buf = realloc(buf, cap); }
      buf[n++] = (char)(0xC0 | (cp >> 6));
      buf[n++] = (char)(0x80 | (cp & 0x3F));
    } else {
      if (n + 4 >= cap) { cap *= 2; buf = realloc(buf, cap); }
      buf[n++] = (char)(0xE0 | (cp >> 12));
      buf[n++] = (char)(0x80 | ((cp >> 6) & 0x3F));
      buf[n++] = (char)(0x80 | (cp & 0x3F));
    }
  }
  buf[n] = 0;
  *out_len = n;
  return buf;
}

/* Decode one UTF-8 byte sequence at data[i]; returns the code point and
 * sets *consumed to the number of bytes used. Invalid or truncated
 * sequences decode as U+FFFD and consume exactly one byte. */
static uint32_t utf8_decode_one(const unsigned char *data, size_t len,
                                size_t i, size_t *consumed) {
  unsigned char c = data[i];
  if (c < 0x80) { *consumed = 1; return c; }
  if ((c & 0xE0) == 0xC0 && i + 1 < len &&
      (data[i + 1] & 0xC0) == 0x80) {
    *consumed = 2;
    return ((c & 0x1F) << 6) | (data[i + 1] & 0x3F);
  }
  if ((c & 0xF0) == 0xE0 && i + 2 < len &&
      (data[i + 1] & 0xC0) == 0x80 && (data[i + 2] & 0xC0) == 0x80) {
    *consumed = 3;
    return ((c & 0x0F) << 12) | ((data[i + 1] & 0x3F) << 6) |
           (data[i + 2] & 0x3F);
  }
  if ((c & 0xF8) == 0xF0 && i + 3 < len &&
      (data[i + 1] & 0xC0) == 0x80 && (data[i + 2] & 0xC0) == 0x80 &&
      (data[i + 3] & 0xC0) == 0x80) {
    uint32_t cp = ((c & 0x07) << 18) | ((data[i + 1] & 0x3F) << 12) |
                  ((data[i + 2] & 0x3F) << 6) | (data[i + 3] & 0x3F);
    if (cp >= 0x10000 && cp <= 0x10FFFF) {
      *consumed = 4;
      return cp;
    }
  }
  *consumed = 1;
  return 0xFFFD;
}

static moonbit_string_t utf8_to_utf16(const unsigned char *data, size_t len) {
  /* First pass: count UTF-16 units. At most one unit per input byte. */
  size_t count = 0;
  for (size_t i = 0; i < len;) {
    size_t used;
    uint32_t cp = utf8_decode_one(data, len, i, &used);
    count += cp > 0xFFFF ? 2 : 1;
    i += used;
  }
  moonbit_string_t result = moonbit_make_string_raw((int32_t)count);
  size_t n = 0;
  for (size_t i = 0; i < len;) {
    size_t used;
    uint32_t cp = utf8_decode_one(data, len, i, &used);
    if (cp > 0xFFFF) {
      cp -= 0x10000;
      result[n++] = (uint16_t)(0xD800 + (cp >> 10));
      result[n++] = (uint16_t)(0xDC00 + (cp & 0x3FF));
    } else {
      result[n++] = (uint16_t)cp;
    }
    i += used;
  }
  return result;
}

MOONBIT_FFI_EXPORT moonbit_string_t mbmoonc_read_file(
    moonbit_string_t path, int32_t path_len) {
  size_t len;
  char *utf8 = utf16_to_utf8(path, path_len, &len);
  FILE *f = fopen(utf8, "rb");
  free(utf8);
  if (!f) return moonbit_make_string_raw(0);
  fseek(f, 0, SEEK_END);
  long sz = ftell(f);
  fseek(f, 0, SEEK_SET);
  unsigned char *data = malloc((size_t)(sz > 0 ? sz : 1) + 1);
  size_t got = fread(data, 1, sz > 0 ? (size_t)sz : 0, f);
  fclose(f);
  data[got] = 0;
  moonbit_string_t result = utf8_to_utf16(data, got);
  free(data);
  return result;
}

/* Returns 1 when the file at `path` starts with the shim's
 * "MBMOONC-CORE1\n" magic, without materializing the whole file.
 * Official binary cores are rejected on the first bytes, so
 * link-core never has to decode them as text. */
MOONBIT_FFI_EXPORT int32_t mbmoonc_core_magic(
    moonbit_string_t path, int32_t path_len) {
  static const char magic[] = "MBMOONC-CORE1\n";
  size_t len;
  char *utf8 = utf16_to_utf8(path, path_len, &len);
  FILE *f = fopen(utf8, "rb");
  free(utf8);
  if (!f) return 0;
  char head[sizeof(magic) - 1];
  size_t got = fread(head, 1, sizeof(head), f);
  fclose(f);
  return got == sizeof(head) && memcmp(head, magic, sizeof(head)) == 0;
}

MOONBIT_FFI_EXPORT int32_t mbmoonc_write_file(
    moonbit_string_t path, int32_t path_len,
    moonbit_string_t content, int32_t content_len) {
  size_t plen, clen;
  char *p = utf16_to_utf8(path, path_len, &plen);
  char *c = utf16_to_utf8(content, content_len, &clen);
  FILE *f = fopen(p, "wb");
  free(p);
  if (!f) { free(c); return 0; }
  size_t wrote = fwrite(c, 1, clen, f);
  fclose(f);
  free(c);
  return wrote == clen ? 1 : 0;
}

MOONBIT_FFI_EXPORT int32_t mbmoonc_file_exists(
    moonbit_string_t path, int32_t path_len) {
  size_t len;
  char *utf8 = utf16_to_utf8(path, path_len, &len);
  FILE *f = fopen(utf8, "rb");
  free(utf8);
  if (f) { fclose(f); return 1; }
  return 0;
}

/* List the entry names directly inside `dir` (excluding "." and
 * ".."), sorted byte-wise, joined by '\n'. Returns an empty
 * string when the directory cannot be opened. Sorting is done
 * by the MoonBit side via the '\n'-joined order here (a simple
 * insertion sort; package dirs hold a handful of files). */
MOONBIT_FFI_EXPORT moonbit_string_t mbmoonc_list_dir(
    moonbit_string_t dir, int32_t dir_len) {
  size_t len;
  char *utf8 = utf16_to_utf8(dir, dir_len, &len);
  DIR *d = opendir(utf8);
  free(utf8);
  if (!d) return moonbit_make_string_raw(0);
  char **names = NULL;
  size_t count = 0, cap = 0;
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (!strcmp(ent->d_name, ".") || !strcmp(ent->d_name, "..")) continue;
    if (count == cap) {
      cap = cap ? cap * 2 : 16;
      names = realloc(names, cap * sizeof(char *));
    }
    names[count++] = strdup(ent->d_name);
  }
  closedir(d);
  for (size_t i = 1; i < count; i++) {
    char *key = names[i];
    size_t j = i;
    while (j > 0 && strcmp(names[j - 1], key) > 0) {
      names[j] = names[j - 1];
      j--;
    }
    names[j] = key;
  }
  size_t total = 0;
  for (size_t i = 0; i < count; i++) total += strlen(names[i]) + 1;
  char *joined = malloc(total ? total : 1);
  size_t n = 0;
  for (size_t i = 0; i < count; i++) {
    size_t l = strlen(names[i]);
    memcpy(joined + n, names[i], l);
    n += l;
    if (i + 1 < count) joined[n++] = '\n';
    free(names[i]);
  }
  free(names);
  moonbit_string_t result = utf8_to_utf16((const unsigned char *)joined, n);
  free(joined);
  return result;
}
