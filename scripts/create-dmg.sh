#!/bin/bash
# Package a built .app into a compressed DMG using only stock macOS tools.
# Usage: scripts/create-dmg.sh [path/to/Ngotak.app]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP="${1:-dist/Ngotak.app}"
note() { echo "==> $*"; }
die() { echo "error: $*" >&2; exit 1; }

[ -d "$APP" ] || die "app bundle not found: $APP"
[ -f "$APP/Contents/Info.plist" ] || die "missing $APP/Contents/Info.plist"
[ -d "$APP/Contents/MacOS" ] || die "missing $APP/Contents/MacOS"

VERSION="${NGOTAK_VERSION:-$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist" 2>/dev/null || true)}"
[ -n "$VERSION" ] || die "could not read CFBundleShortVersionString from $APP"

case "$VERSION" in
  *[!0-9A-Za-z._-]*) die "invalid version '$VERSION' for a DMG filename" ;;
esac

OUT="dist/Ngotak-$VERSION.dmg"

if [ -e "$OUT" ] && [ "${NGOTAK_FORCE_DMG:-0}" != "1" ]; then
  die "$OUT already exists; refusing to overwrite (set NGOTAK_FORCE_DMG=1 to replace it)"
fi

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/ngotak-dmg.XXXXXX")"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

note "Staging $APP"
ditto "$APP" "$STAGE/Ngotak.app"
ln -s /Applications "$STAGE/Applications"
if [ -f INSTALLATION.md ]; then
  cp INSTALLATION.md "$STAGE/Install Ngotak.txt"
fi

mkdir -p dist
note "Creating $OUT"
hdiutil create \
  -volname "Ngotak $VERSION" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$OUT"

# --- signing ----------------------------------------------------------------
if [ -n "${NGOTAK_SIGN_IDENTITY:-}" ]; then
  note "Signing DMG with identity: $NGOTAK_SIGN_IDENTITY"
  codesign --force --timestamp --sign "$NGOTAK_SIGN_IDENTITY" "$OUT"
  codesign --verify --verbose=2 "$OUT"
else
  note "DMG is UNSIGNED (NGOTAK_SIGN_IDENTITY not set) — development artifact"
fi

# --- verify -----------------------------------------------------------------
note "Verifying $OUT"
hdiutil verify "$OUT"

note "Created $OUT"
note "Artifact size: $(du -sh "$OUT" | awk '{print $1}')"
