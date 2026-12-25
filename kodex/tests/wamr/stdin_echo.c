#include "wasi.h"
void _start(void) { char b[64]; iovec_t v = { b, sizeof b }; unsigned n = 0; fd_read(0, &v, 1, &n);
  put(1, "got:"); iovec_t o = { b, n }; unsigned w; fd_write(1, &o, 1, &w); proc_exit((int)n); }
