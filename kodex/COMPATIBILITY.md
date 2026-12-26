# Brace C/C++ dependency and graphics support

## Read first
* car1.cpp and calci.cpp were not in the upload. They are UNTESTED. tests/brace/{term,calc} are stand-ins.
* No Swift was compiled and nothing ran on iOS/iPad. Results are Linux: Clang 21.1.4 (YoWASP) + WAMR 2.4.5
  with the app's flags and the real WasmRunner.c / BraceHost.c.
* The GitHub workflow mentioned in README.md was not in the upload, so it was not updated.

## Architecture
C/C++ is wasm32-wasip1, compiled in a hidden WKWebView, interpreted by WAMR. No native libraries can be
loaded, so every package is source compiled with the program. Flags: -frtti -fno-exceptions
-D_WASI_EMULATED_SIGNAL -lwasi-emulated-signal; 8 MiB stack, 32 MiB initial / 512 MiB max memory.
Display: guest -> host module "brace" -> BraceDisplayModel -> Toolchain/display.html. Python uses the same
event queue and display (`import brace_graphics`).

## Packages (all compile, link and execute on Linux; catalog has files and SHA-256)
| Package | Versions | Flags / limits |
|---|---|---|
| fmt | 11.2.0, 10.2.1 | exceptions off, consteval format checks off |
| nlohmann-json | 3.12.0, 3.11.3 | JSON_NOEXCEPTION: bad input aborts |
| eigen (Eigen/ only, no unsupported/) | 3.4.0 | EIGEN_NO_EXCEPTIONS |
| catch2 | 3.8.1 | slow first compile; failed REQUIRE ends the run |
| googletest | 1.16.0 | no death tests; gtest_main supplies main() |
| doctest / cxxopts / magic_enum / glm / tinyxml2 / tl-expected | 2.4.12 / 3.3.1 / 0.9.7 / 1.0.1 / 11.0.0 / 1.1.0 | header or source |
| sdl2 (+ttf) | brace-1 | compatibility subset, not upstream SDL2; needs no download |
| SQLite | built in | existing host connector; not retested in this change |

Not supported: CLI11 and argparse (require exceptions), range-v3 all.hpp (not retested since RTTI was enabled), Boost and OpenSSL
(not attempted; OpenSSL would need its own cross-build).

## Standard library
iostream, string, vector, array, algorithm, cmath, cstdlib, ctime, iomanip, sstream, fstream, map, set,
unordered_map, memory, functional, chrono, random, filesystem (basic create/exists/size): compile and run.
<thread>: compiles but aborts when a thread is constructed. C++ exceptions: unsupported.

## POSIX
unistd read/usleep, sys/select select(), signal() (emulated): work. termios.h: ICANON/ECHO raw mode via
tcgetattr/tcsetattr, plus cfmakeraw. No ioctl window size, fork, exec, sockets, pthreads, system().
The terminal is 80x24 ANSI (cursor, erase, 16 colours) and is used once a program enters raw mode.
Raw mode is reset when the run ends.

## SDL subset
The declarations in SDL.h / SDL_ttf.h are the full list: windows (one), software renderer, rectangles, lines,
points, textures from surfaces, RenderCopy, quit/key/text/mouse/finger events, GetTicks, Delay, TTF open,
size and Solid/Shaded/Blended rendering. Missing: SDL_image, mixer/audio, timers, threads, RenderCopyEx,
logical size, wrapped text, font styles, window events. Fonts must be files in the project (installing sdl2
copies DejaVuSans.ttf there). Speed: 60 frames of 640x480 with 20 rectangles took 0.35 s on x86; an iPad
and the frame transfer to the WebView will be slower (frames are capped near 30/s).

## Also fixed
The compiler could not resolve `#include "../x.h"`; host.js now rewrites such includes.

## Test
    tests/brace/run.sh          # WAMR, stand-in programs, display page, every package from its real URL
    python3 tests/test_python_bridge.py && node tests/test_host_js.mjs && python3 scripts/verify_project.py
Regenerate the catalog: python3 scripts/make_catalog.py <dir of extracted release tarballs>

## Device checklist
1. Xcode build succeeds. 2. Settings > C / C++ packages: install sdl2 and fmt, then repeat fmt offline.
3. Run tests/brace/calc/calc.cpp: tap buttons, type, rotate, Stop. 4. Run term.cpp: type a, d, q.
