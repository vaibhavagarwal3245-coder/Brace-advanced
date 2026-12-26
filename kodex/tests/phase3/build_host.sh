#!/bin/bash
# Builds the Linux test host (real WasmRunner.c on WAMR). Needs cmake, gcc, git, libsqlite3-dev.
# usage: build_host.sh <workdir>   -> <workdir>/host
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "${1:?usage: build_host.sh <workdir>}"; W="$(cd "$1" && pwd)"
source "$ROOT/scripts/deps.env"
[ -d "$W/wamr" ] || git clone -q --depth 1 --branch "$WAMR_TAG" https://github.com/bytecodealliance/wasm-micro-runtime.git "$W/wamr"
cat > "$W/CMakeLists.txt" <<CMAKE
cmake_minimum_required(VERSION 3.14)
project(v C ASM)
set(WAMR_BUILD_PLATFORM "linux")
set(WAMR_BUILD_TARGET "$(uname -m | sed 's/x86_64/X86_64/; s/aarch64/AARCH64/')")
include("$ROOT/scripts/wamr_flags.cmake")
set(WAMR_ROOT_DIR "$W/wamr")
include(\${WAMR_ROOT_DIR}/build-scripts/runtime_lib.cmake)
add_library(vmlib STATIC \${WAMR_RUNTIME_LIB_SOURCE})
CMAKE
cmake -S "$W" -B "$W/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$W/build" -j4 >/dev/null
gcc -O2 -I"$W/wamr/core/iwasm/include" -I"$ROOT/ATHARVCode/Runtime" -o "$W/host" "$ROOT/tests/phase3/host.c" \
  "$ROOT"/ATHARVCode/Runtime/{WasmRunner,BraceHost,BraceDisplay}.c "$W/build/libvmlib.a" -lsqlite3 -lpthread -lm -ldl
