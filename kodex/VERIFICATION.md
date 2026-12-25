# Test notes

## Checked on Linux (passing)
* `python3 tests/test_python_bridge.py` - 21 tests: CPython bridge (stdout/stderr, stdin/EOF, tracebacks,
  exit codes, stop, imports incl. sqlite3, wheel install/remove).
* `node tests/test_host_js.mjs` - toolchain host logic against a mocked compiler.
* `python3 scripts/verify_project.py` - Xcode project consistency.
* `scripts/test_wamr_linux.sh <workdir>` - the real `WasmRunner.c` on real WAMR 2.4.5 with the same build
  flags as iOS: hello, exit codes, stdin, traps, wasm feature set, stop/re-run, repeated runs, and the
  C <-> SQLite connector (C writes, Python reads and writes the same file, bad pointers trap the guest only).
* Workflow YAML parses, shell scripts pass `bash -n`.

## Needs a device / CI
* Swift code is compiled only by the CI build (Xcode).
* IPA packaging, Python.xcframework layout, WAMR iOS build.
* Clang-WASM inside WKWebView, and everything on a physical iPad (run the in-app self-test).

## Notes
* WAMR 2.4.5 has no iOS platform; it builds as darwin. `scripts/wamr_flags.cmake` turns off hardware bounds
  checks (signal handlers / stack guard pages) which fail to init on iOS. Software checks are used instead.
* WAMR 2.x clears the WASI exit exception, so the exit status is always read from the WASI context.
