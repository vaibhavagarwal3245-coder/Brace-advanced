# Brace Phase 3: project-wide compilation

## Status
Verified on Linux only. **Not tested on an iPad, and the Swift changes have not been compiled**
(no Swift compiler was available; they passed a tree-sitter syntax check only).

## Before (Phase 2)
`ExecutionService.gatherSources` read every source and header in the project but compiled only the selected
file plus same-language, same-folder files without `main(`. One clang command compiled and linked them.

## Now
- Swift gathers files, package plans and flags, and sends one request to the compiler host.
- `Toolchain/project.js` (new) chooses the sources, then compiles and links. It runs under Node, so the
  tests execute the shipping code.
- One source file and no package sources: the same single clang command as before.
- Otherwise each file is compiled with `-c` (C files as gnu17, C++ as gnu++20) and linked in path order.

## Rules for what gets compiled
- The selected file's folder and everything below it. Nothing above or beside it.
- Selected file inside `src/`, `source/` or `sources/`: also the sibling `lib/`, and the parent's headers.
- Not compiled: `build dist out bin obj cmake-build-* DerivedData node_modules deps vendor third_party
  external test tests testing example examples fixtures __pycache__`, hidden items. Their headers stay usable.
- A file with its own `main()` beside the selected file is left out. A subfolder with `main()` is treated as a
  separate program and left out whole. A second `main()` under `src/` or `lib/` is a "Multiple entry points" error.
- A `.c`/`.cpp` file that another file `#include`s is not compiled a second time.
- Headers: `-I` for folders named `include`/`inc`; `-iquote` for other header folders (never shadows `<...>`).

## Behaviour changes to know about
1. Running a file at the project top level now also compiles nested folders without `main()`. A broken or
   clashing file in one of them will stop a run that used to work. Put separate programs in their own folder
   with their own `main()`, or run from a subfolder.
2. C and C++ sources are now linked together (running `main.c` also compiles C++ helpers).
3. Running a file without `main()` now explains this instead of crashing with "unreachable".
4. "Multiple entry points" is not raised for programs beside the selected file: the starter project has
   `main.c`, `main.cpp` and `sql_demo.cpp` side by side and must keep working.

## Caching
Object files are reused when the command, the source and every header/support file are identical. It is held
in memory only (64 MB cap) and lost when the compiler is shut down (about 2 minutes idle). It is disabled for
projects using `__DATE__`, `__TIME__`, `__TIMESTAMP__`, `#embed` or `#include "x.cpp"`.

## Linux results
| Suite | Result |
|---|---|
| Phase 3 (`tests/phase3/run_phase3.mjs`) | 32 passed, 0 failed |
| Phase 2 before changes | 28 passed, 2 known gaps |
| Phase 2 after changes | 29 passed, 1 known gap (`std::async`), 0 regressions |
| `tests/brace/run.sh` (13 package checks, graphics, terminal) | OK |
| `scripts/test_wamr_linux.sh` | OK |
| `tests/test_python_bridge.py` | 21 passed |
| `tests/test_host_js.mjs`, `scripts/verify_project.py` | OK |

The "Phase 1, 13 of 22" suite is not in the repository, so it was not run.

Test changes: Phase 2 now builds through `host.js`/`project.js` (static-library cases still call clang
directly), and its `app-source-in-subfolder` known gap is now an ordinary passing case. Its host program was
not in the repository, so `tests/phase3/host.c` was written for it.

Run: `bash scripts/fetch_clang_toolchain.sh && bash tests/phase3/build_host.sh /tmp/h`
then `node tests/phase3/run_phase3.mjs /tmp/h/host` and `node tests/phase2/run_phase2.mjs /tmp/h/host`.

## Known limitations
- **The app's file list shows only the top level.** Folders cannot be opened, and files cannot be created
  inside them. Nested projects must be added and edited with the Files app; the entry file must be at the top.
- `main()` detection reads text, not the preprocessed program. A `main` produced by a macro in another file
  is not seen and gives a duplicate-symbol link error.
- Every source and header in the project is still read on each run (limits: 2 MB per file, 16 MB total).
- No new build settings in `brace.json`.
- Threads, exceptions, RTTI and full SDL2 remain unsupported.

## iPad test
1. Build the IPA and install it.
2. In the Files app: On My iPad > Brace > ATHARVProjects > MyFirstProject. Copy the *contents* of
   `tests/phase3/ipad-test-project/` there (`p3.cpp`, `p3include/`, `src/`).
3. In Brace tap refresh, open `p3.cpp`, press Run. Expect `player=2 world=3 render=4 square=16 c=5`.
4. Run again within 2 minutes: the "Sources:" line should say unchanged objects were reused.
5. In Files, edit `src/world.cpp` to return 30, run again: expect `world=30`.
6. Add `src/extra.cpp` containing `int main(){}`: expect "Multiple entry points". Delete it.
7. Run `main.cpp`, `main.c`, `sql_demo.cpp` and one of your SDL programs: all should behave as before.
8. Afterwards delete `p3.cpp`, `p3include/` and `src/`.

## Files for the IPA
`ATHARVCode/Toolchain/project.js` (new), `ATHARVCode/Toolchain/host.js`,
`ATHARVCode/Runtime/ClangToolchain.swift`, `ATHARVCode/Runtime/ExecutionService.swift`.
`Toolchain` is a folder reference, so the Xcode project needs no edit. Nothing under `tests/` is bundled.
