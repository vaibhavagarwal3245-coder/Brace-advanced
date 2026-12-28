#!/bin/bash
# Unpacks NumPy (official iOS wheel) and, if built, pandas into the bundled "app" folder.
# Usage: add_numeric_packages.sh iphoneos|iphonesimulator <dir with pandas wheels>
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$1"; WHEELS="${2:-}"
APP=ATHARVCode/Resources/app
# Remove the other SDK's binaries first; only the two checked-in scripts stay.
find "$APP" -mindepth 1 -maxdepth 1 ! -name atharv_runner.py ! -name brace_graphics.py ! -name brace3d.py -exec rm -rf {} +
TAG="arm64_${SDK}"
python3 -m pip download --no-deps --only-binary=:all: --python-version 3.14 --implementation cp --abi cp314 \
  --platform "ios_17_0_${TAG}" numpy==2.6.0rc1 -d "build/wheels-$SDK"
python3 -m pip download --no-deps --only-binary=:all: python-dateutil==2.9.0.post0 six==1.17.0 -d "build/wheels-$SDK"
for wheel in "build/wheels-$SDK"/*.whl; do unzip -qo "$wheel" -d "$APP"; done
PANDAS=$(find "${WHEELS:-/nonexistent}" -name "pandas-*${TAG}.whl" 2>/dev/null | head -1 || true)
if [ -n "$PANDAS" ]; then unzip -qo "$PANDAS" -d "$APP"; echo "pandas bundled: $PANDAS"
else echo "::warning::pandas wheel for $SDK not available; building without pandas"; fi
# Test suites are large and not needed on the iPad.
find "$APP" -type d -name tests -prune -exec rm -rf {} +
du -sh "$APP"
