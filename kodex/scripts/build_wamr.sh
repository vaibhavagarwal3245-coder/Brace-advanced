#!/bin/bash
# Builds the WAMR interpreter as static libraries for iphoneos and iphonesimulator (arm64).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/deps.env

OUT="Vendor/wamr"
# The stamp covers the build configuration too, so changing scripts/wamr_flags.cmake forces a rebuild.
STAMP="${WAMR_TAG}-$(cat scripts/wamr_flags.cmake scripts/wamr_eh_flags.cmake patches/wamr-eh-rethrow.patch \
  ATHARVCode/Runtime/{WasmRunner.c,WasmRunner.h,BraceHost.c,BraceHost.h} | shasum -a 256 | cut -c1-12)"
if [ -f "$OUT/iphoneos/libvmlib.a" ] && [ -f "$OUT/iphonesimulator/libvmlib.a" ] &&\
   [ -f "$OUT/iphoneos/libatharv_eh.a" ] && [ -f "$OUT/iphonesimulator/libatharv_eh.a" ] && [ "$(cat "$OUT/.version" 2>/dev/null)" = "$STAMP" ]; then
  echo "WAMR ${STAMP} already built."; exit 0
fi
rm -rf "$OUT" && mkdir -p "$OUT/include" "$OUT/iphoneos" "$OUT/iphonesimulator"
SRC="build/wamr-src"
if [ ! -d "$SRC/.git" ]; then
  rm -rf "$SRC"
  git clone --depth 1 --branch "$WAMR_TAG" https://github.com/bytecodealliance/wasm-micro-runtime.git "$SRC"
fi
echo "WAMR commit: $(git -C "$SRC" rev-parse HEAD)"

# WAMR's rethrow loses the exception payload (see patches/). --reverse --check succeeds if already applied.
git -C "$SRC" apply --reverse --check "$(pwd)/patches/wamr-eh-rethrow.patch" 2>/dev/null \
  || git -C "$SRC" apply "$(pwd)/patches/wamr-eh-rethrow.patch"

PLATFORM=darwin
if [ -d "$SRC/core/shared/platform/ios" ]; then PLATFORM=ios; fi
echo "Using WAMR platform: $PLATFORM"

# Minimal CMake project following WAMR's documented "embed" pattern (doc/embed_wamr.md).
CM="build/wamr-cmake"
rm -rf "$CM" && mkdir -p "$CM"
cat > "$CM/CMakeLists.txt" <<CMAKE
cmake_minimum_required(VERSION 3.14)
project(atharv_wamr C ASM)
set(WAMR_BUILD_PLATFORM "$PLATFORM")
set(WAMR_BUILD_TARGET "AARCH64")
include("$(pwd)/scripts/wamr_flags.cmake")
set(WAMR_ROOT_DIR "$(pwd)/$SRC")
include(\${WAMR_ROOT_DIR}/build-scripts/runtime_lib.cmake)
add_library(vmlib STATIC \${WAMR_RUNTIME_LIB_SOURCE})
CMAKE

CM_EH="build/wamr-eh-cmake"
rm -rf "$CM_EH" && mkdir -p "$CM_EH"
sed 's#scripts/wamr_flags.cmake#scripts/wamr_eh_flags.cmake#' "$CM/CMakeLists.txt" > "$CM_EH/CMakeLists.txt"

build_one () {
  local SDK="$1"
  echo "=== Building WAMR for $SDK ==="
  cmake -S "$CM" -B "$CM/build-$SDK" -G "Unix Makefiles" \
    -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY
  cmake --build "$CM/build-$SDK" --target vmlib -j "$(sysctl -n hw.ncpu)"
  cp "$CM/build-$SDK/libvmlib.a" "$OUT/$SDK/libvmlib.a"
  lipo -info "$OUT/$SDK/libvmlib.a"
}
# The exception engine: classic interpreter + its own copy of the runner, linked into one object whose
# only visible symbols are the two entry points, so it cannot clash with the fast interpreter.
build_eh () {
  local SDK="$1" PLAT=ios MIN=-miphoneos-version-min=16.0
  if [ "$SDK" = iphonesimulator ]; then PLAT=ios-simulator; MIN=-mios-simulator-version-min=16.0; fi
  local B="$CM_EH/build-$SDK"
  echo "=== Building the exception engine for $SDK ==="
  cmake -S "$CM_EH" -B "$B" -G "Unix Makefiles" \
    -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY
  cmake --build "$B" --target vmlib -j "$(sysctl -n hw.ncpu)"
  for f in WasmRunner BraceHost; do
    xcrun --sdk "$SDK" clang -arch arm64 "$MIN" -O2 -DATHARV_EH_ENGINE -I"$SRC/core/iwasm/include" \
      -IATHARVCode/Runtime -c "ATHARVCode/Runtime/$f.c" -o "$B/$f.o"
  done
  printf '_atharv_eh_wasm_run\n_atharv_eh_wasm_request_stop\n' > "$B/exports.txt"
  xcrun --sdk "$SDK" ld -r -arch arm64 -platform_version "$PLAT" 16.0 "$(xcrun --sdk "$SDK" --show-sdk-version)" \
    "$B/WasmRunner.o" "$B/BraceHost.o" -force_load "$B/libvmlib.a" -exported_symbols_list "$B/exports.txt" -o "$B/engine.o"
  local LEAKED
  LEAKED=$(nm -gU "$B/engine.o" | awk '{print $NF}' | grep -v '^_atharv_eh_wasm_' || true)
  [ -z "$LEAKED" ] || { echo "error: exception engine exports extra symbols:"; echo "$LEAKED" | head; exit 1; }
  xcrun --sdk "$SDK" libtool -static -o "$OUT/$SDK/libatharv_eh.a" "$B/engine.o"
}

build_one iphoneos
build_one iphonesimulator
build_eh iphoneos
build_eh iphonesimulator

# Guard: hardware bounds-check/signal support must NOT be compiled in (see scripts/wamr_flags.cmake).
for SDK in iphoneos iphonesimulator; do
  if nm "$OUT/$SDK/libvmlib.a" 2>/dev/null | grep -q " T _os_thread_signal_init"; then
    echo "error: $SDK libvmlib.a still contains hardware bounds-check support"; exit 1
  fi
done

cp "$SRC"/core/iwasm/include/*.h "$OUT/include/"
[ -f "$OUT/include/wasm_export.h" ] || { echo "error: wasm_export.h not found"; exit 1; }
cp "$SRC/LICENSE" "$OUT/LICENSE" 2>/dev/null || true
echo "$STAMP" > "$OUT/.version"
ls -la "$OUT" "$OUT/iphoneos" "$OUT/iphonesimulator"
