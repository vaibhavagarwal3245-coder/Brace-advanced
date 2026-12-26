// Every case: source files (first one is the entry unless `entry` is set), exact stdout, exit status.
import fs from 'node:fs';

const cpp = (name, src, out, more = {}) => ({ name, lang: 'cpp', files: { 'main.cpp': src }, out, ...more });
const inc = (...h) => h.map((x) => `#include <${x}>\n`).join('');

// ---- Language standards, each compiled with its own -std ----
const std11 = inc('iostream', 'vector', 'memory', 'tuple', 'unordered_map', 'utility') + `
static_assert(__cplusplus == 201103L, "std");
enum class E { A, B };
template <class T> T sum(T v) { return v; }
template <class T, class... R> T sum(T v, R... r) { return v + sum(r...); }
constexpr int sq(int x) { return x * x; }
int main() {
  std::vector<int> v{1, 2, 3}; int t = 0; for (auto x : v) t += x;
  std::unique_ptr<int> p(new int(4)); auto q = std::move(p);
  std::tuple<int, char> tu(5, 'c'); std::unordered_map<int, int> m{{1, 6}};
  auto f = [&](int x) -> int { return x + t; };
  static_assert(sq(3) == 9 && E::A != E::B, "x");
  std::cout << t << ' ' << (p == nullptr) << *q << ' ' << std::get<0>(tu) << m[1] << ' ' << sum(1, 2, 3) << ' ' << f(1);
}`;
const std14 = inc('iostream', 'memory', 'utility') + `
static_assert(__cplusplus == 201402L, "std");
template <class T> constexpr T pi = T(3);
constexpr int fact(int n) { int r = 1; for (int i = 2; i <= n; ++i) r *= i; return r; }
auto twice(int x) { return x * 2; }
template <int... I> int total(std::integer_sequence<int, I...>) { int a[] = {I...}; int s = 0; for (int x : a) s += x; return s; }
int main() {
  auto add = [](auto a, auto b) { return a + b; };
  auto p = std::make_unique<int>(7);
  auto g = [q = std::move(p)] { return *q; };
  static_assert(fact(4) == 24, "x");
  std::cout << add(1, 2) << ' ' << g() << ' ' << twice(21) << ' ' << 1'000 << ' ' << pi<int> << ' ' << total(std::make_integer_sequence<int, 4>{});
}`;
const std17 = inc('iostream', 'map', 'optional', 'variant', 'string_view', 'tuple', 'vector', 'algorithm', 'numeric', 'charconv') + `
static_assert(__cplusplus == 201703L, "std");
template <class... T> auto sum(T... v) { return (v + ...); }
template <class T> const char *kind(T) { if constexpr (sizeof(T) == 1) return "byte"; else return "wide"; }
struct S { static inline int count = 3; };
int main() {
  std::map<std::string_view, int> m; m.try_emplace("a", 1);
  for (auto &[k, v] : m) std::cout << k << v << ' ';
  std::optional<int> o; std::variant<int, std::string_view> s = std::string_view("hi");
  std::visit([](auto &&x) { std::cout << x << ' '; }, s);
  if (auto n = m.size(); n == 1) std::cout << o.value_or(9) << ' ';
  std::vector v{1, 2, 3};
  int parsed = 0; std::string_view num = "123"; std::from_chars(num.data(), num.data() + num.size(), parsed);
  std::cout << sum(1, 2, 3) << kind('a') << std::clamp(9, 0, 5) << std::gcd(12, 18) << ' '
            << std::apply([](int a, int b) { return a * b; }, std::make_tuple(6, 7)) << ' ' << v.size() << S::count << parsed;
}`;
const std20 = inc('iostream', 'vector', 'ranges', 'span', 'format', 'concepts', 'compare', 'bit', 'numbers', 'string', 'coroutine', 'exception') + `
static_assert(__cplusplus == 202002L, "std");
template <std::integral T> T half(T v) { return v / 2; }
struct P { int x, y; auto operator<=>(const P &) const = default; };
consteval int ct() { return 11; }
constinit int ci = 12;
struct Gen {
  struct promise_type {
    int value;
    Gen get_return_object() { return {std::coroutine_handle<promise_type>::from_promise(*this)}; }
    std::suspend_always initial_suspend() { return {}; }
    std::suspend_always final_suspend() noexcept { return {}; }
    std::suspend_always yield_value(int v) { value = v; return {}; }
    void return_void() {}
    void unhandled_exception() { std::terminate(); }
  };
  std::coroutine_handle<promise_type> h;
  bool next() { h.resume(); return !h.done(); }
  ~Gen() { h.destroy(); }
};
Gen count() { co_yield 1; co_yield 2; }
int main() {
  std::vector<int> v{1, 2, 3, 4};
  for (int x : v | std::views::filter([](int i) { return i % 2 == 0; }) | std::views::transform([](int i) { return i * 10; })) std::cout << x << ' ';
  std::cout << std::span(v).subspan(1).size() << half(8) << ' ' << (P{.x = 1, .y = 2} < P{.x = 1, .y = 3}) << ct() << ci << ' ';
  std::cout << std::popcount(7u) << std::string("brace").starts_with("br") << std::erase_if(v, [](int i) { return i > 2; }) << ' ';
  std::cout << std::format("{:.2f} {:>3}|", std::numbers::pi, 5);
  auto g = count(); while (g.next()) std::cout << g.h.promise().value;
}`;

