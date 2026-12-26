# Brace Phase 4: C++ RTTI

## Status
Verified on Linux only. **Not built into an IPA and not tested on an iPad.**

## Change
`ClangToolchain.swift`: C++ flags are now `-frtti -fno-exceptions` (were `-fno-exceptions -fno-rtti`).
No runtime, library or WAMR change.

## Linux results
| Suite | Result |
|---|---|
| Phase 4 (`tests/phase4/run_phase4.mjs`) | 21 passed, 0 failed |
| Phase 3 | 32 passed, 0 failed |
| Phase 2 | 29 passed, 1 known gap (`std::async`), 0 regressions |
| `tests/brace/run.sh` (13 packages, graphics, terminal) | OK |
| `scripts/verify_project.py`, `tests/test_host_js.mjs` | OK |

Run: `bash scripts/fetch_clang_toolchain.sh && bash tests/phase3/build_host.sh /tmp/h && node tests/phase4/run_phase4.mjs /tmp/h/host`

## Limits (until Phase 5)
A failed reference `dynamic_cast` and `typeid` of a null polymorphic pointer stop the program with an
`unreachable` trap instead of throwing. `try`/`catch` is still a compile error.

## Test changes
Test runners now read the C++ flags from the Swift file through `tests/flags.mjs`.

## iPad test
Copy the three files in `ipad-test-project/` into `ATHARVProjects/MyFirstProject`, open `p4.cpp`, press Run.
Expected: `circle=2 square=0 typeid=1`
