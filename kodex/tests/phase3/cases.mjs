// Phase 3 cases. `out` = exact stdout of a successful run; `fail` = stage and patterns of an expected failure.
const main = (body, head = '') => `#include <cstdio>\n${head}\nint main(){${body}}\n`;
const sdlMain = `#include <SDL.h>
#include <cstdio>
#include "renderer.h"
int main(int, char **) {
  if (SDL_Init(SDL_INIT_VIDEO) != 0) return 1;
  SDL_Window *w = SDL_CreateWindow("p3", 0, 0, 64, 48, SDL_WINDOW_SHOWN);
  SDL_Renderer *r = SDL_CreateRenderer(w, -1, SDL_RENDERER_SOFTWARE);
  draw(r); SDL_RenderPresent(r); std::printf("drawn %d", clamp_c(99));
  SDL_Quit(); return 0;
}`;
/// The layout from the Phase 3 brief.
export const exampleProject = {
  'main.cpp': '#include <cstdio>\n#include "helper.h"\n#include "math_utils.h"\n#include "player.h"\nint main(){std::printf("%d %d %d %d %d", help(), square(4), player(), world(), render()+camera());}',
  'helper.cpp': '#include "helper.h"\nint help(){return 1;}',
  'include/helper.h': '#pragma once\nint help();',
  'include/math_utils.h': '#pragma once\nint square(int);',
  'include/player.h': '#pragma once\nint player(); int world(); int render(); int camera();',
  'src/player.cpp': '#include "player.h"\nint player(){return 2;}',
  'src/world.cpp': '#include "player.h"\nint world(){return 3;}',
  'src/math_utils.cpp': '#include "math_utils.h"\nint square(int x){return x*x;}',
  'src/graphics/renderer.cpp': '#include "player.h"\nint render(){return 4;}',
  'src/graphics/camera.cpp': '#include "player.h"\nint camera(){return 5;}',
  'assets/readme.txt': 'int main(){}',
};

