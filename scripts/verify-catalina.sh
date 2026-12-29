#!/bin/bash
set -euo pipefail

APP="${1:-build/OldiOSAttempt.app}"
[[ -d "$APP" ]] || { echo "App bundle not found: $APP" >&2; exit 1; }
count=0

version_at_most_1015() {
  awk -F. -v v="$1" 'BEGIN {
    split(v, a, ".")
    if (a[1] < 10 || (a[1] == 10 && a[2] <= 15)) exit 0
    exit 1
  }'
}

while IFS= read -r -d '' candidate; do
  description="$(file -b "$candidate")"
  [[ "$description" == *"Mach-O"* ]] || continue
  count=$((count + 1))

  arches="$(lipo -archs "$candidate" 2>/dev/null || true)"
  [[ " $arches " == *" x86_64 "* ]] || {
    echo "Missing x86_64 slice: $candidate ($arches)" >&2
    exit 1
  }

  minimum="$(otool -l "$candidate" | awk '
    /cmd LC_BUILD_VERSION/ { kind="build"; next }
    /cmd LC_VERSION_MIN_MACOSX/ { kind="legacy"; next }
    kind == "build" && /minos / { print $2; exit }
    kind == "legacy" && /version / { print $2; exit }
  ')"
  [[ -n "$minimum" ]] || {
    echo "Could not read macOS deployment target: $candidate" >&2
    exit 1
  }
  version_at_most_1015 "$minimum" || {
    echo "Not Catalina-compatible: $candidate targets macOS $minimum" >&2
    exit 1
  }
  echo "PASS: $candidate — x86_64, minimum macOS $minimum"
done < <(find "$APP" -type f -print0)

(( count > 0 )) || { echo "No Mach-O binaries found in $APP" >&2; exit 1; }
echo "Verified $count Mach-O file(s) for Intel Catalina."
