# WAMR feature configuration shared by scripts/build_wamr.sh (iOS device + simulator) and
# scripts/test_wamr_linux.sh (CI test of the real WasmRunner.c). Keeping it in one file means the
# configuration that is tested is the configuration that ships.
set(WAMR_BUILD_INTERP 1)
set(WAMR_BUILD_FAST_INTERP 1)
set(WAMR_BUILD_AOT 0)
set(WAMR_BUILD_JIT 0)
set(WAMR_BUILD_FAST_JIT 0)
set(WAMR_BUILD_LIBC_BUILTIN 1)
set(WAMR_BUILD_LIBC_WASI 1)
set(WAMR_BUILD_BULK_MEMORY 1)
set(WAMR_BUILD_REF_TYPES 1)
set(WAMR_BUILD_SIMD 0)
set(WAMR_BUILD_THREAD_MGR 1)
set(WAMR_BUILD_LIB_PTHREAD 0)
# Phase 7: real threads (wasm32-wasip1-threads). Each thread is a host pthread with its own instance.
set(WAMR_BUILD_SHARED_MEMORY 1)
set(WAMR_BUILD_LIB_WASI_THREADS 1)
set(WAMR_BUILD_MULTI_MODULE 0)
set(WAMR_BUILD_MINI_LOADER 0)

# REQUIRED on iOS. WAMR 2.4.5 has no "ios" platform, so it is built as "darwin", which enables
# hardware bounds checking by default. That makes wasm_runtime_full_init() install SIGSEGV/SIGBUS
# handlers and mprotect thread-stack guard pages (runtime_signal_init), and makes every instance
# reserve ~8 GiB of address space. An iOS app cannot rely on either, and full_init() returned false
# ("WAMR runtime initialisation failed") for every C/C++ program. With this set WAMR uses explicit
# software bounds checks: no signal handlers, no guard pages, no huge reservation. It also makes
# the runtime safe to use from a new thread per run.
set(WAMR_DISABLE_HW_BOUND_CHECK 1)
