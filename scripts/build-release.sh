#!/bin/bash
# Build a release .app bundle into dist/. Unsigned by default; never ad-hoc signs.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP="dist/Ngotak.app"
PLIST_SRC="Resources/Info.plist"
ICON_SRC="Resources/Ngotak.icns"
BIN=".build/release/Ngotak"

note() { echo "==> $*"; }
die() { echo "error: $*" >&2; exit 1; }
plist_get() { plutil -extract "$2" raw -o - "$1" 2>/dev/null; }

# --- dirty tree guard -------------------------------------------------------
if [ -n "$(git status --porcelain)" ]; then
  if [ "${NGOTAK_ALLOW_DIRTY:-0}" != "1" ]; then
    echo "error: refusing to build: working tree is dirty." >&2
    git status --porcelain | sed 's/^/  /' >&2
    echo "Commit or stash the changes, or set NGOTAK_ALLOW_DIRTY=1 to build anyway." >&2
    exit 1
  fi
  echo "==> warning: building from a dirty tree (NGOTAK_ALLOW_DIRTY=1)"
fi

# --- version ----------------------------------------------------------------
VERSION="${NGOTAK_VERSION:-$(plist_get "$PLIST_SRC" CFBundleShortVersionString)}"
[ -n "$VERSION" ] || die "could not read CFBundleShortVersionString from $PLIST_SRC"
case "$VERSION" in
  [0-9]*) ;;
  *) die "invalid version '$VERSION' (must start with a digit)" ;;
esac
case "$VERSION" in
  *[!0-9A-Za-z._-]*) die "invalid version '$VERSION' (use letters, digits, dot, dash, underscore)" ;;
esac

# --- build ------------------------------------------------------------------
note "Building Ngotak $VERSION (release)"
swift build -c release
[ -x "$BIN" ] || die "build output not found at $BIN"

# --- assemble in a clean staging dir ---------------------------------------
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ngotak-release.XXXXXX")"
cleanup() { rm -rf "$STAGE_DIR"; }
trap cleanup EXIT

STAGE_APP="$STAGE_DIR/Ngotak.app"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"
cp "$BIN" "$STAGE_APP/Contents/MacOS/Ngotak"
chmod +x "$STAGE_APP/Contents/MacOS/Ngotak"
cp "$PLIST_SRC" "$STAGE_APP/Contents/Info.plist"
if [ -f "$ICON_SRC" ]; then
  cp "$ICON_SRC" "$STAGE_APP/Contents/Resources/Ngotak.icns"
fi

# NGOTAK_VERSION rewrites only the packaged copy; Resources/Info.plist is untouched.
plutil -replace CFBundleShortVersionString -string "$VERSION" \
  "$STAGE_APP/Contents/Info.plist"

# --- validate staged bundle -------------------------------------------------
plutil -lint "$STAGE_APP/Contents/Info.plist" >/dev/null \
  || die "Info.plist failed plutil -lint"

MIN_OS="$(plist_get "$STAGE_APP/Contents/Info.plist" LSMinimumSystemVersion)"
[ -n "$MIN_OS" ] || die "LSMinimumSystemVersion missing from Info.plist"

LIPO_INFO="$(lipo -info "$STAGE_APP/Contents/MacOS/Ngotak")"
note "$LIPO_INFO"
note "Minimum macOS: $MIN_OS"

# --- sign (only when an identity is provided) -------------------------------
SIGNED=0
if [ -n "${NGOTAK_SIGN_IDENTITY:-}" ]; then
  [ -f scripts/sign-app.sh ] \
    || die "NGOTAK_SIGN_IDENTITY is set but scripts/sign-app.sh does not exist"
  note "Signing with identity: $NGOTAK_SIGN_IDENTITY"
  if [ -x scripts/sign-app.sh ]; then
    NGOTAK_APP="$STAGE_APP" scripts/sign-app.sh
  else
    NGOTAK_APP="$STAGE_APP" bash scripts/sign-app.sh
  fi
  codesign --verify --strict --verbose=2 "$STAGE_APP"
  SIGNED=1
else
  cat <<'EOF'
==> UNSIGNED — development artifact
    This bundle has no code signature. Gatekeeper will reject it and it must
    not be distributed. Set NGOTAK_SIGN_IDENTITY to sign via scripts/sign-app.sh.
EOF
fi

# --- replace dist only with a fully built bundle ----------------------------
mkdir -p dist
rm -rf "$APP"
mv "$STAGE_APP" "$APP"

# --- record build facts -----------------------------------------------------
BUILD_INFO="dist/Ngotak-$VERSION.build.txt"
{
  echo "version: $VERSION"
  echo "built: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo "commit: $(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
  echo "signed: $([ "$SIGNED" -eq 1 ] && echo yes || echo no)"
  echo "identity: ${NGOTAK_SIGN_IDENTITY:-none}"
  echo "arch: $LIPO_INFO"
  echo "minimum macOS: $MIN_OS"
} > "$BUILD_INFO"

note "Built $APP"
note "Artifact size: $(du -sh "$APP" | awk '{print $1}')"
note "Build info: $BUILD_INFO"
