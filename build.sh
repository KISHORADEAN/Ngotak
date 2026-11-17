#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="dist/Ngotak.app"

echo "==> Building Ngotak ($CONFIG)"
swift build -c "$CONFIG"

BIN=".build/$CONFIG/Ngotak"
if [ ! -f "$BIN" ]; then
  echo "Build output not found at $BIN" >&2
  exit 1
fi

echo "==> Packaging $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Ngotak"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [ -f Resources/Ngotak.icns ]; then
  cp Resources/Ngotak.icns "$APP/Contents/Resources/Ngotak.icns"
fi

echo "==> Signing (ad-hoc)"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

# Keep Gatekeeper/LaunchServices happy for a locally built, unsigned bundle.
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true
fi

echo "Built $APP"
