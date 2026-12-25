// Freestanding WASI access for the test programs (no libc needed).
#define WASI_IMPORT(n) __attribute__((__import_module__("wasi_snapshot_preview1"), __import_name__(n)))
typedef struct { const void *buf; unsigned len; } iovec_t;
WASI_IMPORT("fd_write") unsigned fd_write(int fd, const iovec_t *iov, int n, unsigned *nw);
WASI_IMPORT("fd_read")  unsigned fd_read(int fd, const iovec_t *iov, int n, unsigned *nr);
WASI_IMPORT("proc_exit") __attribute__((noreturn)) void proc_exit(int code);
static void put(int fd, const char *s) { unsigned n = 0, w; while (s[n]) n++; iovec_t v = { s, n }; fd_write(fd, &v, 1, &w); }
