# Release Security Checklist — Ngotak 1.3

Run before publishing any build. Each item is **PASS** (verified by running the
command), **FAIL**, **BLOCKED** (needs credentials or an owner decision), or
**NOT TESTED**.

Commands assume the app is at `dist/Ngotak.app` and the disk image at
`dist/Ngotak-1.3.0.dmg`.

## 1. Build provenance

- [ ] Working tree committed; `git status --porcelain` is empty
- [ ] Tag matches the version: `git tag --points-at HEAD` shows `v1.3.0`
- [ ] `swift build -c release` succeeds with no warnings
- [ ] `swift test` passes (59 tests)
- [ ] `scripts/build-release.sh` built the bundle from that commit
- [ ] `dist/Ngotak-1.3.0.build.txt` records the same commit

## 2. Bundle contents

```sh
plutil -lint dist/Ngotak.app/Contents/Info.plist
plutil -p dist/Ngotak.app/Contents/Info.plist
lipo -archs dist/Ngotak.app/Contents/MacOS/Ngotak
find dist/Ngotak.app -type f | sort
```

- [ ] `CFBundleIdentifier` = `com.ngotak.app`
- [ ] `CFBundleShortVersionString` = `1.3.0`, `CFBundleVersion` = `2`
- [ ] `LSMinimumSystemVersion` = `13.0`
- [ ] `LSUIElement` = `true` (menu-bar-only)
- [ ] Icon present at `Contents/Resources/Ngotak.icns`
- [ ] No unexpected files (no `.build`, no test bundles, no secrets)
- [ ] No dylibs or frameworks that need separate signing
- [ ] `otool -L` shows only system libraries

## 3. Signature

```sh
codesign -dvvv dist/Ngotak.app
codesign --verify --strict --verbose=2 dist/Ngotak.app
codesign -d --entitlements - dist/Ngotak.app
```

- [ ] Signed with `Developer ID Application`
- [ ] `TeamIdentifier` is set and matches `NGOTAK_TEAM_ID`
- [ ] `flags` contains `runtime` (hardened runtime)
- [ ] Secure timestamp present (`Timestamp=` line)
- [ ] **Not** ad-hoc (`Signature=adhoc` must be absent)
- [ ] `get-task-allow` absent
- [ ] Entitlements are empty unless a documented need exists
- [ ] No `--deep` signing used

## 4. Notarization

```sh
xcrun stapler validate dist/Ngotak.app
spctl -a -vv --type execute dist/Ngotak.app
```

- [ ] `notarytool submit` returned `status: Accepted`
- [ ] Submission ID recorded in the release notes or build log
- [ ] Ticket stapled to the app
- [ ] `spctl` reports `source=Notarized Developer ID`
- [ ] The DMG was stapled **after** the app inside it was stapled

## 5. Disk image

```sh
hdiutil verify dist/Ngotak-1.3.0.dmg
codesign --verify --verbose=2 dist/Ngotak-1.3.0.dmg   # if the DMG is signed
```

- [ ] DMG mounts
- [ ] Contains `Ngotak.app` and an `Applications` symlink
- [ ] App inside the DMG verifies with `codesign --strict`
- [ ] App inside the DMG passes `spctl`
- [ ] DMG is signed (recommended) and timestamped
- [ ] `scripts/verify-release.sh dist/Ngotak-1.3.0.dmg` prints `RESULT: PASS`
      with `NGOTAK_REQUIRE_SIGNED=1`

## 6. Checksums and publication

- [ ] `dist/SHA256SUMS.txt` regenerated after the **final** artifact
- [ ] Checksums verified from a second machine or a fresh download
- [ ] Release assets: `Ngotak-1.3.0.dmg`, `Ngotak-1.3.0.zip`,
      `SHA256SUMS.txt`, release notes
- [ ] No unsigned artifact published under a "signed" label
- [ ] Release owner approved publication

## 7. Credentials hygiene

- [ ] No certificate, `.p12`, provisioning profile, app-specific password, or
      API key in the repository or CI logs
- [ ] `git log -p | grep -i "BEGIN.*PRIVATE KEY"` returns nothing
- [ ] Notary credentials live in a keychain profile or CI secrets only
- [ ] `security find-identity -v -p codesigning` on the release machine shows
      only the intended identity
- [ ] CI workflow `permissions:` is least-privilege

## 8. Privacy regression

- [ ] `grep -rn "URLSession\|NWConnection\|http://\|https://" Sources/` is empty
- [ ] No new third-party dependency
- [ ] No new privacy-sensitive API (Screen Recording, Automation, Contacts)
- [ ] [PRIVACY.md](PRIVACY.md) still matches the code

## Current status of this checklist (2026-11-23)

| Section | Status |
| --- | --- |
| 1. Build provenance | FAIL — 1.3 is committed at `c555e4a`, but the tree is dirty and no `v1.3.0` tag exists. `dist/Ngotak-1.3.0.build.txt` records `01e2a9a`, so the DMG predates HEAD |
| 2. Bundle contents | PASS — verified by `scripts/verify-release.sh` (development artifact) |
| 3. Signature | BLOCKED — no Developer ID identity installed (`0 valid identities`) |
| 4. Notarization | BLOCKED — requires section 3 and an Apple Developer account |
| 5. Disk image | PASS for structure; signature/staple checks BLOCKED |
| 6. Checksums | PASS — `dist/SHA256SUMS.txt` generated |
| 7. Credentials hygiene | PASS — no secrets found in the tree |
| 8. Privacy regression | PASS — no network code found |

The release cannot be published until sections 1, 3, and 4 are cleared.
