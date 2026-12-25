/* Brace SDL2 subset implementation. Valid as both C and C++. */
#include <SDL2/SDL.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "brace_host.h"
#ifdef __cplusplus
extern "C" {
#endif
struct SDL_Window { int w, h; };
struct SDL_Renderer { int w, h; Uint32 *px; SDL_Color color; SDL_BlendMode blend; };
struct SDL_Texture { int w, h; Uint32 *px; SDL_BlendMode blend; };
static char brace_err[256];
static int brace_w = 640, brace_h = 480, brace_mx, brace_my;
static Uint32 brace_buttons;
static SDL_Event brace_pending; static int brace_has_pending;
static SDL_PixelFormat brace_format = { 0, 4 };
void brace_sdl_error(const char *m) { snprintf(brace_err, sizeof brace_err, "%s", m); }
const char *SDL_GetError(void) { return brace_err; }
void SDL_Log(const char *f, ...) { va_list a; va_start(a, f); vfprintf(stderr, f, a); va_end(a); fputc('\n', stderr); }
SDL_bool SDL_SetHint(const char *n, const char *v) { (void)n; (void)v; return SDL_FALSE; }
int SDL_Init(Uint32 flags) { (void)flags; return 0; }
void SDL_Quit(void) {}
Uint64 SDL_GetTicks64(void) {
    static Uint64 start; struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    Uint64 now = (Uint64)t.tv_sec * 1000 + (Uint64)t.tv_nsec / 1000000;
    if (!start) start = now;
    return now - start;
}
Uint32 SDL_GetTicks(void) { return (Uint32)SDL_GetTicks64(); }
void SDL_Delay(Uint32 ms) { struct timespec t = { (time_t)(ms / 1000), (long)(ms % 1000) * 1000000L }; nanosleep(&t, NULL); }

SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags) {
    (void)x; (void)y; (void)flags;
    SDL_Window *win = (SDL_Window *)malloc(sizeof *win);
    if (!win) return NULL;
    win->w = w > 0 && w <= 2048 ? w : 640; win->h = h > 0 && h <= 2048 ? h : 480;
    brace_w = win->w; brace_h = win->h;
    brace_gfx_open(win->w, win->h, title ? title : "");
    return win;
}
void SDL_DestroyWindow(SDL_Window *w) { free(w); }
void SDL_GetWindowSize(SDL_Window *w, int *wp, int *hp) { if (wp) *wp = w->w; if (hp) *hp = w->h; }
void SDL_SetWindowTitle(SDL_Window *w, const char *t) { brace_gfx_open(w->w, w->h, t ? t : ""); }
SDL_Renderer *SDL_CreateRenderer(SDL_Window *w, int i, Uint32 f) {
    (void)i; (void)f;
    if (!w) { brace_sdl_error("no window"); return NULL; }
    SDL_Renderer *r = (SDL_Renderer *)calloc(1, sizeof *r);
    if (r) { r->w = w->w; r->h = w->h; r->px = (Uint32 *)calloc((size_t)r->w * r->h, 4); }
    if (!r || !r->px) { free(r); brace_sdl_error("out of memory"); return NULL; }
    r->color.a = 255;
    return r;
}
void SDL_DestroyRenderer(SDL_Renderer *r) { if (r) { free(r->px); free(r); } }
int SDL_GetRendererOutputSize(SDL_Renderer *r, int *w, int *h) { if (w) *w = r->w; if (h) *h = r->h; return 0; }
int SDL_SetRenderDrawColor(SDL_Renderer *r, Uint8 a, Uint8 b, Uint8 c, Uint8 d) { r->color.r = a; r->color.g = b; r->color.b = c; r->color.a = d; return 0; }
int SDL_SetRenderDrawBlendMode(SDL_Renderer *r, SDL_BlendMode m) { r->blend = m; return 0; }

