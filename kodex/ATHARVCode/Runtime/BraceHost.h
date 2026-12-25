/* Host side of the shared display/terminal bridge. Used by WAMR (C/C++), Python and Swift. */
#ifndef BRACE_HOST_SIDE_H
#define BRACE_HOST_SIDE_H
#include <stdbool.h>
#include <stdint.h>
typedef struct {
    void (*open)(void *ctx, int w, int h, const char *title);
    void (*frame)(void *ctx, const uint8_t *rgba, int w, int h);  /* copy before returning */
    void (*commands)(void *ctx, const char *json);                /* Python draw lists */
    void (*term_raw)(void *ctx, int raw);
    void *ctx;
} BraceDisplay;
/* type: 1 quit, 2 keydown, 3 keyup, 4 text, 5 mousedown, 6 mouseup, 7 motion, 8 fingerdown, 9 fingerup, 10 fingermotion */
void brace_host_set_display(const BraceDisplay *display);
void brace_host_reset_events(void);
void brace_host_push_event(int type, int code, int x, int y, int mod, const char *text);
int brace_host_next_event(int32_t ev[8]);
void brace_host_emit_commands(const char *json);
bool brace_host_register(void);
#endif
