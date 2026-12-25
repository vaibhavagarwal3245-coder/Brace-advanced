#!/bin/bash
# Linux test of the Brace additions. Needs: node 22+, cmake, gcc, libsqlite3-dev, network.
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/deps.env
W="$PWD/build/brace-test"; mkdir -p "$W/run" "$W/cm"
[ -d node_modules/@yowasp/clang ] || npm i --no-save "@yowasp/clang@$YOWASP_CLANG_VERSION"
[ -d "$W/wamr" ] || git clone -q --depth 1 --branch "$WAMR_TAG" https://github.com/bytecodealliance/wasm-micro-runtime.git "$W/wamr"
cat > "$W/cm/CMakeLists.txt" <<CMAKE
cmake_minimum_required(VERSION 3.14)
project(v C ASM)
set(WAMR_BUILD_PLATFORM "linux")
set(WAMR_BUILD_TARGET "$(uname -m | sed 's/x86_64/X86_64/; s/aarch64/AARCH64/')")
include("$PWD/scripts/wamr_flags.cmake")
set(WAMR_ROOT_DIR "$W/wamr")
include(\${WAMR_ROOT_DIR}/build-scripts/runtime_lib.cmake)
add_library(vmlib STATIC \${WAMR_RUNTIME_LIB_SOURCE})
CMAKE
cmake -S "$W/cm" -B "$W/cm/build" -DCMAKE_BUILD_TYPE=Release >/dev/null && cmake --build "$W/cm/build" -j4 >/dev/null
gcc -O2 -I"$W/wamr/core/iwasm/include" -IATHARVCode/Runtime -o "$W/harness" tests/brace/harness.c \
  ATHARVCode/Runtime/{WasmRunner,BraceHost,BraceDisplay}.c "$W/cm/build/libvmlib.a" -lsqlite3 -lpthread -lm -ldl
cp ATHARVCode/Toolchain/packages/sdl2/DejaVuSans.ttf "$W/run/"
for p in calc term; do
  node tests/brace/compile.mjs tests/brace/$p "$W/$p.wasm"
  timeout 60 "$W/harness" "$W/$p.wasm" "$W/run" $p | tee "$W/$p.log"
  grep -q 'status=0 code=0' "$W/$p.log"
done
grep -q 'expr=3+4' "$W/calc.log" && grep -q 'done x=7' "$W/term.log"
"$W/harness" "$W/calc.wasm" "$W/run" stop | grep 'status=2 code=130'
node tests/brace/test_display.mjs
python3 tests/brace/test_graphics.py
( cd "$W" && HARNESS="$W/harness" node ../../tests/brace/test_packages.mjs )
echo "Brace tests: OK"
