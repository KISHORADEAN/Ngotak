#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="dist/Ngotak.app"
SIGN_IDENTITY="${NGOTAK_SIGN_IDENTITY:-}"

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

if [ -n "$SIGN_IDENTITY" ]; then
  echo "==> Signing with Developer ID via scripts/sign-app.sh"
  NGOTAK_APP="$APP" scripts/sign-app.sh
else
  echo "==> Signing (ad-hoc, development only)"
  # Correct order for this bundle: the main executable first, then the .app.
  # No --deep, and no error swallowing: a failed sign must abort the build.
  codesign --force --sign - "$APP/Contents/MacOS/Ngotak"
  codesign --force --sign - "$APP"

  echo "WARNING: clearing quarantine and re-registering with LaunchServices are" >&2
  echo "WARNING: development conveniences only. Do not do this for artifacts you distribute." >&2
  xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
  LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true
  fi
fi

echo "Built $APP"
