#include "wasi.h"
void _start(void) { put(1, "hello from wasm\n"); }
