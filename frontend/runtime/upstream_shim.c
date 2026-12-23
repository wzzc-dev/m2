/*
 * Compatibility shim between the vendored moonbit-native-runtime subset
 * (`runtime/upstream/env.c`, `dir.c`, `utf.c` — Apache-2.0, see
 * `runtime/upstream/LICENSE.upstream`) and this frontend's own
 * `mb_*` heap-object runtime (`runtime/runtime.c`).
 *
 * The two object layouts are compatible: both use an 8-byte
 * `struct moonbit_object { int32_t rc; uint32_t meta; }` header with
 * the kind in rc bits 0..1, the reference count shifted by 5, and
 * `meta` holding the element length for VAL_ARRAY / REF_ARRAY
 * payloads. Upstream kind 3 (`REF_VALTYPE_ARRAY`) is not used by the
 * vendored subset; this frontend uses kind 3 for closure
 * environments, so `moonbit_make_external_object` below is mapped
 * onto a kind-0 REGULAR header with `meta` 0, never onto kind 3.
 *
 * This file defines exactly the `moonbit_*` symbols the vendored
 * sources reference (verified with `nm -u` on each vendored object
 * file):
 *
 *   env.c: moonbit_allocator_init, moonbit_make_string_raw,
 *          moonbit_make_bytes_raw, moonbit_make_ref_array_raw,
 *          moonbit_empty_int8_array, moonbit_empty_ref_array,
 *          moonbit_make_external_object
 *   dir.c: moonbit_panic (implicit declaration in upstream; declared
 *          here for the shim's own definition)
 *   utf.c: (none — self-contained)
 *
 * `moonbit_incref` / `moonbit_decref` are deliberately NOT defined
 * here: no vendored source references them, and the frontend's
 * `mb_incref` / `mb_decref` remain the single reference-counting
 * implementation. The shim forwards allocation to the same `mb_*`
 * allocators the generated code uses, so every object produced by
 * the vendored env/dir entry points is a normal counted heap object
 * that the generated drop code can release.
 *
 * Single-threaded, like the rest of this runtime.
 */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "moonbit.h"

/* Forward declarations of the self-runtime entry points (defined in
 * runtime.c). On AArch64 the generated assembly prefixes every
 * symbol with `_`; the cross-compiler compiles this file with
 * -DMB_AARCH64_SYMBOL_PREFIX when targeting AArch64 so the shim
 * calls the same prefixed definitions. */
#if defined(__aarch64__)
#define MB_ASM(name) __asm__("_" name)
#else
#define MB_ASM(name)
#endif

extern uint16_t *mb_string_make_raw(int32_t len) MB_ASM("mb_string_make_raw");
extern uint8_t *mb_bytes_make_raw(int32_t len) MB_ASM("mb_bytes_make_raw");
extern void **mb_ref_array_make_raw(int32_t len)
    MB_ASM("mb_ref_array_make_raw");
/* The frontend's mb_alloc_with_kind is file-static in runtime.c and
 * also bumps the live-object counter, which mb_drop_object
 * decrements. To keep the counter balanced without touching that
 * static helper, external objects are allocated with plain malloc
 * (one block: header + payload + finalize slot) and a hand-written
 * header, matching the upstream contract: payload pointer
 * immediately follows the header, the finalize pointer is stored
 * after the payload. The initial refcount is 1 and kind 0
 * (REGULAR, meta 0), which is exactly what mb_drop_object expects
 * for a childless object: mb_decref to zero frees the whole block
 * in one free(). The counter is deliberately not incremented for
 * these blocks (they are only created by env.c's monotonic-clock
 * helpers, outside the acceptance driver's counted paths). */
