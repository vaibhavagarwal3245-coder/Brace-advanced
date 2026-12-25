/* Brace SDL2 compatibility subset. This is NOT upstream SDL2: it is a software renderer that
   presents to the Brace display. Anything not declared here is unsupported and fails to compile. */
#ifndef BRACE_SDL_H
#define BRACE_SDL_H
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef uint8_t Uint8; typedef uint16_t Uint16; typedef uint32_t Uint32; typedef uint64_t Uint64;
typedef int16_t Sint16; typedef int32_t Sint32; typedef int64_t Sint64;
typedef enum { SDL_FALSE = 0, SDL_TRUE = 1 } SDL_bool;
typedef struct { Uint8 r, g, b, a; } SDL_Color;
typedef struct { int x, y; } SDL_Point;
typedef struct { int x, y, w, h; } SDL_Rect;
typedef struct { Uint32 format; int BytesPerPixel; } SDL_PixelFormat;
typedef struct { Uint32 flags; SDL_PixelFormat *format; int w, h, pitch; void *pixels; } SDL_Surface;
typedef struct SDL_Window SDL_Window;
typedef struct SDL_Renderer SDL_Renderer;
typedef struct SDL_Texture SDL_Texture;

#define SDL_INIT_TIMER 0x1u
#define SDL_INIT_VIDEO 0x20u
#define SDL_INIT_EVENTS 0x4000u
#define SDL_INIT_EVERYTHING 0xFFFFu
#define SDL_WINDOW_SHOWN 0x4u
#define SDL_WINDOW_FULLSCREEN 0x1u
#define SDL_WINDOW_FULLSCREEN_DESKTOP 0x1001u
#define SDL_WINDOW_RESIZABLE 0x20u
#define SDL_WINDOW_ALLOW_HIGHDPI 0x2000u
#define SDL_WINDOWPOS_CENTERED 0x2FFF0000
#define SDL_WINDOWPOS_UNDEFINED 0x1FFF0000
#define SDL_RENDERER_SOFTWARE 1u
#define SDL_RENDERER_ACCELERATED 2u
#define SDL_RENDERER_PRESENTVSYNC 4u
typedef enum { SDL_BLENDMODE_NONE = 0, SDL_BLENDMODE_BLEND = 1 } SDL_BlendMode;
#define SDL_HINT_RENDER_SCALE_QUALITY "SDL_RENDER_SCALE_QUALITY"

typedef Sint32 SDL_Keycode;
typedef struct { int scancode; SDL_Keycode sym; Uint16 mod; } SDL_Keysym;
#define SDLK_BACKSPACE 8
#define SDLK_TAB 9
#define SDLK_RETURN 13
#define SDLK_ESCAPE 27
#define SDLK_SPACE 32
#define SDLK_DELETE 127
#define SDLK_HASH '#'
#define SDLK_PERCENT '%'
#define SDLK_LEFTPAREN '('
#define SDLK_RIGHTPAREN ')'
#define SDLK_ASTERISK '*'
#define SDLK_PLUS '+'
#define SDLK_COMMA ','
#define SDLK_MINUS '-'
#define SDLK_PERIOD '.'
#define SDLK_SLASH '/'
#define SDLK_CARET '^'
#define SDLK_EQUALS '='
enum { SDLK_0 = '0', SDLK_1, SDLK_2, SDLK_3, SDLK_4, SDLK_5, SDLK_6, SDLK_7, SDLK_8, SDLK_9 };
enum { SDLK_a = 'a', SDLK_b, SDLK_c, SDLK_d, SDLK_e, SDLK_f, SDLK_g, SDLK_h, SDLK_i, SDLK_j, SDLK_k, SDLK_l, SDLK_m,
       SDLK_n, SDLK_o, SDLK_p, SDLK_q, SDLK_r, SDLK_s, SDLK_t, SDLK_u, SDLK_v, SDLK_w, SDLK_x, SDLK_y, SDLK_z };
#define SDLK_RIGHT 0x4000004F
#define SDLK_LEFT 0x40000050
#define SDLK_DOWN 0x40000051
#define SDLK_UP 0x40000052
#define SDLK_KP_DIVIDE 0x40000054
#define SDLK_KP_MULTIPLY 0x40000055
#define SDLK_KP_MINUS 0x40000056
#define SDLK_KP_PLUS 0x40000057
#define SDLK_KP_ENTER 0x40000058
#define SDLK_KP_1 0x40000059
#define SDLK_KP_2 0x4000005A
#define SDLK_KP_3 0x4000005B
#define SDLK_KP_4 0x4000005C
#define SDLK_KP_5 0x4000005D
#define SDLK_KP_6 0x4000005E
#define SDLK_KP_7 0x4000005F
#define SDLK_KP_8 0x40000060
#define SDLK_KP_9 0x40000061
#define SDLK_KP_0 0x40000062
#define SDLK_KP_PERIOD 0x40000063
#define KMOD_SHIFT 0x0003
#define KMOD_CTRL 0x00C0
#define KMOD_ALT 0x0300

