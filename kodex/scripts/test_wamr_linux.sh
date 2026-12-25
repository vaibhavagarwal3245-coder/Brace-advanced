#!/bin/bash
# Real end-to-end test of ATHARVCode/Runtime/WasmRunner.c on Linux: real WAMR (built with the SAME flags as
# the iOS build, scripts/wamr_flags.cmake) executing real WASI programs. Needs clang with the wasm32 target,
# wasm-ld, cmake, gcc. This is a Linux test, NOT an iPad/simulator result.
# Usage: scripts/test_wamr_linux.sh [work-dir]
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/deps.env
W="${1:-build/wamr-linux-test}"; mkdir -p "$W"; W="$(cd "$W" && pwd)"; ROOT="$(pwd)"
[ -d "$W/src/.git" ] || git clone -q --depth 1 --branch "$WAMR_TAG" https://github.com/bytecodealliance/wasm-micro-runtime.git "$W/src"
mkdir -p "$W/cm"
cat > "$W/cm/CMakeLists.txt" <<CMAKE
cmake_minimum_required(VERSION 3.14)
project(atharv_wamr_linux C ASM)
set(WAMR_BUILD_PLATFORM "linux")
set(WAMR_BUILD_TARGET "$(uname -m | sed 's/x86_64/X86_64/; s/aarch64/AARCH64/; s/arm64/AARCH64/')")
include("$ROOT/scripts/wamr_flags.cmake")
set(WAMR_ROOT_DIR "$W/src")
include(\${WAMR_ROOT_DIR}/build-scripts/runtime_lib.cmake)
add_library(vmlib STATIC \${WAMR_RUNTIME_LIB_SOURCE})
CMAKE
cmake -S "$W/cm" -B "$W/cm/build" -DCMAKE_BUILD_TYPE=Release >"$W/cmake.log" 2>&1 || { cat "$W/cmake.log"; exit 1; }
grep -q "Hardware boundary check disabled" "$W/cmake.log" || { echo "error: WAMR was not configured with software bounds checks"; exit 1; }
cmake --build "$W/cm/build" -j4 >"$W/build.log" 2>&1 || { tail -30 "$W/build.log"; exit 1; }
if nm "$W/cm/build/libvmlib.a" | grep -q " T os_thread_signal_init"; then echo "error: hardware bounds-check support compiled in"; exit 1; fi
for p in hello exit7 trap stdin_echo loop; do
  clang --target=wasm32 -O1 -nostdlib -fuse-ld=lld -Wl,--no-entry -Wl,--export=_start -Itests/wamr \
        -o "$W/$p.wasm" "tests/wamr/$p.c"
done
# Newer wasm features that current clang (and the bundled YoWASP clang 21) enable by default.
clang --target=wasm32 -O1 -nostdlib -fuse-ld=lld -Wl,--no-entry -Wl,--export=_start -Itests/wamr \
      -mbulk-memory -mnontrapping-fptoint -msign-ext -mmultivalue -mreference-types \
      -o "$W/features.wasm" tests/wamr/features.c
# The <sqlite3.h> that C/C++ programs get is taken verbatim from ClangToolchain.swift.
mkdir -p "$W/inc"
python3 - "$ROOT/ATHARVCode/Runtime/ClangToolchain.swift" "$W/inc/sqlite3.h" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
m = re.search(r'BEGIN-SQLITE3-HEADER\s*static let sqliteHeader = #"""\n(.*?)\n"""#\s*// END-SQLITE3-HEADER', src, re.S)
assert m, "sqlite3.h shim markers not found in ClangToolchain.swift"
open(sys.argv[2], "w").write(m.group(1) + "\n")
PY
for p in sql_write sql_read sql_badptr; do
  clang --target=wasm32 -O1 -mbulk-memory -nostdlib -fuse-ld=lld -Wl,--no-entry -Wl,--export=_start -Wall -Itests/wamr \
        -Itests/wamr/libc -I"$W/inc" -o "$W/$p.wasm" "tests/wamr/$p.c"
done
gcc -Wall -Wextra -Wno-unused-parameter -g -I"$W/src/core/iwasm/include" -IATHARVCode/Runtime \
    -o "$W/harness" tests/wamr/harness.c ATHARVCode/Runtime/WasmRunner.c ATHARVCode/Runtime/BraceHost.c ATHARVCode/Runtime/BraceDisplay.c "$W/cm/build/libvmlib.a" -lpthread -lm -lsqlite3
"$W/harness" "$W"

# SQL connector: C writes, Python (the same database file) verifies and adds a row, C reads it back.
export KODEX_TEST_DIR="$W/sqldir"; rm -rf "$KODEX_TEST_DIR"; mkdir -p "$KODEX_TEST_DIR"
"$W/harness" "$W" sql_write "write done" | tee "$W/sql_write.out"
grep -q "changes=1 rowid=3" "$W/sql_write.out" && grep -q "rows=3 max\*100=950" "$W/sql_write.out" \
  && grep -q "name=Ada;name=Linus;name=Grace;" "$W/sql_write.out" && grep -q "err:.*syntax error" "$W/sql_write.out" \
  || { echo "error: C SQL connector output wrong"; exit 1; }
python3 - "$KODEX_TEST_DIR/kodex_test.db" <<'PY'
import sqlite3, sys
db = sqlite3.connect(sys.argv[1])
rows = db.execute("select name, score from people order by id").fetchall()
assert rows == [("Ada", 9.5), ("Linus", 7.25), ("Grace", 8.0)], rows
db.execute("insert into people(name, score) values ('Guido', 7.0)"); db.commit(); db.close()
print("python sees the rows written by C and added one more")
PY
"$W/harness" "$W" sql_read "names:Ada,Linus,Grace,Guido, count=4"
# Bad guest pointers: WAMR traps the guest ("out of bounds memory access"); the host must survive.
if "$W/harness" "$W" sql_badptr "survived" >"$W/badptr.out" 2>&1; then echo "error: hostile pointers were accepted"; exit 1; fi
grep -q "out of bounds memory access" "$W/badptr.out" || { cat "$W/badptr.out"; echo "error: hostile pointer did not trap the guest"; exit 1; }
"$W/harness" "$W" sql_read "count=4" >/dev/null   # host still healthy afterwards
echo "SQL connector (C <-> Python, one database file): OK"
