#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${NGOTAK_APP:-dist/Ngotak.app}"
ID="${NGOTAK_SIGN_IDENTITY:-}"
TEAM_ID="${NGOTAK_TEAM_ID:-}"
ENTITLEMENTS="${NGOTAK_ENTITLEMENTS:-Resources/Ngotak.entitlements}"

usage() {
  cat <<'EOF'
Usage: scripts/sign-app.sh

Signs an already-built Ngotak.app with a Developer ID Application identity
(hardened runtime + secure timestamp). It does not notarize or staple.

Build the bundle first:  ./build.sh

Environment variables:
  NGOTAK_SIGN_IDENTITY  required  Exact codesigning identity name, e.g.
                                  "Developer ID Application: Your Name (TEAMID1234)"
  NGOTAK_TEAM_ID        optional  Expected Team ID, verified after signing
  NGOTAK_ENTITLEMENTS   optional  Default: Resources/Ngotak.entitlements
  NGOTAK_APP            optional  Default: dist/Ngotak.app

Requires an Apple Developer Program account and a "Developer ID Application"
certificate in the keychain. See scripts/README-signing.md.
EOF
}

fail() {
  echo "error: $*" >&2
  exit 1
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  usage
  exit 0
fi

# --- Preflight --------------------------------------------------------------

if [ -z "$ID" ]; then
  echo "error: NGOTAK_SIGN_IDENTITY is not set." >&2
  usage >&2
  exit 2
fi

[ -d "$APP" ] || fail "app bundle not found at $APP (run ./build.sh first)"
[ -f "$APP/Contents/Info.plist" ] || fail "$APP/Contents/Info.plist is missing"
[ -f "$APP/Contents/MacOS/Ngotak" ] || fail "$APP/Contents/MacOS/Ngotak is missing"
[ -f "$ENTITLEMENTS" ] || fail "entitlements file not found at $ENTITLEMENTS (set NGOTAK_ENTITLEMENTS to override)"
command -v xcrun >/dev/null 2>&1 || fail "xcrun not found; install the Xcode command line tools with: xcode-select --install"

IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
if ! printf '%s\n' "$IDENTITIES" | grep -Fq "$ID"; then
  fail "codesigning identity not found: $ID (install a Developer ID Application certificate; see scripts/README-signing.md)"
fi

MAIN_EXE="$APP/Contents/MacOS/Ngotak"

# --- Sign nested Mach-O first, then the main executable, then the bundle ----

echo "==> Signing embedded Mach-O files"
while IFS= read -r -d '' candidate; do
  [ "$candidate" = "$MAIN_EXE" ] && continue
  if file -b "$candidate" | grep -q 'Mach-O'; then
    echo "    $candidate"
    codesign --force --options runtime --timestamp --sign "$ID" "$candidate"
  fi
done < <(find "$APP/Contents" -type f -print0)

echo "==> Signing main executable"
codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$ID" "$MAIN_EXE"

echo "==> Signing app bundle"
codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$ID" "$APP"

# --- Verify -----------------------------------------------------------------

echo "==> Verifying signature"
codesign --verify --strict --verbose=2 "$APP"

DETAILS="$(codesign -d --verbose=4 "$APP" 2>&1)"
printf '%s\n' "$DETAILS"

printf '%s\n' "$DETAILS" | grep -Eq '^flags=.*runtime' \
  || fail "hardened runtime flag is missing from the signature"

if [ -n "$TEAM_ID" ]; then
  printf '%s\n' "$DETAILS" | grep -Fq "TeamIdentifier=$TEAM_ID" \
    || fail "TeamIdentifier does not match NGOTAK_TEAM_ID ($TEAM_ID)"
else
  printf '%s\n' "$DETAILS" | grep -Eq '^TeamIdentifier=[A-Z0-9]+$' \
    || fail "TeamIdentifier is not set in the signature"
fi

echo "==> Gatekeeper assessment (spctl)"
if spctl -a -vv --type execute "$APP"; then
  echo "Gatekeeper accepted the app."
else
  echo "note: spctl rejected the app. That is expected until it is notarized and the" >&2
  echo "note: notarization ticket is stapled; signing alone is not enough." >&2
fi

echo "Signed $APP with $ID"
