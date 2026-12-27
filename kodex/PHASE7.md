# Phase 7: threads

A project that includes `<thread>`, `<future>`, `<pthread.h>`, `<semaphore>`, `<latch>`, `<barrier>`, `<stop_token>`
or `<execution>` is built for `wasm32-wasip1-threads` (wasi-sdk 29 sysroot, LLVM 21.1.4) and run with WAMR
wasi-threads and shared memory. Other programs are built exactly as before.

## Why std::async failed
The app linked the single-thread `wasm32-wasip1` libraries, where `pthread_create` cannot start a thread, and WAMR was
built with shared memory off. With `-fno-exceptions` the resulting `system_error` aborted the program.
It now creates a real host thread (no emulation; `launch::deferred` still runs on the caller).

## Limits
- At most 16 extra threads per program; one more fails with "thread constructor failed".
- 128 MB memory ceiling for threaded programs (512 MB otherwise).
- No C++ exceptions together with threads (build error).
- Call SDL and SQLite functions from the main thread only. Thread safety of these host functions is untested.
- Detection looks at the project's own sources: threads used only inside a downloaded package are not detected.
- SDL event, touch and rendering code was not changed in this phase.

## Cost (Linux x86-64, one core; not iPad figures)
Threaded Hello-sized builds take about 3-5 s; the sysroot adds 25 MB to the app; creating and joining a thread or
async task takes about 0.1 ms; the threaded test program is about 1 MB.

## Tests
`node tests/phase7/run_phase7.mjs <host>` compiles and runs. `tests/phase7/stop.c` checks Stop on busy and deadlocked
programs (run manually). Parallel speed-up on multiple cores has not been measured.
