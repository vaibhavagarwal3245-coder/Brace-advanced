# CppPlayground experimental compiler payload

This directory vendors the self-hosted CppPlayground compiler payload as an isolated experiment.
It is not selected by Brace's current compiler and is not yet connected to `ClangToolchain.compile`.

## Included
- `vendor/clang.wasm.gz`
- `vendor/wasm-ld.wasm.gz`
- `vendor/sysroot.tar.gz`
- `js/worker.js`, `js/wasi.js`, `js/tar.js`, `js/stdin-channel.js`
- `runtime/throw_shim.cpp`
- upstream project license

## Compatibility gate before activation
The upstream worker is designed around a browser Worker, `importScripts`, and (for live stdin / threads)
SharedArrayBuffer and cross-origin isolation. Brace currently runs its compiler host in a hidden WKWebView
loaded through the `atharv://` scheme and executes user modules in WAMR. The upstream C++ sysroot uses
standardized WebAssembly exception handling; Brace's current WAMR feature configuration has not yet been
verified for that proposal. Its thread target also requires shared memory and atomics, which Brace currently
disables. Therefore this payload must remain inactive until a WKWebView-compatible host adapter and a
matching WAMR runtime are implemented and tested.

Do not remove the current compiler's `-fno-exceptions` / `-fno-rtti` flags or change the default compiler
profile as part of this staging step.

Upstream: CppPlaygroundSelfHosted (MIT; see `CPPPLAYGROUND-LICENSE`). Third-party components in the
vendor payload may have their own notices; retain upstream distribution notices when redistributing.