export const cases = [
  { name: '01-single-file', files: { 'main.cpp': main('std::printf("one");') }, out: 'one', sources: 1 },
  { name: '02-two-root-files', files: { 'main.cpp': main('std::printf("%d",f());', 'int f();'), 'f.cpp': 'int f(){return 2;}' }, out: '2', sources: 2 },
  { name: '03-three-nested-directories', files: { 'main.cpp': main('std::printf("%d%d%d",a(),b(),c());', 'int a();int b();int c();'),
    'x/a.cc': 'int a(){return 1;}', 'y/z/b.cxx': 'int b(){return 2;}', 'q/c.cpp': 'int c(){return 3;}' }, out: '123', sources: 4 },
  { name: '04-nested-headers', files: { 'main.cpp': '#include <cstdio>\n#include "core/api.hpp"\n#include <lib/deep.h>\n#include "widget.h"\nint main(){std::printf("%d %d %d",api(),DEEP,widget());}',
    'include/core/api.hpp': '#pragma once\n#include "detail/impl.inl"\nint api();', 'include/core/detail/impl.inl': '// inline bits', 'include/lib/deep.h': '#define DEEP 7',
    'ui/widgets/widget.h': 'int widget();', 'ui/widgets/widget.cpp': '#include "widget.h"\n#include "../../include/core/api.hpp"\nint widget(){return api()+1;}', 'core.cpp': '#include "core/api.hpp"\nint api(){return 5;}' }, out: '5 7 6', sources: 3 },
  { name: '05-mixed-cpp-entry', files: { 'main.cpp': main('std::printf("%d %d",c_add(2,3),cpp());', 'extern "C" {\n#include "c/add.h"\n}\nint cpp();'),
    'c/add.h': 'int c_add(int,int);', 'c/add.c': '#include "add.h"\n// valid C, invalid C++\nint c_add(int a,int b){int new = a; int class = b; void *p = 0; int *q = p; (void)q; return new+class;}\n_Static_assert(__STDC_VERSION__ == 201710L, "gnu17");', 'cpp.cpp': 'static_assert(__cplusplus == 202002L, "20"); int cpp(){return 9;}' }, out: '5 9', sources: 3 },
  { name: '05b-mixed-c-entry', files: { 'main.c': '#include <stdio.h>\nint from_cpp(void);\nint main(void){printf("%d",from_cpp());return 0;}',
    'src/bridge.cpp': '#include <vector>\n#include <numeric>\nextern "C" int from_cpp(void){std::vector<int> v{1,2,3};return std::accumulate(v.begin(),v.end(),0);}' }, out: '6', sources: 2 },
  { name: '06-multiple-entry-points', files: { 'main.cpp': main(''), 'src/tool.cpp': 'int main(){return 0;}' }, fail: ['project', /Multiple entry points.*main\.cpp and src\/tool\.cpp/] },
  { name: '06b-sibling-program-left-out', files: { 'main.cpp': main('std::printf("m");'), 'other.cpp': 'int main(){}' }, out: 'm', note: /Left out other\.cpp/ },
  { name: '06c-separate-program-folder', files: { 'main.cpp': main('std::printf("m");'), 'game2/main.cpp': 'int main(){}', 'game2/src/broken.cpp': 'not C++' }, out: 'm', note: /Left out game2\// },
  { name: '06d-entry-without-main', entry: 'f.cpp', files: { 'f.cpp': 'int f(){return 1;}', 'main.cpp': 'int main(){}', 'b.cpp': 'int main(){}' }, fail: ['project', /f\.cpp has no main\(\)\. Multiple entry points were found: b\.cpp, main\.cpp/] },
  { name: '06e-macro-generated-main-still-builds', entry: 't.cpp', files: { 't.cpp': '#include <cstdio>\n#define TEST_MAIN() int main(){std::printf("t");}\nTEST_MAIN()', 'main.cpp': 'int main(){}' }, out: 't', sources: 1 },
  { name: '07-main-in-comments', files: { 'main.cpp': main('std::printf("%d",f());', 'int f();'), 'd/f.cpp': '// int main() {}\n/* int main()\n{ } */\n#if 0\nint main(){}\n#endif\nint main(void);\nstruct S{int main(){return 1;}};\nint f(){S s;return s.main();}' }, out: '1', sources: 2 },
  { name: '08-main-in-strings', files: { 'main.cpp': main('std::printf("%d",f());', 'int f();'), 'd/f.cpp': 'static const char *a="int main(){";\nstatic const char *b=R"x(int main(){ " )x";\nstatic const int n=1\'000;\nint f(){return a[0]&&b[0]&&n?8:0;}' }, out: '8', sources: 2 },
  { name: '09-missing-header', files: { 'main.cpp': main('return f();', 'int f();'), 'src/f.cpp': '#include "nope.h"\nint f(){return 0;}' }, fail: ['compile', /src\/f\.cpp:1:\d+: fatal error: 'nope\.h' file not found/] },
  { name: '09b-errors-in-two-files', files: { 'main.cpp': main('', 'int x = ;'), 'a/b.cpp': 'int y = ;' }, fail: ['compile', /main\.cpp:\d+:\d+: error[\s\S]*a\/b\.cpp:\d+:\d+: error/] },
  { name: '10-missing-source', files: { 'main.cpp': main('return f();', 'int f();') }, fail: ['link', /undefined symbol: f\(\)[\s\S]*definition is missing/] },
  { name: '10b-unreadable-source-is-noted', files: { 'main.cpp': main('return f();', 'int f();') }, skipped: { 'src/f.cpp': 'not UTF-8 text' }, fail: ['link', /undefined symbol: f/], note: /Missing source: src\/f\.cpp.*not UTF-8/ },
  { name: '10c-missing-entry', entry: 'gone.cpp', files: {}, fail: ['project', /Missing source file: gone\.cpp/] },
  { name: '11-duplicate-symbol', files: { 'main.cpp': main('return f();', 'int f();'), 'a/f.cpp': 'int f(){return 1;}', 'b/f.cpp': 'int f(){return 2;}' }, fail: ['link', /duplicate symbol: f\(\)[\s\S]*a\/f\.cpp[\s\S]*b\/f\.cpp/] },
  { name: '12-spaces-and-unusual-names', entry: 'My Game (v2)/main file.cpp', files: { 'My Game (v2)/main file.cpp': main('std::printf("%d",f());', '#include "my header.h"'),
    'My Game (v2)/include/my header.h': 'int f();', 'My Game (v2)/sr c/-dash & café\'s $x.cpp': 'int f(){return 4;}', 'My Game (v2)/b [1]/h.h': '' }, out: '4', sources: 2 },
  { name: '13-deeply-nested', files: { 'main.cpp': main('std::printf("%d",f());', 'int f();'), 'a/b/c/d/e/f/g/h/i/j/f.cpp': '#include "f.h"\nint f(){return F;}', 'a/b/c/d/e/f/g/h/i/j/f.h': '#define F 13' }, out: '13', sources: 2 },
  { name: '14-sdl-nested-mixed', files: { 'main.cpp': sdlMain, 'include/renderer.h': '#include <SDL2/SDL.h>\nvoid draw(SDL_Renderer*);\nextern "C" int clamp_c(int);',
    'src/graphics/renderer.cpp': '#include "renderer.h"\nvoid draw(SDL_Renderer*r){SDL_Rect q={1,1,4,4};SDL_SetRenderDrawColor(r,255,0,0,255);SDL_RenderFillRect(r,&q);}',
    'src/clamp.c': 'int clamp_c(int v){return v>10?10:v;}' }, packages: ['sdl2'], out: 'drawn 10', sources: 3 },
  { name: 'example-project-from-brief', files: exampleProject, out: '1 16 2 3 9', sources: 7 },
  { name: 'entry-inside-src', entry: 'app/src/main.cpp', files: { 'app/src/main.cpp': main('std::printf("%d%d",f(),g());', '#include "f.h"'), 'app/include/f.h': 'int f();int g();', 'app/src/f.cpp': 'int f(){return 1;}', 'app/lib/g.cpp': 'int g(){return 2;}', 'unrelated.cpp': 'not C++' }, out: '12', sources: 3 },
  { name: 'nothing-outside-entry-folder', entry: 'app/main.cpp', files: { 'app/main.cpp': main('std::printf("in");'), 'other/x.cpp': 'not C++', 'x.cpp': 'not C++' }, out: 'in', sources: 1 },
  { name: 'generated-and-test-folders-ignored', files: { 'main.cpp': main('std::printf("ok");'), 'build/a.cpp': 'x', 'tests/fixtures/b.cpp': 'x', 'third_party/c.c': 'x', 'src/examples/d.cpp': 'x' }, out: 'ok', sources: 1, note: /Not compiled: 1 source file\(s\) in build\// },
  { name: 'included-cpp-not-compiled-twice', files: { 'main.cpp': '#include <cstdio>\n#include "impl/t.cpp"\nint main(){std::printf("%d",t());}', 'impl/t.cpp': 'int t(){return 3;}' }, out: '3', sources: 1 },
  { name: 'extern-c-and-ifdef-main', entry: 'e.cpp', files: { 'e.cpp': '#include <cstdio>\nextern "C" {\nint main(){\n#ifdef NOPE\n if(0){\n#else\n if(1){\n#endif\n std::printf("e");}}\n}' }, out: 'e', sources: 1 },
];
