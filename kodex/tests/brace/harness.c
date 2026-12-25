// Runs the real WasmRunner.c + BraceHost.c on real WAMR with scripted input. usage: harness <wasm> <dir> <calc|term|stop>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "BraceHost.h"
#include "WasmRunner.h"
static int frames, raw_on, raw_off, in_w; static const char *mode, *dir;
static void on_open(void *c, int w, int h, const char *t) { (void)c; fprintf(stderr, "open %dx%d %s\n", w, h, t); }
static void on_frame(void *c, const uint8_t *p, int w, int h) { (void)c; frames++; char n[512]; snprintf(n, sizeof n, "%s/last.ppm", dir);
    FILE *f = fopen(n, "wb"); fprintf(f, "P6 %d %d 255\n", w, h); for (int i = 0; i < w * h; i++) fwrite(p + i * 4, 1, 3, f); fclose(f); }
static void on_raw(void *c, int r) { (void)c; if (r) raw_on++; else raw_off++; }
static void ms(int n) { usleep(n * 1000); }
static void click(int x, int y) { brace_host_push_event(5, 1, x, y, 0, NULL); brace_host_push_event(6, 1, x, y, 0, NULL); ms(150); }
static void *script(void *a) { (void)a; ms(700);
    if (!strcmp(mode, "calc")) { click(30, 150); click(270, 150); click(110, 150); click(270, 230); /* 1 + 2 = */
        brace_host_push_event(4, 0, 0, 0, 0, "+"); brace_host_push_event(4, 0, 0, 0, 0, "4"); ms(200); brace_host_push_event(2, 27, 0, 0, 0, NULL); }
    else if (!strcmp(mode, "term")) { const char *k = "ddda"; for (; *k; k++) { if (write(in_w, k, 1) != 1) break; ms(120); } if (write(in_w, "q", 1) != 1) perror("w"); }
    else if (!strcmp(mode, "stop")) { ms(300); atharv_wasm_request_stop(); }
    return NULL; }
int main(int argc, char **argv) {
    if (argc < 4) return 2;
    mode = argv[3]; dir = argv[2];
    BraceDisplay d = { on_open, on_frame, NULL, on_raw, NULL }; brace_host_set_display(&d);
    FILE *f = fopen(argv[1], "rb"); fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f); uint8_t *w = malloc(n); if (fread(w, 1, n, f) != (size_t)n) return 2;
    int in[2]; if (pipe(in)) return 2; in_w = in[1];
    pthread_t t; pthread_create(&t, NULL, script, NULL);
    char err[512] = ""; int code = 0; struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a);
    int st = atharv_wasm_run(w, n, dir, in[0], 1, 2, 2 * 1024 * 1024, err, sizeof err, &code);
    clock_gettime(CLOCK_MONOTONIC, &b); pthread_join(t, NULL);
    printf("\n[status=%d code=%d frames=%d raw_on=%d raw_off=%d secs=%.1f %s]\n", st, code, frames, raw_on, raw_off, b.tv_sec - a.tv_sec + (b.tv_nsec - a.tv_nsec) / 1e9, err);
    return 0;
}
