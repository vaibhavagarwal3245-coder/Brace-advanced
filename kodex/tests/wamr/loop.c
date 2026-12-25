#include "wasi.h"
void _start(void) { put(1, "looping\n"); volatile unsigned long i = 0; for (;;) i++; }
