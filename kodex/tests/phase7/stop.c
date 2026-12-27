// Stop button and repeated runs in one process, as in the app. usage: stop <dir> a.wasm ...
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include "WasmRunner.h"
static void *stopper(void *p) { sleep(1); atharv_wasm_request_stop(); return p; }
int main(int argc, char **argv) {
    alarm(40);   /* a program that ignores Stop fails the test instead of hanging it */
    for (int i = 2; i < argc; i++) {
        static uint8_t buf[8 << 20];
        FILE *f = fopen(argv[i], "rb");
        if (!f) return 1;
        size_t n = fread(buf, 1, sizeof buf, f);
        fclose(f);
        pthread_t t;
        pthread_create(&t, 0, stopper, 0);
        char err[512] = "";
        int code = 0, st = atharv_wasm_run(buf, n, argv[1], 0, 1, 2, 0, err, sizeof err, &code);
        pthread_join(t, 0);
        printf("run %d status=%d code=%d %s\n", i - 1, st, code, err);
        fflush(stdout);
    }
    return 0;
}
