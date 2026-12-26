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

# The exception engine, isolated the same way scripts/build_wamr.sh does it for iOS.
git -C "$W/wamr" apply --reverse --check "$ROOT/patches/wamr-eh-rethrow.patch" 2>/dev/null \
  || git -C "$W/wamr" apply "$ROOT/patches/wamr-eh-rethrow.patch"
mkdir -p "$W/eh"
sed 's#scripts/wamr_flags.cmake#scripts/wamr_eh_flags.cmake#' "$W/CMakeLists.txt" > "$W/eh/CMakeLists.txt"
# Regression guard: build this engine as a compiler that defaults to "common" symbols would (Apple's did for the
# iOS build). The -fno-common in wamr_eh_flags.cmake has to override it, or the export check below fails.
CFLAGS="${CFLAGS:-} -fcommon" cmake -S "$W/eh" -B "$W/eh/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$W/eh/build" -j4 >/dev/null
for f in WasmRunner BraceHost; do
  gcc -O2 -fcommon -fno-common -DATHARV_EH_ENGINE -I"$W/wamr/core/iwasm/include" -I"$ROOT/ATHARVCode/Runtime" \
    -c "$ROOT/ATHARVCode/Runtime/$f.c" -o "$W/eh/$f.o"
done
ld -r "$W/eh/WasmRunner.o" "$W/eh/BraceHost.o" --whole-archive "$W/eh/build/libvmlib.a" -o "$W/eh/engine.o"
objcopy -G atharv_eh_wasm_run -G atharv_eh_wasm_request_stop "$W/eh/engine.o"
bash "$ROOT/scripts/check_eh_exports.sh" "$W/eh/engine.o"

gcc -O2 -DATHARV_HAS_EH_ENGINE -I"$W/wamr/core/iwasm/include" -I"$ROOT/ATHARVCode/Runtime" -o "$W/host" \
  "$ROOT/tests/phase3/host.c" "$ROOT"/ATHARVCode/Runtime/{WasmRunner,BraceHost,BraceDisplay}.c \
  "$W/eh/engine.o" "$W/build/libvmlib.a" -lsqlite3 -lpthread -lm -ldl
