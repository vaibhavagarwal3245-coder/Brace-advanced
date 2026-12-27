# Phase 5: C++ exceptions

Base: brace-phase4-rtti-exceptions (e26614d).

## Before and after
Before: every C++ program was built with -fno-exceptions and ran on WAMR's fast interpreter.
After: Toolchain/project.js picks one profile per build.
- standard: unchanged flags, sysroot libraries, fast interpreter.
- exceptions: -fwasm-exceptions, libunwind/libc++abi/libc++ built by scripts/build_eh_runtime.sh, and a second,
  symbol-isolated WAMR (classic interpreter, legacy exception handling) linked into the app.
WasmRunner.c selects the interpreter by the module's tag section. The two profiles never run simultaneously.

A profile is "exceptions" when the program's sources or the project headers they include contain exception
syntax, or when the standard build reports that exceptions are disabled.

## WAMR defect
Legacy `rethrow` in WAMR 2.4.5 (and main on 2026-12-21) copies the payload from one cell too low, so cleanup
and `throw;` lose the exception. patches/wamr-eh-rethrow.patch is the one-line fix.

## Results (Linux x86_64 only)
- tests/phase5: 37/37. Catalog packages in the exception profile: 7/7 (tests/phase5/packages.mjs).
- Phase 4 21/21 (one case updated: try now compiles). Phase 3 32/32. Phase 2 29 pass, 1 known gap (std::async).
- tests/brace (terminal, graphics, all 13 catalog packages, standard profile) passed, run in parts.
- Rebuilt libraries export every strong symbol of the shipped ones (1531).
- Stop ends an endless loop on the exception engine. Recursion limit: between 10000 and 30000 frames of a
  small function in both profiles.

## Measurements (same machine, small samples)
- Interpreter cost: compute benchmark 1.0 s fast, 2.3 s classic, 2.5 s classic with exceptions.
- 100000 throw/catch: 0.26 s. Rebuild of an unchanged small program: 0.13 s (3 objects reused).
- Not measured: memory use, iPad speed, app size increase.

## Not supported / known differences
- doctest: its header disables exceptions on every WASI target.
- An uncaught exception runs destructors before it is reported (desktop compilers usually do not).
- An exception thrown from a global constructor ends as a plain runtime trap without the type name.
- std::thread and std::async are unchanged (no threads).
- A package that throws while the program's own code has no exception syntax is built in the standard profile.

## Not verified
The iOS engine build (Apple ld -r in scripts/build_wamr.sh), Swift changes, the IPA, and anything on an iPad.

## Fix: iOS engine build exported g_shared_memory_lock
The lock in WAMR's wasm_shared_memory.c is an uninitialized global. As a "common" symbol it ignores the export
list. The exception engine is now built with -fno-common, and scripts/check_eh_exports.sh requires exactly the
two atharv_eh_* symbols, on iOS and in the Linux test build (which forces -fcommon to reproduce the problem).

## Fix: "truncated or malformed archive" for __eh/libc++.a on device
A libc++.a one or more bytes short produces exactly that wasm-ld message; a freshly built one links. Where the
bytes were lost has not been proven. The libraries are now shipped as *.wasmlib (so Apple tools do not treat them
as static libraries), COPY_PHASE_STRIP is NO, and eh/manifest.json records size and SHA-256.
scripts/check_eh_libs.mjs checks them after the build, inside the .app and inside the IPA; host.js checks on load.