// ---- Standard library ----
const lib = {
  'stl-containers-iterators': [inc('iostream', 'array', 'deque', 'list', 'forward_list', 'set', 'map', 'queue', 'stack', 'bitset', 'iterator') + `
int main() {
  std::array<int,3> a{3,1,2}; std::deque<int> d{1,2}; d.push_front(0); std::list<int> l{2,1}; l.sort(); std::forward_list<int> f{5,6};
  std::set<int> s{3,1,3}; std::multimap<int,int> mm{{1,1},{1,2}}; std::priority_queue<int> pq; pq.push(1); pq.push(9); std::stack<int> st; st.push(4);
  std::queue<int> q; q.push(8); std::bitset<4> b(5);
  std::cout << a[0] << d.front() << l.front() << f.front() << s.size() << mm.count(1) << pq.top() << st.top() << q.front() << b << ' ';
  std::copy(a.rbegin(), a.rend(), std::ostream_iterator<int>(std::cout));
}`, '3015229480101 213'],
  'algorithms': [inc('iostream', 'vector', 'algorithm', 'numeric', 'functional') + `
int main() {
  std::vector<int> v{5,2,8,1,9,3}; std::sort(v.begin(), v.end(), std::greater<>()); std::cout << v[0] << v.back() << ' ';
  std::stable_sort(v.begin(), v.end()); std::cout << std::binary_search(v.begin(), v.end(), 8) << std::accumulate(v.begin(), v.end(), 0) << ' ';
  auto it = std::partition(v.begin(), v.end(), [](int x){ return x % 2; }); std::cout << (it - v.begin()) << std::count_if(v.begin(), v.end(), [](int x){ return x > 2; }) << ' ';
  std::reverse(v.begin(), v.end()); std::sort(v.begin(), v.end()); std::next_permutation(v.begin(), v.end()); std::cout << v[4] << v[5] << *std::max_element(v.begin(), v.end());
}`, '91 128 44 989'],
  'optional-variant-tuple-unordered': [inc('iostream', 'optional', 'variant', 'tuple', 'unordered_map', 'unordered_set', 'string', 'any') + `
int main() {
  std::optional<std::string> o = "x"; o.reset(); std::variant<int, std::string> v = 1; v = std::string("two");
  auto t = std::make_tuple(1, std::string("a"), 2.5); int i; std::string s; double d; std::tie(i, s, d) = t;
  std::unordered_map<std::string,int> m; m["b"] += 2; m.insert({"c", 3}); std::unordered_set<int> u{1,1,2}; std::any y = 5;
  std::cout << o.has_value() << v.index() << std::get<1>(v) << i << s << d << m.at("b") + m.at("c") << u.size() << std::any_cast<int>(y) << std::holds_alternative<int>(v);
}`, '01two1a2.55250'],
  'strings-streams-regex': [inc('iostream', 'sstream', 'iomanip', 'string', 'regex') + `
int main() {
  std::istringstream in("10 20 word"); int a, b; std::string w; in >> a >> b >> w;
  std::ostringstream o; o << std::setw(5) << std::setfill('0') << a + b << ' ' << std::hex << 255 << ' ' << std::fixed << std::setprecision(2) << 1.5;
  std::regex re("([a-z]+)@([a-z]+)"); std::smatch m; std::string s = "me@host"; std::regex_match(s, m, re);
  std::cout << o.str() << ' ' << w.substr(1) << std::stoi("42") << std::to_string(7) << ' ' << m[2];
}`, '00030 ff 1.50 ord427 host'],
  'chrono-random-cmath-complex': [inc('iostream', 'chrono', 'random', 'cmath', 'complex', 'functional', 'memory') + `
int main() {
  using namespace std::chrono; auto t0 = steady_clock::now(); auto ms = duration_cast<milliseconds>(seconds(2)).count();
  std::mt19937 g(5489u); unsigned first = g(); std::complex<double> c(3, 4); std::function<int(int)> f = [](int x){ return x + 1; };
  auto s = std::make_shared<int>(1); std::weak_ptr<int> w = s; auto s2 = s;
  std::cout << ms << ' ' << (steady_clock::now() >= t0) << ' ' << first << ' ' << std::abs(c) << ' ' << std::hypot(6.0, 8.0) << ' ' << f(1) << w.use_count();
}`, '2000 1 3499211612 5 10 22'],
};

