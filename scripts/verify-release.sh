#!/bin/bash
# Verify a built Ngotak release artifact.
#
# Usage:
#   scripts/verify-release.sh [dist/Ngotak-1.3.dmg]
#
# Exit codes: 0 = all required checks passed, 1 = a check failed.
#
# In development mode (unsigned app) signature checks are reported as SKIPPED
# and the script still exits 0. Set NGOTAK_REQUIRE_SIGNED=1 to make a missing
# Developer ID signature, hardened runtime, notarization ticket or Gatekeeper
# acceptance a hard failure. Release builds must use NGOTAK_REQUIRE_SIGNED=1.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP="${NGOTAK_APP:-dist/Ngotak.app}"
DMG="${1:-}"
REQUIRE_SIGNED="${NGOTAK_REQUIRE_SIGNED:-0}"

failures=0
pass() { printf '  PASS  %s\n' "$*"; }
fail() { printf '  FAIL  %s\n' "$*"; failures=$((failures + 1)); }
skip() { printf '  SKIP  %s\n' "$*"; }
head_() { printf '\n== %s\n' "$*"; }

plist() { plutil -extract "$1" raw -o - "$APP/Contents/Info.plist" 2>/dev/null; }

# ---------------------------------------------------------------- bundle ----
head_ "App bundle: $APP"
if [ ! -d "$APP" ]; then
  fail "app bundle not found (run scripts/build-release.sh first)"
  exit 1
fi

[ -f "$APP/Contents/Info.plist" ] && pass "Info.plist present" || fail "Info.plist missing"
[ -x "$APP/Contents/MacOS/Ngotak" ] && pass "executable present and executable" \
  || fail "Contents/MacOS/Ngotak missing or not executable"

if plutil -lint "$APP/Contents/Info.plist" >/dev/null 2>&1; then
  pass "Info.plist parses"
else
  fail "Info.plist does not parse"
fi

VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
BUNDLE_ID="$(plist CFBundleIdentifier)"
MIN_OS="$(plist LSMinimumSystemVersion)"
EXEC_NAME="$(plist CFBundleExecutable)"

[ -n "$VERSION" ] && pass "CFBundleShortVersionString = $VERSION" || fail "version missing"
[ -n "$BUILD" ] && pass "CFBundleVersion = $BUILD" || fail "build number missing"
[ -n "$BUNDLE_ID" ] && pass "CFBundleIdentifier = $BUNDLE_ID" || fail "bundle identifier missing"
[ -n "$MIN_OS" ] && pass "LSMinimumSystemVersion = $MIN_OS" || fail "minimum system version missing"
[ "$EXEC_NAME" = "Ngotak" ] && pass "CFBundleExecutable = Ngotak" || fail "CFBundleExecutable is '$EXEC_NAME'"

case "$VERSION" in
  [0-9]*) pass "version starts with a digit" ;;
  *) fail "version '$VERSION' does not start with a digit" ;;
esac

if [ -f "$APP/Contents/Resources/Ngotak.icns" ]; then
  pass "app icon bundled"
else
  fail "Resources/Ngotak.icns missing from bundle"
fi

# ---------------------------------------------------------- architecture ----
head_ "Architecture"
ARCHS="$(lipo -archs "$APP/Contents/MacOS/Ngotak" 2>/dev/null || true)"
[ -n "$ARCHS" ] && pass "Mach-O archs: $ARCHS" || fail "could not read Mach-O architectures"
case " $ARCHS " in
  *" arm64 "*) pass "arm64 supported" ;;
  *) fail "arm64 missing (Apple Silicon cannot run this build)" ;;
esac
if [ "${NGOTAK_REQUIRE_UNIVERSAL:-0}" = "1" ]; then
  case " $ARCHS " in
    *" x86_64 "*) pass "x86_64 supported (universal)" ;;
    *) fail "x86_64 missing but NGOTAK_REQUIRE_UNIVERSAL=1" ;;
  esac
fi

# ------------------------------------------------------------ signature -----
head_ "Code signature"
SIG_INFO="$(codesign -dvv "$APP" 2>&1 || true)"
ADHOC=0
grep -q '^Signature=adhoc$' <<<"$SIG_INFO" && ADHOC=1

if [ "$ADHOC" -eq 1 ]; then
  if [ "$REQUIRE_SIGNED" = "1" ]; then
    fail "app is ad-hoc signed (release builds need a Developer ID signature)"
  else
    skip "ad-hoc signature — development artifact"
  fi
