// Event queue and display callbacks shared by the C/C++ and Python runtimes (no WAMR dependency).
#include "BraceHost.h"
#include <pthread.h>
#include <string.h>

#define QUEUE 256
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static int32_t queue[QUEUE][8];
static int head, count;
BraceDisplay brace_display;

void brace_host_set_display(const BraceDisplay *d) { if (d) brace_display = *d; else memset(&brace_display, 0, sizeof brace_display); }
void brace_host_reset_events(void) { pthread_mutex_lock(&lock); head = count = 0; pthread_mutex_unlock(&lock); }
void brace_host_push_event(int type, int code, int x, int y, int mod, const char *text) {
    int32_t e[8] = { type, code, x, y, mod, 0, 0, 0 };
    if (text) { size_t n = strlen(text); if (n > 11) n = 11; memcpy(&e[5], text, n); }
    pthread_mutex_lock(&lock);
    if (count == QUEUE) { head = (head + 1) % QUEUE; count--; }   /* drop the oldest */
    memcpy(queue[(head + count) % QUEUE], e, sizeof e); count++;
    pthread_mutex_unlock(&lock);
}
int brace_host_next_event(int32_t ev[8]) {
    pthread_mutex_lock(&lock);
    int got = count > 0;
    if (got) { memcpy(ev, queue[head], sizeof queue[0]); head = (head + 1) % QUEUE; count--; }
    pthread_mutex_unlock(&lock);
    return got;
}
void brace_host_emit_commands(const char *json) { if (brace_display.commands && json) brace_display.commands(brace_display.ctx, json); }

