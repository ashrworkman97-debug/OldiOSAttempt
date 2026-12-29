#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/OldiOSAttempt.app"
MACOS="$APP/Contents/MacOS"
FRAMEWORKS="$APP/Contents/Frameworks"

rm -rf "$APP"
mkdir -p "$MACOS" "$APP/Contents/Resources" "$FRAMEWORKS"

swiftc -parse-as-library -target x86_64-apple-macosx10.15 \
  -framework AppKit -framework CoreGraphics \
  "$ROOT"/Sources/OldiOSAttempt/*.swift \
  -o "$MACOS/OldiOSAttempt"

if [[ -n "${QEMU_IOS_DYLIB:-}" ]]; then
  if [[ ! -f "$QEMU_IOS_DYLIB" ]]; then
    echo "QEMU_IOS_DYLIB does not point to a file: $QEMU_IOS_DYLIB" >&2
    exit 1
  fi
  cp "$QEMU_IOS_DYLIB" "$FRAMEWORKS/libqemu-arm.dylib"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>OldiOSAttempt</string>
  <key>CFBundleIdentifier</key><string>com.ashrworkman.oldiosattempt</string>
  <key>CFBundleName</key><string>OldiOSAttempt</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>10.15</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "Created: $APP"