const fsMain = `#include <filesystem>
#include <iostream>
#include "store.h"
int main() {
  store::write("data/a/one.txt", "hello");
  store::append("data/a/one.txt", " world");
  std::filesystem::copy_file("data/a/one.txt", "data/two.txt");
  std::filesystem::rename("data/two.txt", "data/three.txt");
  std::cout << store::read("data/three.txt") << '|' << std::filesystem::file_size("data/a/one.txt") << '|' << report("data") << '|';
  std::error_code ec; std::filesystem::file_size("missing", ec); std::cout << static_cast<bool>(ec) << '|';
  std::cout << std::filesystem::remove_all("data") << std::filesystem::exists("data");
}`;
const storeH = `#pragma once
#include <string>
namespace store { void write(const std::string &, const std::string &); void append(const std::string &, const std::string &); std::string read(const std::string &); }
int report(const std::string &root);`;
const storeCpp = `#include "store.h"
#include <filesystem>
#include <fstream>
#include <sstream>
namespace fs = std::filesystem;
namespace store {
void write(const std::string &p, const std::string &s) { fs::create_directories(fs::path(p).parent_path()); std::ofstream(p) << s; }
void append(const std::string &p, const std::string &s) { std::ofstream(p, std::ios::app) << s; }
std::string read(const std::string &p) { std::ifstream in(p); std::ostringstream o; o << in.rdbuf(); return o.str(); }
}`;
const reportCpp = `#include "store.h"
#include <filesystem>
int report(const std::string &root) { int files = 0; for (auto &e : std::filesystem::recursive_directory_iterator(root)) files += e.is_regular_file(); return files; }`;

// ---- SDL2 compatibility subset ----
const sdlProgram = (header) => `#include <${header}>
#include <stdio.h>
int main(int argc, char **argv) {
  (void)argc; (void)argv;
  if (SDL_Init(SDL_INIT_VIDEO) != 0) return 1;
  SDL_Window *w = SDL_CreateWindow("phase2", 0, 0, 64, 48, SDL_WINDOW_SHOWN);
  SDL_Renderer *r = SDL_CreateRenderer(w, -1, SDL_RENDERER_SOFTWARE);
  if (!w || !r) return 2;
  SDL_SetRenderDrawColor(r, 0, 0, 0, 255); SDL_RenderClear(r);
  SDL_Rect fill = {2, 2, 10, 10}; SDL_SetRenderDrawColor(r, 255, 0, 0, 255); SDL_RenderFillRect(r, &fill);
  SDL_Rect frame = {20, 2, 10, 10}; SDL_SetRenderDrawColor(r, 0, 255, 0, 255); SDL_RenderDrawRect(r, &frame);
  SDL_SetRenderDrawColor(r, 0, 0, 255, 255); SDL_RenderDrawLine(r, 0, 40, 63, 40);
  SDL_Surface *s = SDL_CreateRGBSurfaceWithFormat(0, 4, 4, 32, 0);
  SDL_FillRect(s, NULL, SDL_MapRGB(s->format, 255, 255, 0));
  SDL_Texture *t = SDL_CreateTextureFromSurface(r, s);
  SDL_Rect dst = {40, 20, 8, 8}; SDL_RenderCopy(r, t, NULL, &dst);
  SDL_RenderPresent(r);
  SDL_Event e; int running = 1;
  while (running && SDL_WaitEventTimeout(&e, 2000)) {
    if (e.type == SDL_MOUSEBUTTONDOWN) printf("mouse %d %d;", e.button.x, e.button.y);
    else if (e.type == SDL_KEYDOWN) printf("key %d;", (int)e.key.keysym.sym);
    else if (e.type == SDL_TEXTINPUT) printf("text %s;", e.text.text);
    else if (e.type == SDL_QUIT) { printf("quit"); running = 0; }
  }
  SDL_DestroyTexture(t); SDL_FreeSurface(s); SDL_DestroyRenderer(r); SDL_DestroyWindow(w); SDL_Quit();
  return running;
}`;
const sdlOut = 'mouse 10 12;key 97;text z;quit';
function checkFrame(r, dir) {
  if (!r.err.includes('@open 64x48 phase2')) return 'window was not opened';
  const px = fs.readFileSync(dir + '/frame.rgba');
  const at = (x, y) => [...px.subarray((y * 64 + x) * 4, (y * 64 + x) * 4 + 3)].join(',');
  const wanted = { '0,0': '0,0,0', '5,5': '255,0,0', '20,2': '0,255,0', '25,7': '0,0,0', '30,40': '0,0,255', '44,24': '255,255,0' };
  for (const [xy, rgb] of Object.entries(wanted)) {
    const got = at(...xy.split(',').map(Number));
    if (got !== rgb) return `pixel ${xy} is ${got}, wanted ${rgb}`;
  }
}
const sdl = (name, lang, header, more = {}) => ({ name, lang, files: { [lang === 'c' ? 'main.c' : 'main.cpp']: sdlProgram(header) },
  packages: ['sdl2'], out: sdlOut, verify: checkFrame, ...more });