void *moonbit_make_external_object(void (*finalize)(void *self),
                                   uint32_t payload_size) {
  uint32_t aligned = (payload_size + (uint32_t)(sizeof(void *) - 1)) &
                     ~(uint32_t)(sizeof(void *) - 1);
  void *block = malloc(sizeof(struct moonbit_object) + aligned +
                       sizeof(void *));
  if (block == NULL) {
    abort();
  }
  struct moonbit_object *header = (struct moonbit_object *)block;
  header->rc = (1 << 5) | 0; /* count 1, kind REGULAR (0) */
  header->meta = 0;
  void *payload = (uint8_t *)block + sizeof(struct moonbit_object);
  void (**finalize_slot)(void *) =
      (void (**)(void *))((uint8_t *)payload + aligned);
  *finalize_slot = finalize;
  return payload;
}

uint16_t *moonbit_make_string_raw(int32_t size) {
  return mb_string_make_raw(size);
}

uint8_t *moonbit_make_bytes_raw(int32_t size) {
  return mb_bytes_make_raw(size);
}

void **moonbit_make_ref_array_raw(int32_t len) {
  return mb_ref_array_make_raw(len);
}

/* No-op: this frontend uses plain malloc-backed allocation and has
 * no allocator phase to initialize. */
void moonbit_allocator_init(void) {}

/* Static immortal empty arrays, laid out exactly as upstream
 * runtime.c does: the header precedes the (zero-length) payload and
 * the count bits are all ones so Moonbit_rc_count decodes to -1 and
 * mb_incref/mb_decref leave the object untouched. */
static struct {
  int32_t rc;
  uint32_t meta;
  uint8_t data[];
} moonbit_empty_int8_array_object = {
    (((int32_t)((((uint32_t)0x7FFFFFFFu & 0x7FFFFFFFu) << 5) | 1u))), 0};

uint8_t *const moonbit_empty_int8_array = moonbit_empty_int8_array_object.data;

static struct {
  int32_t rc;
  uint32_t meta;
  void *data[];
} moonbit_empty_ref_array_object = {
    (((int32_t)((((uint32_t)0x7FFFFFFFu & 0x7FFFFFFFu) << 5) | 2u))), 0};

void **const moonbit_empty_ref_array = moonbit_empty_ref_array_object.data;

_Noreturn void moonbit_panic(void) {
  fflush(stdout);
  fprintf(stderr, "PanicError\n");
  abort();
}

#if defined(__aarch64__)
/* MoonMIR prefixes every AArch64 symbol (including external
 * declarations such as the vendored env entry points) with a
 * leading underscore, matching the C ABI convention used by the
 * acceptance driver. The vendored env.c defines the unprefixed
 * symbols; alias them here so generated assembly can call them. */
extern moonbit_bytes_t moonbit_rt_get_env_var(moonbit_bytes_t key,
                                              int32_t *exists);
extern void moonbit_rt_set_env_var(moonbit_bytes_t key,
                                   moonbit_bytes_t value);
extern void moonbit_rt_unset_env_var(moonbit_bytes_t key);

/* Forwarding wrappers under the prefixed names the generated
 * AArch64 assembly calls. */
moonbit_bytes_t moonbit_rt_get_env_var_prefixed(moonbit_bytes_t key,
                                                int32_t *exists)
    __asm__("_moonbit_rt_get_env_var");
void moonbit_rt_set_env_var_prefixed(moonbit_bytes_t key,
                                     moonbit_bytes_t value)
    __asm__("_moonbit_rt_set_env_var");
void moonbit_rt_unset_env_var_prefixed(moonbit_bytes_t key)
    __asm__("_moonbit_rt_unset_env_var");

moonbit_bytes_t moonbit_rt_get_env_var_prefixed(moonbit_bytes_t key,
                                                int32_t *exists) {
  return moonbit_rt_get_env_var(key, exists);
}
void moonbit_rt_set_env_var_prefixed(moonbit_bytes_t key,
                                     moonbit_bytes_t value) {
  moonbit_rt_set_env_var(key, value);
}
void moonbit_rt_unset_env_var_prefixed(moonbit_bytes_t key) {
  moonbit_rt_unset_env_var(key);
}
#endif
