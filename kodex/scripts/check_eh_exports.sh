#!/bin/bash
# The exception engine must define exactly these two public symbols: any other one can collide with, or be
# silently merged into, the fast interpreter. Works on Mach-O (iOS) and ELF (Linux tests).
# usage: check_eh_exports.sh <engine.o>
set -euo pipefail
OBJECT="$1"
WANT="atharv_eh_wasm_request_stop atharv_eh_wasm_run"
# -g external symbols only; drop undefined ones; strip Mach-O's leading underscore.
GOT=$(nm -g "$OBJECT" | awk 'NF >= 3 && $(NF-1) != "U" {print $NF}' | sed 's/^_//' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')
if [ "$GOT" != "$WANT" ]; then
  echo "error: exception engine public symbols are wrong"
  echo "  expected: $WANT"
  echo "  found:    $GOT"
  nm -g "$OBJECT" | awk 'NF >= 3 && $(NF-1) != "U"'
  if [ "$(uname)" = Darwin ]; then nm -m "$OBJECT" | grep -v undefined | grep ' external '; xcrun clang --version; fi
  exit 1
fi
echo "exception engine exports OK: $GOT"
