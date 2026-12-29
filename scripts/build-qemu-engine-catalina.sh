#!/bin/bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This engine build must run on macOS." >&2
  exit 1
fi
if [[ "$(uname -m)" != "x86_64" ]]; then
  echo "This script targets the Intel x86_64 Catalina Mac; run it on an Intel Mac." >&2
  exit 1
fi

QEMU_DIR="${1:-}"
BUILD_DIR="${2:-}"
if [[ -z "$QEMU_DIR" || ! -f "$QEMU_DIR/scripts/configure-patched-ffmpeg" ]]; then
  echo "Usage: $0 /path/to/qemu-ios [build-directory]" >&2
  exit 2
fi
QEMU_DIR="$(cd "$QEMU_DIR" && pwd)"
BUILD_DIR="${BUILD_DIR:-$QEMU_DIR/build-catalina-x86_64}"
mkdir -p "$BUILD_DIR"
BUILD_DIR="$(cd "$BUILD_DIR" && pwd)"

for tool in clang ninja meson pkg-config jq python3 lipo otool; do
  command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done
pkg-config --exists glib-2.0 pixman-1 || {
  echo "GLib and pixman development packages must be available through pkg-config." >&2
  exit 1
}

export MACOSX_DEPLOYMENT_TARGET=10.15
export CFLAGS="${CFLAGS:-} -mmacosx-version-min=10.15"
export CXXFLAGS="${CXXFLAGS:-} -mmacosx-version-min=10.15"
export LDFLAGS="${LDFLAGS:-} -mmacosx-version-min=10.15"

if [[ ! -f "$BUILD_DIR/build.ninja" ]]; then
  echo "Configuring a fresh x86_64 Catalina-targeted QEMU build in $BUILD_DIR"
  (cd "$BUILD_DIR" && "$QEMU_DIR/scripts/configure-patched-ffmpeg")
else
  if ! grep -q -- '-mmacosx-version-min=10.15' "$BUILD_DIR/build.ninja"; then
    echo "Existing build directory was not configured with the Catalina target: $BUILD_DIR" >&2
    echo "Use a fresh build directory or remove this one and rerun." >&2
    exit 1
  fi
fi

DYLIB_SCRIPT="$QEMU_DIR/contrib/macos-app/make-dylib-macos.sh"
if grep -q -- '-mmacosx-version-min=12.0' "$DYLIB_SCRIPT"; then
  if [[ ! -f "$DYLIB_SCRIPT.catalina-backup" ]]; then
    cp "$DYLIB_SCRIPT" "$DYLIB_SCRIPT.catalina-backup"
  fi
  python3 - "$DYLIB_SCRIPT" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
source = path.read_text()
old = "-mmacosx-version-min=12.0"
new = '-mmacosx-version-min="${MACOSX_DEPLOYMENT_TARGET:-10.15}"'
if source.count(old) != 1:
    raise SystemExit(f"Expected exactly one deployment-target flag in {path}")
path.write_text(source.replace(old, new))
PY
elif ! grep -q -- 'mmacosx-version-min="${MACOSX_DEPLOYMENT_TARGET:-10.15}"' "$DYLIB_SCRIPT"; then
  echo "Upstream dylib script has an unrecognized deployment-target setting; inspect it before patching." >&2
  exit 1
fi

echo "Building QEMU and relinking libqemu-arm.dylib…"
(cd "$BUILD_DIR" && ninja qemu-system-arm)
"$DYLIB_SCRIPT" "$BUILD_DIR"

DYLIB="$BUILD_DIR/libqemu-arm.dylib"
arches="$(lipo -archs "$DYLIB")"
[[ " $arches " == *" x86_64 "* ]] || {
  echo "Engine is missing its Intel x86_64 slice: $arches" >&2
  exit 1
}
minimum="$(otool -l "$DYLIB" | awk '
  /cmd LC_BUILD_VERSION/ { kind="build"; next }
  /cmd LC_VERSION_MIN_MACOSX/ { kind="legacy"; next }
  kind == "build" && /minos / { print $2; exit }
  kind == "legacy" && /version / { print $2; exit }
')"
[[ "$minimum" == "10.15" ]] || {
  echo "Expected engine minimum macOS 10.15, got: ${minimum:-unknown}" >&2
  exit 1
}
echo "PASS: $DYLIB — Intel x86_64, minimum macOS $minimum"
echo "Set QEMU_IOS_DYLIB=$DYLIB when running build.sh to bundle it."
