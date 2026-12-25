#include "wasi.h"
void _start(void) { put(1, "about to trap\n"); volatile int *p = (volatile int *)0x7ffffff0; (void)*p; }
