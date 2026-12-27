#!/bin/bash
# Fetches the pinned LLVM runtime sources and builds Toolchain/eh/*.a (C++ exception support).
# Needs node and git. Run fetch_clang_toolchain.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/deps.env

DEST="ATHARVCode/Toolchain/eh"
STAMP="${YOWASP_CLANG_VERSION}-${LLVM_RUNTIME_COMMIT}-$(cat scripts/build_eh_runtime.mjs | git hash-object --stdin)"
if [ "$(cat "$DEST/.version" 2>/dev/null)" = "$STAMP" ] && node scripts/check_eh_libs.mjs; then
  echo "Exception runtime already built."; exit 0
fi
SRC="build/llvm-runtime"
rm -rf "$SRC" "$DEST"
git init -q "$SRC"
git -C "$SRC" remote add origin https://github.com/llvm/llvm-project.git
git -C "$SRC" sparse-checkout set libunwind libcxxabi libcxx/src libc/shared libc/src/__support libc/include libc/hdr
git -C "$SRC" fetch -q --depth 1 --filter=blob:none origin "$LLVM_RUNTIME_COMMIT"
git -C "$SRC" checkout -q FETCH_HEAD
node scripts/build_eh_runtime.mjs "$SRC" "$DEST"
node scripts/check_eh_libs.mjs
cp "$SRC/libcxx/LICENSE.TXT" "$DEST/LICENSE.TXT" 2>/dev/null || true
echo "$STAMP" > "$DEST/.version"
