// Brace's own SDL2 + SDL2_ttf test (a stand-in; NOT the user's calci.cpp).
#include <SDL2/SDL.h>
#include <SDL2/SDL_ttf.h>
#include <iostream>
#include <string>
static int value(const std::string& s) { auto p = s.find('+'); return p == std::string::npos ? std::atoi(s.c_str()) : std::atoi(s.c_str()) + std::atoi(s.c_str() + p + 1); }
int main(int, char**) {
    if (SDL_Init(SDL_INIT_VIDEO) || TTF_Init()) return 1;
    SDL_Window* win = SDL_CreateWindow("Calc", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 360, 480, SDL_WINDOW_SHOWN);
    SDL_Renderer* ren = SDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED);
    TTF_Font* font = TTF_OpenFont("DejaVuSans.ttf", 32);
    if (!font) { std::cout << SDL_GetError() << "\n"; return 2; }
    const char* labels = "123+456=";
    std::string expr; bool run = true, dirty = true; int frames = 0; Uint32 start = SDL_GetTicks();
    auto press = [&](char c) { if (c == '=') expr = std::to_string(value(expr)); else expr += c; dirty = true; std::cout << "expr=" << expr << std::endl; };
    auto text = [&](const std::string& s, int x, int y) {
        if (s.empty()) return;
        SDL_Surface* su = TTF_RenderText_Blended(font, s.c_str(), SDL_Color{255, 255, 255, 255});
        SDL_Texture* tx = SDL_CreateTextureFromSurface(ren, su);
        SDL_Rect d{x, y, su->w, su->h};
        SDL_RenderCopy(ren, tx, nullptr, &d); SDL_DestroyTexture(tx); SDL_FreeSurface(su);
    };
    while (run) {
        SDL_Event e;
        while (SDL_PollEvent(&e)) {
            if (e.type == SDL_QUIT || (e.type == SDL_KEYDOWN && e.key.keysym.sym == SDLK_ESCAPE)) run = false;
            else if (e.type == SDL_TEXTINPUT) press(e.text.text[0]);
            else if (e.type == SDL_MOUSEBUTTONDOWN && e.button.x >= 20 && e.button.y >= 140) {
                int c = (e.button.x - 20) / 80, r = (e.button.y - 140) / 80;
                if (c < 4 && r < 2) press(labels[r * 4 + c]);
            }
        }
        if (dirty) {
            SDL_SetRenderDrawColor(ren, 24, 24, 34, 255); SDL_RenderClear(ren);
            text(expr, 20, 50);
            for (int i = 0; i < 8; i++) {
                SDL_Rect b{20 + (i % 4) * 80, 140 + (i / 4) * 80, 72, 72};
                SDL_SetRenderDrawColor(ren, 80, 70, 150, 255); SDL_RenderFillRect(ren, &b);
                text(std::string(1, labels[i]), b.x + 26, b.y + 16);
            }
            SDL_RenderPresent(ren); dirty = false; frames++;
        }
        SDL_Delay(10);
        if (SDL_GetTicks() - start > 20000) return 3;
    }
    TTF_CloseFont(font); SDL_DestroyRenderer(ren); SDL_DestroyWindow(win); TTF_Quit(); SDL_Quit();
    std::cout << "clean exit frames=" << (frames > 0) << std::endl;
}
