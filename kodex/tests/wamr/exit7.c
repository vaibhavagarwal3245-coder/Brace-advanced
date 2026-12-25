#include "wasi.h"
void _start(void) { put(1, "bye\n"); proc_exit(7); }
