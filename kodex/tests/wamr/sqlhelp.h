#include "wasi.h"
#include "libc_impl.h"
#include <sqlite3.h>
static void putnum(long long v) { char b[24]; int n = 0; if (v < 0) { put(1, "-"); v = -v; } if (!v) b[n++] = '0'; while (v) { b[n++] = (char)('0' + v % 10); v /= 10; } char o[24]; for (int i = 0; i < n; i++) o[i] = b[n - 1 - i]; o[n] = 0; put(1, o); }
