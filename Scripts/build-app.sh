#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"

cd "$ROOT"

if [[ ! -f "Resources/Info.plist" ]]; then
    echo "Resources/Info.plist not found" >&2
    exit 1
fi

# Extra flags for restricted environments, e.g.:
# SWIFTPM_FLAGS="--disable-sandbox --scratch-path .build" ./Scripts/build-app.sh
EXTRA_FLAGS=()
if [[ -n "${SWIFTPM_FLAGS:-}" ]]; then
    read -r -a EXTRA_FLAGS <<< "$SWIFTPM_FLAGS"
fi

swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}"

BIN_DIR="$(swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}" --show-bin-path)"
APP="$ROOT/build/DeepSeekBalance.app"

# Only the build directory inside the package may be deleted.
if [[ "$APP" != "$ROOT/build/DeepSeekBalance.app" ]]; then
    echo "Unexpected build path: $APP" >&2
    exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/DeepSeekBalance" "$APP/Contents/MacOS/DeepSeekBalance"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP" >/dev/null

echo "Built: $APP"
echo "Run:  open \"$APP\""
