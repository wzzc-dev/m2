#include <stdio.h>

// C driver for the `test` block acceptance run (see
// frontend/examples.mbt::test_runner_source): register layouts,
// initialize degraded top-level `let`s, then run every `test`
// block in source order via the generated `test_main`. Each test
// name is printed before the test runs; a failed assertion traps
// (mb_abort -> abort()) and the process exits non-zero.
#if defined(__aarch64__)
extern void test_main(void) __asm__("_test_main");
extern void mb_register_layouts(void) __asm__("_mb_register_layouts");
extern void mb_init_top_lets(void) __asm__("_mb_init_top_lets");
#else
extern void test_main(void);
extern void mb_register_layouts(void);
extern void mb_init_top_lets(void);
#endif

int main(void) {
  mb_register_layouts();
  mb_init_top_lets();
  test_main();
  printf("all tests passed\n");
  return 0;
}
