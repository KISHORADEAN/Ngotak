#!/usr/bin/env bash
# Notarize an already Developer ID-signed, hardened-runtime Ngotak.app.
# Requires macOS with Xcode command line tools and a notarytool credential.
set -euo pipefail

cd "$(dirname "$0")/.."

APP="${NGOTAK_APP:-dist/Ngotak.app}"
CI_MODE="${NGOTAK_CI:-0}"
PROFILE="${NGOTAK_NOTARY_PROFILE:-}"

step() { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    [ OK ] %s\n' "$*"; }
fail() { printf '\n[FAIL] %s\n' "$*" >&2; exit 1; }

# Defensive: keep credentials out of any line we echo.
redact() {
  local line
  while IFS= read -r line; do
    if [ -n "${NGOTAK_APP_PASSWORD:-}" ]; then
      line="${line//"$NGOTAK_APP_PASSWORD"/***}"
    fi
    if [ -n "${NGOTAK_APPLE_ID:-}" ]; then
      line="${line//"$NGOTAK_APPLE_ID"/***}"
    fi
    printf '%s\n' "$line"
  done
}

json_field() {
  # $1 = key; reads JSON on stdin. python3 ships with the Xcode command line tools.
  python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1], ""))' "$1"
}

# --- credentials (validate before doing any work in CI) -----------------------
auth_args=()
if [ -n "$PROFILE" ]; then
  auth_args=(--keychain-profile "$PROFILE")
elif [ "$CI_MODE" = "1" ]; then
  fail "NGOTAK_CI=1 requires NGOTAK_NOTARY_PROFILE (store one with: xcrun notarytool store-credentials)"
elif [ -n "${NGOTAK_APPLE_ID:-}" ] && [ -n "${NGOTAK_TEAM_ID:-}" ] && [ -n "${NGOTAK_APP_PASSWORD:-}" ]; then
  auth_args=(--apple-id "$NGOTAK_APPLE_ID" --team-id "$NGOTAK_TEAM_ID" --password "$NGOTAK_APP_PASSWORD")
else
  fail "no notary credentials: set NGOTAK_NOTARY_PROFILE, or NGOTAK_APPLE_ID + NGOTAK_TEAM_ID + NGOTAK_APP_PASSWORD"
fi

# --- 1. preflight ------------------------------------------------------------
step "Preflight: $APP"
[ -d "$APP" ] || fail "app bundle not found at $APP (run build.sh first)"

if ! codesign --verify --strict --verbose=2 "$APP" 2>&1 | redact; then
  fail "codesign --verify --strict failed for $APP"
fi
ok "code signature verifies"

sig_info="$(codesign -dvv "$APP" 2>&1)"
if grep -q '^Signature=adhoc$' <<<"$sig_info"; then
  fail "app is ad-hoc signed - sign with Developer ID first"
fi
if ! grep -q '^Authority=Developer ID Application' <<<"$sig_info"; then
  fail "app is not signed with a Developer ID Application certificate - sign with Developer ID first"
fi
ok "Developer ID signature present"

if ! grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' <<<"$sig_info"; then
  fail "hardened runtime is not enabled - re-sign with --options runtime"
fi
ok "hardened runtime enabled"

if xcrun stapler validate "$APP" >/dev/null 2>&1; then
  step "App is already notarized and stapled"
  xcrun stapler validate "$APP"
  step "Gatekeeper assessment"
  if spctl -a -vv --type execute "$APP" 2>&1 | redact; then
    ok "Gatekeeper accepts $APP"
  else
    fail "Gatekeeper rejects $APP despite a stapled ticket"
  fi
  info "Nothing to do; not submitting again."
  exit 0
fi
info "No stapled ticket yet (expected before notarization)."

# --- 2. submission archive ---------------------------------------------------
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ngotak-notarize.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

step "Creating submission archive"
ARCHIVE="$WORK/Ngotak.zip"
ditto -c -k --keepParent --sequesterRsrc "$APP" "$ARCHIVE"
ok "archive created ($(du -h "$ARCHIVE" | awk '{print $1}'))"

# --- 3. submit ---------------------------------------------------------------
step "Submitting to Apple notary service (this can take several minutes)"
set +e
submit_out="$(xcrun notarytool submit "$ARCHIVE" "${auth_args[@]}" --wait --output-format json 2>"$WORK/stderr")"
submit_rc=$?
set -e
if [ -s "$WORK/stderr" ]; then redact <"$WORK/stderr" >&2; fi

submission_id="$(printf '%s' "$submit_out" | json_field id 2>/dev/null || true)"
status="$(printf '%s' "$submit_out" | json_field status 2>/dev/null || true)"

if [ -z "$submission_id" ]; then
  fail "could not read a submission id from notarytool output (exit $submit_rc)"
fi
info "submission id: $submission_id"
info "status: ${status:-unknown} (notarytool exit $submit_rc)"

# --- 4. rejection path -------------------------------------------------------
if [ "$status" != "Accepted" ]; then
  LOG="dist/notarization-log-$submission_id.json"
  mkdir -p dist
  step "Notarization not accepted - fetching the log"
  set +e
  xcrun notarytool log "$submission_id" "${auth_args[@]}" "$LOG" 2>&1 | redact
  log_rc=${PIPESTATUS[0]}
  set -e
  if [ "$log_rc" -eq 0 ]; then
    info "log: $LOG"
  else
    info "could not fetch the log (notarytool exit $log_rc); submission id: $submission_id"
  fi
  fail "notarization status is '${status:-unknown}', not Accepted - fix the issues and re-submit"
fi

# --- 5. staple and assess (Accepted only) ------------------------------------
step "Accepted - stapling the ticket"
xcrun stapler staple "$APP"
ok "ticket stapled"

step "Validating the staple"
xcrun stapler validate "$APP"
ok "staple validates"

step "Gatekeeper assessment"
spctl_out="$(spctl -a -vv --type execute "$APP" 2>&1)" || {
  printf '%s\n' "$spctl_out" | redact >&2
  fail "Gatekeeper still rejects $APP"
}
printf '%s\n' "$spctl_out" | redact
ok "Gatekeeper accepts $APP"

# --- 6. summary --------------------------------------------------------------
version="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist" 2>/dev/null || true)"
[ -n "$version" ] || version="<version>"
DMG="dist/Ngotak-$version.dmg"

step "Summary"
info "submission id: $submission_id"
info "status: Accepted"
info "stapled: $APP"
info "next: sign, package and staple the DMG: xcrun stapler staple $DMG"
if [ -f "$DMG" ]; then
  info "DMG found at $DMG - run the command above to staple it."
else
  info "DMG not found at $DMG - build/sign it first; do not staple a missing file."
fi
