#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/OldiOSAttempt.app"
MACOS="$APP/Contents/MacOS"

mkdir -p "$MACOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

swiftc -target x86_64-apple-macosx10.15 \
  -framework AppKit \
  "$ROOT"/Sources/OldiOSAttempt/*.swift \
  -o "$MACOS/OldiOSAttempt"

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
