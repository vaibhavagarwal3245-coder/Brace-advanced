// Test host: runs a .wasm through the real WasmRunner.c. usage: host <wasm> <project-dir>
// Program stdin/stdout/stderr are the host's own; the result line is "@status <status> <exit> <message>".
#include <stdio.h>
#include <stdlib.h>
#include "BraceHost.h"
#include "WasmRunner.h"
static const char *dir;
// The SDL cases expect this input script once a window opens: a click, a key, some text, then quit.
static void on_open(void *c, int w, int h, const char *t) {
    (void)c; fprintf(stderr, "@open %dx%d %s\n", w, h, t);
    brace_host_push_event(5, 1, 10, 12, 0, NULL);
    brace_host_push_event(2, 97, 0, 0, 0, NULL);
    brace_host_push_event(4, 0, 0, 0, 0, "z");
    brace_host_push_event(1, 0, 0, 0, 0, NULL);
}
static void on_frame(void *c, const uint8_t *p, int w, int h) {
    (void)c; char name[1024]; snprintf(name, sizeof name, "%s/frame.rgba", dir);
    FILE *f = fopen(name, "wb"); if (!f) return; fwrite(p, 4, (size_t)w * (size_t)h, f); fclose(f);
}
static void on_raw(void *c, int r) { (void)c; (void)r; }
int main(int argc, char **argv) {
    if (argc < 3) return 2;
    BraceDisplay d = { on_open, on_frame, NULL, on_raw, NULL };
    dir = argv[2];
    brace_host_set_display(&d);
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror(argv[1]); return 2; }
    fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f);
    uint8_t *w = malloc((size_t)n);
    if (!w || fread(w, 1, (size_t)n, f) != (size_t)n) return 2;
    fclose(f);
    char err[512] = ""; int code = 0;
    int status = atharv_wasm_run(w, (size_t)n, argv[2], 0, 1, 2, 2 * 1024 * 1024, err, sizeof err, &code);
    fprintf(stderr, "\n@status %d %d %s\n", status, code, err);
    free(w);
    return 0;
}