elif codesign --verify --strict --verbose=2 "$APP" >/dev/null 2>&1; then
  pass "code signature verifies (strict)"
  if grep -q '^Authority=Developer ID Application' <<<"$SIG_INFO"; then
    pass "signed with Developer ID Application"
  else
    fail "not signed with a Developer ID Application certificate"
  fi
  TEAM="$(sed -n 's/^TeamIdentifier=//p' <<<"$SIG_INFO")"
  [ -n "$TEAM" ] && [ "$TEAM" != "not set" ] && pass "TeamIdentifier = $TEAM" \
    || fail "TeamIdentifier not set"

  if grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' <<<"$SIG_INFO"; then
    pass "hardened runtime enabled"
  else
    fail "hardened runtime NOT enabled"
  fi

  if grep -q 'get-task-allow' <<<"$(codesign -d --entitlements - "$APP" 2>/dev/null || true)"; then
    fail "get-task-allow is present in the signature (debug entitlement)"
  else
    pass "get-task-allow absent"
  fi

  if xcrun stapler validate "$APP" >/dev/null 2>&1; then
    pass "notarization ticket stapled and valid"
  elif [ "$REQUIRE_SIGNED" = "1" ]; then
    fail "no valid stapled notarization ticket"
  else
    skip "not notarized yet"
  fi

  if spctl -a -vv --type execute "$APP" >/dev/null 2>&1; then
    pass "Gatekeeper accepts the app"
  elif [ "$REQUIRE_SIGNED" = "1" ]; then
    fail "Gatekeeper rejects the app"
  else
    skip "Gatekeeper rejects (expected before notarization)"
  fi
else
  fail "code signature does not verify"
fi

# --------------------------------------------- nested Mach-O signatures -----
head_ "Embedded code"
NESTED_BAD=0
while IFS= read -r -d '' candidate; do
  case "$candidate" in "$APP/Contents/MacOS/Ngotak") continue ;; esac
  if file -b "$candidate" | grep -q 'Mach-O'; then
    if codesign --verify --strict "$candidate" >/dev/null 2>&1; then
      pass "signed: ${candidate#"$APP/"}"
    else
      fail "unsigned or invalid: ${candidate#"$APP/"}"
      NESTED_BAD=1
    fi
  fi
done < <(find "$APP/Contents" -type f -print0)
[ "$NESTED_BAD" -eq 0 ] && pass "no invalid embedded Mach-O files"

# ---------------------------------------------------------------- DMG -------
if [ -n "$DMG" ]; then
  head_ "Disk image: $DMG"
  if [ ! -f "$DMG" ]; then
    fail "DMG not found"
  else
    hdiutil verify "$DMG" >/dev/null 2>&1 && pass "DMG checksum verifies" || fail "DMG is corrupt"

    DMG_SIG="$(codesign -dvv "$DMG" 2>&1 || true)"
    if [ "$REQUIRE_SIGNED" = "1" ]; then
      codesign --verify --strict "$DMG" >/dev/null 2>&1 \
        && pass "DMG signature verifies (strict)" || fail "DMG is not signed"
      grep -q '^Timestamp=' <<<"$DMG_SIG" \
        && pass "DMG has a secure timestamp" || fail "DMG has no secure timestamp"
    elif codesign --verify --strict "$DMG" >/dev/null 2>&1; then
      pass "DMG signature verifies"
    else
      skip "DMG is unsigned (development artifact)"
    fi

    MNT="$(mktemp -d "${TMPDIR:-/tmp}/ngotak-verify.XXXXXX")"
    if hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$MNT" >/dev/null 2>&1; then
      [ -d "$MNT/Ngotak.app" ] && pass "Ngotak.app present in DMG" || fail "Ngotak.app missing from DMG"
      [ -L "$MNT/Applications" ] && pass "Applications shortcut present" \
        || fail "Applications shortcut missing"
      if [ -d "$MNT/Ngotak.app" ]; then
        if [ "$ADHOC" -eq 1 ]; then
          skip "unsigned development app inside DMG (no signature to verify)"
        elif codesign --verify --strict "$MNT/Ngotak.app" >/dev/null 2>&1; then
          pass "app inside DMG keeps a valid signature"
        else
          fail "app inside DMG has an invalid signature"
        fi
        if [ "$REQUIRE_SIGNED" = "1" ]; then
          xcrun stapler validate "$MNT/Ngotak.app" >/dev/null 2>&1 \
            && pass "ticket present inside DMG" || fail "no stapled ticket inside DMG"
        fi
      fi
      hdiutil detach "$MNT" >/dev/null 2>&1 || true
    else
      fail "could not mount DMG"
    fi
    rmdir "$MNT" 2>/dev/null || true
  fi
fi

# ------------------------------------------------------------ checksums -----
head_ "Checksums"
mkdir -p dist
( cd dist && shasum -a 256 Ngotak.app/Contents/MacOS/Ngotak >/dev/null 2>&1 ) \
  || true
ARTIFACTS=()
[ -f "$APP/Contents/MacOS/Ngotak" ] && ARTIFACTS+=("$APP/Contents/MacOS/Ngotak")
[ -n "$DMG" ] && [ -f "$DMG" ] && ARTIFACTS+=("$DMG")
for zip in dist/Ngotak-*.zip; do [ -f "$zip" ] && ARTIFACTS+=("$zip"); done
if [ "${#ARTIFACTS[@]}" -gt 0 ]; then
  ( cd "$ROOT" && shasum -a 256 "${ARTIFACTS[@]}" > dist/SHA256SUMS.txt )
  cat dist/SHA256SUMS.txt | sed 's/^/  /'
  pass "dist/SHA256SUMS.txt written"
else
  skip "no artifacts to checksum"
fi

# -------------------------------------------------------------- verdict -----
echo
if [ "$failures" -gt 0 ]; then
  echo "RESULT: FAIL ($failures check(s) failed)"
  exit 1
fi
echo "RESULT: PASS"
[ "$REQUIRE_SIGNED" = "1" ] || echo "NOTE: development mode — signature/notarization checks were skipped."