/* Pixels are stored as bytes R,G,B,A (little-endian 0xAABBGGRR). */
static inline Uint32 brace_pack(Uint8 r, Uint8 g, Uint8 b, Uint8 a) { return (Uint32)r | (Uint32)g << 8 | (Uint32)b << 16 | (Uint32)a << 24; }
static inline void brace_blend(Uint32 *d, Uint32 s) {
    Uint32 a = s >> 24;
    if (a == 255) { *d = s; return; }
    if (!a) return;
    Uint32 o = *d, ia = 255 - a;
    *d = brace_pack((Uint8)(((s & 255) * a + (o & 255) * ia) / 255), (Uint8)((((s >> 8) & 255) * a + ((o >> 8) & 255) * ia) / 255),
                    (Uint8)((((s >> 16) & 255) * a + ((o >> 16) & 255) * ia) / 255), 255);
}
static int brace_clip(const SDL_Rect *in, int w, int h, int *x0, int *y0, int *x1, int *y1) {
    *x0 = in ? in->x : 0; *y0 = in ? in->y : 0; *x1 = in ? in->x + in->w : w; *y1 = in ? in->y + in->h : h;
    if (*x0 < 0) *x0 = 0;
    if (*y0 < 0) *y0 = 0;
    if (*x1 > w) *x1 = w;
    if (*y1 > h) *y1 = h;
    return *x0 < *x1 && *y0 < *y1;
}
int SDL_RenderClear(SDL_Renderer *r) {
    Uint32 c = brace_pack(r->color.r, r->color.g, r->color.b, 255);
    for (size_t i = 0, n = (size_t)r->w * r->h; i < n; i++) r->px[i] = c;
    return 0;
}
int SDL_RenderFillRect(SDL_Renderer *r, const SDL_Rect *rect) {
    int x0, y0, x1, y1; if (!brace_clip(rect, r->w, r->h, &x0, &y0, &x1, &y1)) return 0;
    Uint32 c = brace_pack(r->color.r, r->color.g, r->color.b, r->blend == SDL_BLENDMODE_BLEND ? r->color.a : 255);
    int solid = (c >> 24) == 255;
    for (int y = y0; y < y1; y++) { Uint32 *p = r->px + (size_t)y * r->w;
        if (solid) for (int x = x0; x < x1; x++) p[x] = c; else for (int x = x0; x < x1; x++) brace_blend(p + x, c); }
    return 0;
}
int SDL_RenderDrawPoint(SDL_Renderer *r, int x, int y) { SDL_Rect p = { x, y, 1, 1 }; return SDL_RenderFillRect(r, &p); }
int SDL_RenderDrawLine(SDL_Renderer *r, int x, int y, int x2, int y2) {
    int dx = abs(x2 - x), sx = x < x2 ? 1 : -1, dy = -abs(y2 - y), sy = y < y2 ? 1 : -1, e = dx + dy;
    for (;;) { SDL_RenderDrawPoint(r, x, y); if (x == x2 && y == y2) break;
        int e2 = 2 * e; if (e2 >= dy) { e += dy; x += sx; } if (e2 <= dx) { e += dx; y += sy; } }
    return 0;
}
int SDL_RenderDrawRect(SDL_Renderer *r, const SDL_Rect *in) {
    SDL_Rect a = { 0, 0, r->w, r->h }; if (in) a = *in;
    if (a.w <= 0 || a.h <= 0) return 0;
    SDL_Rect t = { a.x, a.y, a.w, 1 }, b = { a.x, a.y + a.h - 1, a.w, 1 }, l = { a.x, a.y + 1, 1, a.h - 2 }, rr = { a.x + a.w - 1, a.y + 1, 1, a.h - 2 };
    SDL_RenderFillRect(r, &t); if (a.h > 1) SDL_RenderFillRect(r, &b);
    if (a.h > 2) { SDL_RenderFillRect(r, &l); if (a.w > 1) SDL_RenderFillRect(r, &rr); }
    return 0;
}
int SDL_RenderCopy(SDL_Renderer *r, SDL_Texture *t, const SDL_Rect *src, const SDL_Rect *dst) {
    if (!t) { brace_sdl_error("no texture"); return -1; }
    SDL_Rect s = { 0, 0, t->w, t->h }, d = { 0, 0, r->w, r->h };
    if (src) s = *src;
    if (dst) d = *dst;
    int x0, y0, x1, y1; if (s.w <= 0 || s.h <= 0 || !brace_clip(&d, r->w, r->h, &x0, &y0, &x1, &y1)) return 0;
    for (int y = y0; y < y1; y++) {
        int ty = s.y + (int)((long long)(y - d.y) * s.h / d.h); if (ty < 0 || ty >= t->h) continue;
        for (int x = x0; x < x1; x++) {
            int tx = s.x + (int)((long long)(x - d.x) * s.w / d.w); if (tx < 0 || tx >= t->w) continue;
            Uint32 c = t->px[(size_t)ty * t->w + tx];
            if (t->blend == SDL_BLENDMODE_BLEND) brace_blend(r->px + (size_t)y * r->w + x, c); else r->px[(size_t)y * r->w + x] = c;
        }
    }
    return 0;
}
void SDL_RenderPresent(SDL_Renderer *r) { brace_gfx_present(r->px, r->w, r->h); }
SDL_Surface *SDL_CreateRGBSurfaceWithFormat(Uint32 flags, int w, int h, int depth, Uint32 format) {
    (void)flags; (void)depth; (void)format;
    if (w < 0 || h < 0 || w > 8192 || h > 8192) { brace_sdl_error("bad surface size"); return NULL; }
    SDL_Surface *s = (SDL_Surface *)calloc(1, sizeof *s);
    if (!s) return NULL;
    s->w = w; s->h = h; s->pitch = w * 4; s->format = &brace_format;
    s->pixels = calloc((size_t)(w ? w : 1) * (h ? h : 1), 4);
    if (!s->pixels) { free(s); return NULL; }
    return s;
}
void SDL_FreeSurface(SDL_Surface *s) { if (s) { free(s->pixels); free(s); } }
Uint32 SDL_MapRGB(const SDL_PixelFormat *f, Uint8 r, Uint8 g, Uint8 b) { (void)f; return brace_pack(r, g, b, 255); }
Uint32 SDL_MapRGBA(const SDL_PixelFormat *f, Uint8 r, Uint8 g, Uint8 b, Uint8 a) { (void)f; return brace_pack(r, g, b, a); }
int SDL_FillRect(SDL_Surface *s, const SDL_Rect *rect, Uint32 c) {
    int x0, y0, x1, y1; if (!s || !brace_clip(rect, s->w, s->h, &x0, &y0, &x1, &y1)) return s ? 0 : -1;
    for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) ((Uint32 *)s->pixels)[(size_t)y * s->w + x] = c;
    return 0;
}
SDL_Texture *SDL_CreateTextureFromSurface(SDL_Renderer *r, SDL_Surface *s) {
    (void)r; if (!s) { brace_sdl_error("no surface"); return NULL; }
    SDL_Texture *t = (SDL_Texture *)malloc(sizeof *t);
    size_t n = (size_t)s->w * s->h * 4;
    if (t) t->px = (Uint32 *)malloc(n ? n : 4);
    if (!t || !t->px) { free(t); brace_sdl_error("out of memory"); return NULL; }
    memcpy(t->px, s->pixels, n); t->w = s->w; t->h = s->h; t->blend = SDL_BLENDMODE_BLEND;
    return t;
}
int SDL_QueryTexture(SDL_Texture *t, Uint32 *f, int *a, int *w, int *h) {
    if (!t) return -1;
    if (f) *f = 0;
    if (a) *a = 0;
    if (w) *w = t->w;
    if (h) *h = t->h;
    return 0;
}
int SDL_SetTextureBlendMode(SDL_Texture *t, SDL_BlendMode m) { t->blend = m; return 0; }
void SDL_DestroyTexture(SDL_Texture *t) { if (t) { free(t->px); free(t); } }

