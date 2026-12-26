# Third-party components (fetched at build time, not stored in this repository)
* CPython (PSF License) via BeeWare Python-Apple-support (BSD/MIT-style) — github.com/beeware/Python-Apple-support
* YoWASP Clang/LLD npm package `@yowasp/clang` (Apache-2.0 WITH LLVM-exception; LLVM, wasi-libc, libc++) — yowasp.org
* LLVM libunwind, libc++abi and libc++ 21.1.4, built with exceptions by scripts/build_eh_runtime.sh (Apache-2.0 WITH LLVM-exception)
* WebAssembly Micro Runtime, Bytecode Alliance (Apache-2.0 WITH LLVM-exception); Brace applies patches/wamr-eh-rethrow.patch
Licence texts ship inside the fetched packages (Toolchain/clang/LICENSE.txt, Vendor/wamr/LICENSE).
