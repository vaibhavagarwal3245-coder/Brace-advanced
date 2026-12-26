# The exception engine: the shipping configuration, but classic interpreter with WAMR's (legacy) exception
# handling, which its fast interpreter does not support. Clang 21's -fwasm-exceptions emits that encoding.
include("${CMAKE_CURRENT_LIST_DIR}/wamr_flags.cmake")
set(WAMR_BUILD_FAST_INTERP 0)
set(WAMR_BUILD_EXCE_HANDLING 1)
