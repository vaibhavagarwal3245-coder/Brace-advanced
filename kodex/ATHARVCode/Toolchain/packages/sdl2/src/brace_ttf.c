/* SDL2_ttf subset on stb_truetype (real TrueType rasterisation). Valid as C and C++. */
#include <SDL2/SDL_ttf.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb_truetype.h"
#ifdef __cplusplus
extern "C" {
#endif
void brace_sdl_error(const char *m);
struct TTF_Font { unsigned char *data; stbtt_fontinfo info; float scale; int ascent, height; };
int TTF_Init(void) { return 0; }
void TTF_Quit(void) {}
TTF_Font *TTF_OpenFont(const char *path, int size) {
    FILE *f = fopen(path, "rb");
    if (!f && errno == ENOENT && (f = fopen("DejaVuSans.ttf", "rb")))
        fprintf(stderr, "note: font \"%s\" not found, using DejaVuSans.ttf\n", path);
    if (!f) { brace_sdl_error("font file not found (put a .ttf file in the project folder)"); return NULL; }
    fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f);
    TTF_Font *font = (TTF_Font *)calloc(1, sizeof *font);
    if (font && n > 0) font->data = (unsigned char *)malloc((size_t)n);
    int ok = font && font->data && fread(font->data, 1, (size_t)n, f) == (size_t)n;
    fclose(f);
    if (ok) { int off = stbtt_GetFontOffsetForIndex(font->data, 0); ok = off >= 0 && stbtt_InitFont(&font->info, font->data, off); }
    if (!ok) { brace_sdl_error("could not parse font"); if (font) { free(font->data); free(font); } return NULL; }
    int a, d, g; stbtt_GetFontVMetrics(&font->info, &a, &d, &g);
    font->scale = stbtt_ScaleForMappingEmToPixels(&font->info, (float)size);
    font->ascent = (int)(a * font->scale + 0.999f);
    font->height = font->ascent + (int)(-d * font->scale + 0.999f);
    return font;
}
void TTF_CloseFont(TTF_Font *f) { if (f) { free(f->data); free(f); } }
int TTF_FontHeight(const TTF_Font *f) { return f->height; }
static int brace_utf8(const unsigned char **s) {
    const unsigned char *p = *s; int c = *p++, n = 0;
    if (c >= 0xF0) { c &= 7; n = 3; } else if (c >= 0xE0) { c &= 15; n = 2; } else if (c >= 0xC0) { c &= 31; n = 1; }
    while (n-- && (*p & 0xC0) == 0x80) c = c << 6 | (*p++ & 63);
    *s = p; return c;
}
int TTF_SizeUTF8(TTF_Font *f, const char *text, int *w, int *h) {
    if (!f || !text) return -1;
    const unsigned char *s = (const unsigned char *)text; float x = 0; int prev = 0;
    while (*s) { int c = brace_utf8(&s), adv, lsb; stbtt_GetCodepointHMetrics(&f->info, c, &adv, &lsb);
        if (prev) x += stbtt_GetCodepointKernAdvance(&f->info, prev, c) * f->scale;
        x += adv * f->scale; prev = c; }
    if (w) *w = (int)(x + 0.999f);
    if (h) *h = f->height;
    return 0;
}
int TTF_SizeText(TTF_Font *f, const char *t, int *w, int *h) { return TTF_SizeUTF8(f, t, w, h); }
static SDL_Surface *brace_text(TTF_Font *f, const char *text, SDL_Color fg, const SDL_Color *bg, int solid) {
    int w, h; if (TTF_SizeUTF8(f, text, &w, &h) || !w) { brace_sdl_error("Text has zero width"); return NULL; }
    SDL_Surface *out = SDL_CreateRGBSurfaceWithFormat(0, w, h, 32, 0);
    if (!out) return NULL;
    Uint32 *px = (Uint32 *)out->pixels;
    Uint32 rgb = (Uint32)fg.r | (Uint32)fg.g << 8 | (Uint32)fg.b << 16;
    if (bg) SDL_FillRect(out, NULL, SDL_MapRGB(out->format, bg->r, bg->g, bg->b));
    const unsigned char *s = (const unsigned char *)text; float pen = 0; int prev = 0;
    while (*s) {
        int c = brace_utf8(&s), adv, lsb, gw, gh, xo, yo;
        if (prev) pen += stbtt_GetCodepointKernAdvance(&f->info, prev, c) * f->scale;
        stbtt_GetCodepointHMetrics(&f->info, c, &adv, &lsb);
        unsigned char *g = stbtt_GetCodepointBitmap(&f->info, f->scale, f->scale, c, &gw, &gh, &xo, &yo);
        for (int y = 0; g && y < gh; y++) for (int x = 0; x < gw; x++) {
            int dx = (int)(pen + 0.5f) + xo + x, dy = f->ascent + yo + y, a = g[y * gw + x];
            if (solid) a = a >= 128 ? 255 : 0;
            if (!a || dx < 0 || dy < 0 || dx >= w || dy >= h) continue;
            Uint32 *d = px + (size_t)dy * w + dx;
            if (bg) { Uint32 m = 0xFF000000u; for (int k = 0; k < 24; k += 8) m |= (((rgb >> k & 255) * a + (*d >> k & 255) * (255 - a)) / 255) << k; *d = m; }
            else if ((int)(*d >> 24) < a) *d = rgb | (Uint32)(a * fg.a / (fg.a ? fg.a : 255)) << 24;
        }
        if (g) stbtt_FreeBitmap(g, NULL);
        pen += adv * f->scale; prev = c;
    }
    return out;
}
SDL_Surface *TTF_RenderUTF8_Blended(TTF_Font *f, const char *t, SDL_Color c) { return brace_text(f, t, c, NULL, 0); }
SDL_Surface *TTF_RenderUTF8_Solid(TTF_Font *f, const char *t, SDL_Color c) { return brace_text(f, t, c, NULL, 1); }
SDL_Surface *TTF_RenderUTF8_Shaded(TTF_Font *f, const char *t, SDL_Color c, SDL_Color b) { return brace_text(f, t, c, &b, 0); }
SDL_Surface *TTF_RenderText_Blended(TTF_Font *f, const char *t, SDL_Color c) { return brace_text(f, t, c, NULL, 0); }
SDL_Surface *TTF_RenderText_Solid(TTF_Font *f, const char *t, SDL_Color c) { return brace_text(f, t, c, NULL, 1); }
SDL_Surface *TTF_RenderText_Shaded(TTF_Font *f, const char *t, SDL_Color c, SDL_Color b) { return brace_text(f, t, c, &b, 0); }
#ifdef __cplusplus
}
#endif
