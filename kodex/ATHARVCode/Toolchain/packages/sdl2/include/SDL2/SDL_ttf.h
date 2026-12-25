#ifndef BRACE_SDL_TTF_H
#define BRACE_SDL_TTF_H
#include "SDL.h"
#ifdef __cplusplus
extern "C" {
#endif
typedef struct TTF_Font TTF_Font;
int TTF_Init(void);
void TTF_Quit(void);
TTF_Font *TTF_OpenFont(const char *path, int ptsize);
void TTF_CloseFont(TTF_Font *f);
int TTF_FontHeight(const TTF_Font *f);
int TTF_SizeText(TTF_Font *f, const char *text, int *w, int *h);
int TTF_SizeUTF8(TTF_Font *f, const char *text, int *w, int *h);
SDL_Surface *TTF_RenderText_Blended(TTF_Font *f, const char *text, SDL_Color fg);
SDL_Surface *TTF_RenderText_Solid(TTF_Font *f, const char *text, SDL_Color fg);
SDL_Surface *TTF_RenderText_Shaded(TTF_Font *f, const char *text, SDL_Color fg, SDL_Color bg);
SDL_Surface *TTF_RenderUTF8_Blended(TTF_Font *f, const char *text, SDL_Color fg);
SDL_Surface *TTF_RenderUTF8_Solid(TTF_Font *f, const char *text, SDL_Color fg);
SDL_Surface *TTF_RenderUTF8_Shaded(TTF_Font *f, const char *text, SDL_Color fg, SDL_Color bg);
#define TTF_GetError SDL_GetError
#ifdef __cplusplus
}
#endif
#endif
