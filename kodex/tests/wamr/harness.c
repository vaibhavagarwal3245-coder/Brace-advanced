// Runs the REAL ATHARVCode/Runtime/WasmRunner.c against REAL WAMR (Linux build, same feature flags as iOS
// via scripts/wamr_flags.cmake). Every run uses a fresh thread and a fresh token, like the app does.
#include <assert.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "WasmRunner.h"

typedef struct { const char *path; const char *in; int cancel_ms; int status; int code; char out[512]; char err[512]; } Run;
typedef struct { Run *r; int outfd, infd, errfd; } Arg;

static uint8_t *slurp(const char *p, size_t *n) { FILE *f = fopen(p, "rb"); if (!f) { perror(p); exit(2); }
  fseek(f, 0, SEEK_END); *n = (size_t)ftell(f); rewind(f); uint8_t *b = malloc(*n); assert(fread(b, 1, *n, f) == *n); fclose(f); return b; }
static void *worker(void *p) { Arg *a = p; size_t n; uint8_t *w = slurp(a->r->path, &n);
  a->r->status = atharv_wasm_run(w, n, getenv("KODEX_TEST_DIR") ? getenv("KODEX_TEST_DIR") : "/tmp", a->infd, a->outfd, a->errfd, 2 * 1024 * 1024,
                                 a->r->err, sizeof a->r->err, &a->r->code); free(w); return NULL; }
static void *canceller(void *p) { Arg *a = p; usleep((useconds_t)a->r->cancel_ms * 1000); atharv_wasm_request_stop(); return NULL; }

static void go(Run *r) {
    int o[2], e[2], i[2]; assert(!pipe(o) && !pipe(e) && !pipe(i));
    if (r->in) { assert(write(i[1], r->in, strlen(r->in)) > 0); }
    close(i[1]);
    Arg a = { r, o[1], i[0], e[1] };
    pthread_t t, c; pthread_create(&t, NULL, worker, &a);
    if (r->cancel_ms > 0) pthread_create(&c, NULL, canceller, &a);
    pthread_join(t, NULL); if (r->cancel_ms > 0) pthread_join(c, NULL);
    close(o[1]); close(e[1]);
    ssize_t n = read(o[0], r->out, sizeof r->out - 1); r->out[n > 0 ? n : 0] = 0;
    close(o[0]); close(e[0]); close(i[0]);
}
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n  status=%d code=%d out=[%s] err=[%s]\n", __LINE__, #c, r.status, r.code, r.out, r.err); return 1; } } while (0)

int main(int argc, char **argv) {
    const char *d = argc > 1 ? argv[1] : "."; char p[512]; Run r;
    if (argc >= 4) {   /* single-program mode: harness <dir> <name> <expected-substring> */
        memset(&r, 0, sizeof r); snprintf(p, sizeof p, "%s/%s.wasm", d, argv[2]); r.path = p; go(&r);
        printf("[%s] status=%d code=%d\n%s", argv[2], r.status, r.code, r.out);
        if (r.err[0]) printf("err: %s\n", r.err);
        return (r.status == ATHARV_WASM_OK && r.code == 0 && strstr(r.out, argv[3])) ? 0 : 1;
    }
#define RUN(name, input, cancel) do { memset(&r, 0, sizeof r); snprintf(p, sizeof p, "%s/%s.wasm", d, name); r.path = p; r.in = input; r.cancel_ms = cancel; go(&r); } while (0)

    RUN("hello", NULL, 0);   CHECK(r.status == ATHARV_WASM_OK && r.code == 0 && strstr(r.out, "hello from wasm"));
    RUN("exit7", NULL, 0);   CHECK(r.status == ATHARV_WASM_OK && r.code == 7 && strstr(r.out, "bye"));
    RUN("stdin_echo", "ping", 0); CHECK(r.status == ATHARV_WASM_OK && r.code == 4 && strstr(r.out, "got:ping"));
    RUN("trap", NULL, 0);    CHECK(r.status == ATHARV_WASM_TRAP && r.code == 134 && strstr(r.out, "about to trap") && r.err[0]);
    // Stop a long-running program, then immediately run again on a new thread/token (the app's real sequence).
    RUN("features", NULL, 0); CHECK(r.status == ATHARV_WASM_OK && r.code == 0 && strstr(r.out, "features ok"));
    RUN("loop", NULL, 300);  CHECK(r.status == ATHARV_WASM_STOPPED && r.code == 130 && strstr(r.out, "looping"));
    RUN("hello", NULL, 0);   CHECK(r.status == ATHARV_WASM_OK && r.code == 0 && strstr(r.out, "hello from wasm"));
    RUN("loop", NULL, 100);  CHECK(r.status == ATHARV_WASM_STOPPED && r.code == 130);
    RUN("exit7", NULL, 0);   CHECK(r.status == ATHARV_WASM_OK && r.code == 7);
    for (int k = 0; k < 25; k++) { RUN("hello", NULL, 0); CHECK(r.status == ATHARV_WASM_OK && r.code == 0); }
    puts("real WAMR + real WasmRunner.c: all checks passed");
    return 0;
}