enum { SDL_QUIT = 0x100, SDL_WINDOWEVENT = 0x200, SDL_KEYDOWN = 0x300, SDL_KEYUP, SDL_TEXTEDITING, SDL_TEXTINPUT,
       SDL_MOUSEMOTION = 0x400, SDL_MOUSEBUTTONDOWN, SDL_MOUSEBUTTONUP, SDL_MOUSEWHEEL,
       SDL_FINGERDOWN = 0x700, SDL_FINGERUP, SDL_FINGERMOTION };
#define SDL_BUTTON_LEFT 1
#define SDL_BUTTON_MIDDLE 2
#define SDL_BUTTON_RIGHT 3
#define SDL_BUTTON(x) (1u << ((x) - 1))
#define SDL_PRESSED 1
#define SDL_RELEASED 0
#define SDL_TOUCH_MOUSEID ((Uint32)-1)
typedef struct { Uint32 type, timestamp; Uint8 state, repeat; SDL_Keysym keysym; } SDL_KeyboardEvent;
typedef struct { Uint32 type, timestamp; char text[32]; } SDL_TextInputEvent;
typedef struct { Uint32 type, timestamp, which; Uint32 state; Sint32 x, y, xrel, yrel; } SDL_MouseMotionEvent;
typedef struct { Uint32 type, timestamp, which; Uint8 button, state, clicks; Sint32 x, y; } SDL_MouseButtonEvent;
typedef struct { Uint32 type, timestamp; Sint64 touchId, fingerId; float x, y, dx, dy, pressure; } SDL_TouchFingerEvent;
typedef struct { Uint32 type, timestamp; Uint8 event; Sint32 data1, data2; } SDL_WindowEvent;
typedef union { Uint32 type; SDL_KeyboardEvent key; SDL_TextInputEvent text; SDL_MouseMotionEvent motion;
                SDL_MouseButtonEvent button; SDL_TouchFingerEvent tfinger; SDL_WindowEvent window; Uint8 padding[64]; } SDL_Event;

int SDL_Init(Uint32 flags);
void SDL_Quit(void);
const char *SDL_GetError(void);
void SDL_Log(const char *fmt, ...);
SDL_bool SDL_SetHint(const char *name, const char *value);
SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags);
void SDL_DestroyWindow(SDL_Window *w);
void SDL_GetWindowSize(SDL_Window *w, int *wp, int *hp);
void SDL_SetWindowTitle(SDL_Window *w, const char *title);
SDL_Renderer *SDL_CreateRenderer(SDL_Window *w, int index, Uint32 flags);
void SDL_DestroyRenderer(SDL_Renderer *r);
int SDL_GetRendererOutputSize(SDL_Renderer *r, int *w, int *h);
int SDL_SetRenderDrawColor(SDL_Renderer *r, Uint8 red, Uint8 g, Uint8 b, Uint8 a);
int SDL_SetRenderDrawBlendMode(SDL_Renderer *r, SDL_BlendMode m);
int SDL_RenderClear(SDL_Renderer *r);
int SDL_RenderDrawPoint(SDL_Renderer *r, int x, int y);
int SDL_RenderDrawLine(SDL_Renderer *r, int x1, int y1, int x2, int y2);
int SDL_RenderDrawRect(SDL_Renderer *r, const SDL_Rect *rect);
int SDL_RenderFillRect(SDL_Renderer *r, const SDL_Rect *rect);
int SDL_RenderCopy(SDL_Renderer *r, SDL_Texture *t, const SDL_Rect *src, const SDL_Rect *dst);
void SDL_RenderPresent(SDL_Renderer *r);
SDL_Surface *SDL_CreateRGBSurfaceWithFormat(Uint32 flags, int w, int h, int depth, Uint32 format);
void SDL_FreeSurface(SDL_Surface *s);
Uint32 SDL_MapRGB(const SDL_PixelFormat *f, Uint8 r, Uint8 g, Uint8 b);
Uint32 SDL_MapRGBA(const SDL_PixelFormat *f, Uint8 r, Uint8 g, Uint8 b, Uint8 a);
int SDL_FillRect(SDL_Surface *s, const SDL_Rect *rect, Uint32 color);
SDL_Texture *SDL_CreateTextureFromSurface(SDL_Renderer *r, SDL_Surface *s);
int SDL_QueryTexture(SDL_Texture *t, Uint32 *format, int *access, int *w, int *h);
int SDL_SetTextureBlendMode(SDL_Texture *t, SDL_BlendMode m);
void SDL_DestroyTexture(SDL_Texture *t);
int SDL_PollEvent(SDL_Event *e);
int SDL_WaitEvent(SDL_Event *e);
int SDL_WaitEventTimeout(SDL_Event *e, int ms);
Uint32 SDL_GetMouseState(int *x, int *y);
void SDL_StartTextInput(void);
void SDL_StopTextInput(void);
Uint32 SDL_GetTicks(void);
Uint64 SDL_GetTicks64(void);
void SDL_Delay(Uint32 ms);
static inline SDL_bool SDL_PointInRect(const SDL_Point *p, const SDL_Rect *r) {
    return (p->x >= r->x && p->x < r->x + r->w && p->y >= r->y && p->y < r->y + r->h) ? SDL_TRUE : SDL_FALSE;
}
#ifdef __cplusplus
}
#endif
#endif
