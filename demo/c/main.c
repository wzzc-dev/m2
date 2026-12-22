#include <stdio.h>

// MoonMIR emits the AArch64 function with a leading underscore on this target.
#if defined(__aarch64__)
extern int add(int, int) __asm__("_add");
#else
extern int add(int, int);
#endif

int main(void) {
  int result = add(40, 2);
  printf("%d\n", result);
  return 0;
}
