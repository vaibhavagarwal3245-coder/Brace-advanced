// Exercises instructions clang emits by default for wasm32 (generic CPU): bulk memory (memory.copy/fill),
// non-trapping float-to-int (saturating), sign extension, multi-value returns.
#include "wasi.h"
typedef struct { long long a; long long b; } Pair;
__attribute__((noinline)) Pair two(long long x) { Pair p = { x * 2, x * 3 }; return p; }
static char src[4096], dst[4096];
void _start(void) {
    for (int i = 0; i < 4096; i++) src[i] = (char)i;
    __builtin_memcpy(dst, src, sizeof src);               // memory.copy
    __builtin_memset(src, 0x5a, sizeof src);              // memory.fill
    volatile double big = 1e30, nan = 0.0 / 0.0;
    int sat = (int)big, nn = (int)nan;                    // i32.trunc_sat_f64_s: 2147483647 and 0, no trap
    volatile signed char sc = -3; int ext = sc;           // sign-extension ops
    Pair p = two(7);
    int ok = dst[300] == (char)300 && src[10] == 0x5a && sat == 2147483647 && nn == 0 && ext == -3 && p.a == 14 && p.b == 21;
    put(1, ok ? "features ok\n" : "features BAD\n");
    proc_exit(ok ? 0 : 1);
}