const ttfProgram = `#include <SDL2/SDL_ttf.h>
#include <stdio.h>
int main() {
  if (TTF_Init() != 0) return 1;
  TTF_Font *f = TTF_OpenFont("DejaVuSans.ttf", 16);
  if (!f) { printf("no font: %s", TTF_GetError()); return 2; }
  SDL_Color white = {255, 255, 255, 255};
  SDL_Surface *s = TTF_RenderText_Blended(f, "Hi", white);
  int w = 0, h = 0; TTF_SizeText(f, "Hi", &w, &h);
  printf("%d %d %d", s != NULL, s && s->w > 0 && s->h > 0, w > 0 && h > 0);
  SDL_FreeSurface(s); TTF_CloseFont(f); TTF_Quit();
  return 0;
}`;

export const cases = [
  cpp('std-cpp11', std11, '6 14 56 6 7', { std: 'c++11' }),
  cpp('std-cpp14', std14, '3 7 42 1000 3 6', { std: 'c++14' }),
  cpp('std-cpp17', std17, 'a1 hi 9 6byte56 42 33123', { std: 'c++17' }),
  cpp('std-cpp20', std20, '20 40 34 11112 312 3.14   5|12', { std: 'c++20' }),
  ...Object.entries(lib).map(([name, [src, out]]) => cpp(name, src, out)),
  cpp('stdin-stdout-stderr-exit', inc('iostream', 'string') + 'int main(){std::string n;std::cin>>n;std::cout<<"hi "<<n;std::cerr<<"to-stderr";return 3;}',
    'hi Ada', { stdin: 'Ada\n', exit: 3, errText: 'to-stderr' }),
  cpp('vector-at-out-of-range-is-reported', inc('vector') + 'int main(){std::vector<int>v(1);return v.at(5);}', '',
    { status: 1, exit: 134, errText: 'Runtime error' }),
  cpp('std-async', inc('future', 'iostream') + 'int main(){auto f=std::async([]{return 1;});std::cout<<f.get();}', '1',
    { gap: { match: /unreachable/, cause: 'std::async with the default policy starts a thread; threads are unsupported' } }),

  // ---- Multi-file ----
  { name: 'multi-file-cpp', lang: 'cpp', out: '42 3 7 9', files: {
    'main.cpp': '#include <iostream>\n#include "math/api.h"\n#include "math/box.hpp"\nint main(){Box<int> b{7};std::cout<<m::twice(21)<<\' \'<<m::calls<<\' \'<<b.get()<<\' \'<<later();}',
    'math/api.h': '#pragma once\nnamespace m { inline int calls = 3; int twice(int); }\nint later();',
    'math/box.hpp': '#pragma once\ntemplate <class T> struct Box { T v; T get() const { return v; } };',
    'a.cpp': '#include "math/api.h"\nint m::twice(int x){return x*2;}',
    'b.cc': '#include <string>\n#include "math/api.h"\nstatic const std::string s = "123456789";\nint later(){return (int)s.size();}' } },
  { name: 'multi-file-c', lang: 'c', out: '42', files: {
    'main.c': '#include <stdio.h>\n#include "u.h"\nint main(void){printf("%d",twice(base));}',
    'u.h': 'extern int base;\nint twice(int);', 'u.c': '#include "u.h"\nint base = 21;\nint twice(int x){return x*2;}' } },
  { name: 'multi-file-duplicate-symbol-is-an-error', lang: 'cpp', out: '', files: {
    'main.cpp': 'int f(); int main(){return f();}', 'a.cpp': 'int f(){return 1;}', 'b.cpp': 'int f(){return 2;}' },
    expectError: /duplicate symbol: f/ },
  { name: 'app-source-in-subfolder', lang: 'cpp', out: '1', files: {
    'main.cpp': '#include <iostream>\nint f(); int main(){std::cout<<f();}', 'src/f.cpp': 'int f(){return 1;}' },
    gap: { match: /undefined symbol: f\(\)/, cause: 'the app only compiles sources in the same folder as the selected file' } },
  { name: 'app-helper-with-main-in-comment', lang: 'cpp', out: '1', files: {
    'main.cpp': '#include <iostream>\nint f(); int main(){std::cout<<f();}', 'f.cpp': '// called from main()\nint f(){return 1;}' } },
  { name: 'app-helper-with-main-in-literals', lang: 'cpp', out: '6', files: {
    'main.cpp': '#include <iostream>\nint f(); int main(){std::cout<<f();}',
    'f.cpp': [
      '/* main() is in main.cpp',
      '   int main() { } */',
      'static const char *a = "int main(";',
      'static const char *b = R"x(main() " )x";',
      "static const char q = '\"';  // main(",
      "static const int big = 1'000'000;",
      'static const char *c = "http://x"; static const char *d = "\\"main(";',
      '// continued \\',
      'main(',
      'int f(){ return (a[0] && b[0] && c[0] && d[0] && q && big) ? 6 : 0; }',
    ].join('\n') } },
  // Two programs in one folder: the other one must still be left out, or the link fails on a second main.
  { name: 'app-other-program-is-left-out', lang: 'cpp', out: '1', files: {
    'main.cpp': '#include <iostream>\nint main(){std::cout<<1;}',
    'other.cpp': "// another program\nstatic const int n = 1'000; const char *s = \"//\";\nint main(){return n;}" } },

  // ---- Static libraries (llvm-ar) ----
  { name: 'static-library-cpp', lang: 'cpp', out: 'init 12 hi', library: ['geo.cpp', 'text.cpp'], files: {
    'main.cpp': '#include <iostream>\n#include "lib.h"\nint main(){std::cout<<\' \'<<area(3,4)<<\' \'<<greet();}', 'lib.h': '#include <string>\nint area(int,int);\nstd::string greet();',
    'geo.cpp': '#include <cstdio>\n#include "lib.h"\nstruct Init{Init(){std::printf("init");}};static Init i;\nint area(int w,int h){return w*h;}',
    'text.cpp': '#include "lib.h"\nstd::string greet(){return "hi";}' } },
  { name: 'static-library-c', lang: 'c', out: '42', library: ['t.c'], files: {
    'main.c': '#include <stdio.h>\nint twice(int);int main(void){printf("%d",twice(21));}', 't.c': 'int twice(int x){return x*2;}' } },
  { name: 'static-library-omitted-fails-to-link', lang: 'c', out: '', library: ['t.c'], omitLibrary: true, files: {
    'main.c': 'int twice(int);int main(void){return twice(0);}', 't.c': 'int twice(int x){return x*2;}' },
    expectError: /undefined symbol: twice/ },

  // ---- Filesystem across translation units ----
  { name: 'filesystem-multi-file', lang: 'cpp', out: 'hello world|11|2|1|40', files: {
    'main.cpp': fsMain, 'store.h': storeH, 'store.cpp': storeCpp, 'report.cpp': reportCpp } },

  // ---- SDL2 ----
  sdl('sdl2-cpp-SDL2-slash-header', 'cpp', 'SDL2/SDL.h'),
  sdl('sdl2-c-SDL2-slash-header', 'c', 'SDL2/SDL.h'),
  { name: 'sdl2-ttf', lang: 'cpp', files: { 'main.cpp': ttfProgram }, packages: ['sdl2'], out: '1 1 1' },
  sdl('sdl2-cpp-plain-SDL.h', 'cpp', 'SDL.h'),
  sdl('sdl2-c-plain-SDL.h', 'c', 'SDL.h'),
  { name: 'sdl2-ttf-plain-header', lang: 'cpp', files: { 'main.cpp': ttfProgram.replace('<SDL2/SDL_ttf.h>', '<SDL_ttf.h>') }, packages: ['sdl2'], out: '1 1 1' },
  sdl('sdl2-not-in-brace-json', 'cpp', 'SDL2/SDL.h', { packages: [], expectError: /'SDL2\/SDL\.h' file not found/ }),
];