static int brace_translate(const int *v, SDL_Event *e) {
    memset(e, 0, sizeof *e);
    Uint32 now = SDL_GetTicks();
    switch (v[0]) {
    case 1: e->type = SDL_QUIT; break;
    case 2: case 3: e->type = v[0] == 2 ? SDL_KEYDOWN : SDL_KEYUP; e->key.state = v[0] == 2; e->key.keysym.sym = v[1]; e->key.keysym.mod = (Uint16)v[4]; break;
    case 4: e->type = SDL_TEXTINPUT; memcpy(e->text.text, v + 5, 12); break;
    case 5: case 6: e->type = v[0] == 5 ? SDL_MOUSEBUTTONDOWN : SDL_MOUSEBUTTONUP; e->button.button = (Uint8)v[1]; e->button.state = v[0] == 5; e->button.clicks = 1;
        e->button.x = brace_mx = v[2]; e->button.y = brace_my = v[3];
        if (v[0] == 5) brace_buttons |= SDL_BUTTON(v[1]); else brace_buttons &= ~SDL_BUTTON(v[1]); break;
    case 7: e->type = SDL_MOUSEMOTION; e->motion.state = brace_buttons; e->motion.xrel = v[2] - brace_mx; e->motion.yrel = v[3] - brace_my;
        e->motion.x = brace_mx = v[2]; e->motion.y = brace_my = v[3]; break;
    case 8: case 9: case 10: e->type = v[0] == 8 ? SDL_FINGERDOWN : v[0] == 9 ? SDL_FINGERUP : SDL_FINGERMOTION;
        e->tfinger.fingerId = v[1]; e->tfinger.x = (float)v[2] / brace_w; e->tfinger.y = (float)v[3] / brace_h; e->tfinger.pressure = 1; break;
    default: return 0;
    }
    e->key.timestamp = now;
    return 1;
}
int SDL_PollEvent(SDL_Event *out) {
    if (!brace_has_pending) { int v[8]; if (!brace_poll_event(v) || !brace_translate(v, &brace_pending)) return 0; brace_has_pending = 1; }
    if (out) { *out = brace_pending; brace_has_pending = 0; }
    return 1;
}
int SDL_WaitEventTimeout(SDL_Event *e, int ms) {
    Uint64 end = SDL_GetTicks64() + (ms > 0 ? (Uint64)ms : 0);
    for (;;) { if (SDL_PollEvent(e)) return 1; if (ms >= 0 && SDL_GetTicks64() >= end) return 0; SDL_Delay(8); }
}
int SDL_WaitEvent(SDL_Event *e) { return SDL_WaitEventTimeout(e, -1); }
Uint32 SDL_GetMouseState(int *x, int *y) { if (x) *x = brace_mx; if (y) *y = brace_my; return brace_buttons; }
void SDL_StartTextInput(void) {}
void SDL_StopTextInput(void) {}
#ifdef __cplusplus
}
#endif
