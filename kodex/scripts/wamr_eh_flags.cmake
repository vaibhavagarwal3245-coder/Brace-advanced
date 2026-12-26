# The exception engine: the shipping configuration, but classic interpreter with WAMR's (legacy) exception
# handling, which its fast interpreter does not support. Clang 21's -fwasm-exceptions emits that encoding.
include("${CMAKE_CURRENT_LIST_DIR}/wamr_flags.cmake")
set(WAMR_BUILD_FAST_INTERP 0)
set(WAMR_BUILD_EXCE_HANDLING 1)
# WAMR's wasm_shared_memory.c declares `korp_mutex g_shared_memory_lock;` with no initializer, and is compiled
# even with shared memory off. If the compiler emits that as a "common" symbol, the linker keeps it public
# whatever the export list says, and the final app link would merge it with the fast engine's copy. With
# -fno-common it is an ordinary definition that stays private to this engine.
set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -fno-common")
