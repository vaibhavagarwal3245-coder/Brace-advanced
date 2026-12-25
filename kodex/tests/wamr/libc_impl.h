/* Tiny allocator for the freestanding test programs (the real toolchain has wasi-libc). */
#include <stdlib.h>
static char g_arena[1 << 20];
static size_t g_top;
void *malloc(size_t n) {
    n = (n + 15) & ~(size_t)15;
    if (g_top + n + 16 > sizeof g_arena) return 0;
    char *p = g_arena + g_top;
    *(size_t *)p = n;
    g_top += n + 16;
    return p + 16;
}
void free(void *p) { (void)p; }
void *realloc(void *p, size_t n) {
    if (!p) return malloc(n);
    size_t old = *(size_t *)((char *)p - 16);
    if (n <= old) return p;
    char *q = (char *)malloc(n);
    if (!q) return 0;
    for (size_t i = 0; i < old; i++) q[i] = ((char *)p)[i];
    return q;
}
