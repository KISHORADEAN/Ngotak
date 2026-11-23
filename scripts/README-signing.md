# Signing Ngotak

## What you need

- An Apple Developer Program membership (paid).
- A **Developer ID Application** certificate installed in your login keychain.
- Xcode command line tools (`codesign`, `xcrun`, `spctl`).

No certificate is committed to this repository and no credential value belongs
in any script or file.

## Environment variables

| Variable | Required | Default | Meaning |
| --- | --- | --- | --- |
| `NGOTAK_SIGN_IDENTITY` | yes | — | Exact identity name, e.g. `Developer ID Application: Your Name (TEAMID1234)` |
| `NGOTAK_TEAM_ID` | no | — | Expected Team ID, checked after signing |
| `NGOTAK_ENTITLEMENTS` | no | `Resources/Ngotak.entitlements` | Entitlements plist |
| `NGOTAK_APP` | no | `dist/Ngotak.app` | Bundle to sign |

## CI release secrets

The `Release` workflow reads these GitHub Actions secrets. None are stored in
the repository.

| Secret | Used for |
| --- | --- |
| `APPLE_CERTIFICATE_P12` | base64 of the Developer ID Application `.p12` |
| `APPLE_CERTIFICATE_PASSWORD` | password for that `.p12` |
| `KEYCHAIN_PASSWORD` | temporary keychain password on the runner |
| `NGOTAK_SIGN_IDENTITY` | exact `Developer ID Application: …` identity |
| `NGOTAK_TEAM_ID` | Apple Developer team ID |
| `NGOTAK_APPLE_ID` | Apple ID for notarization |
| `NGOTAK_APP_PASSWORD` | app-specific password for that Apple ID |

Without them the workflow builds and tests an unsigned artifact but never
creates a GitHub Release.

List available identities with:

```sh
security find-identity -v -p codesigning
```

## Commands

```sh
# Development build: ad-hoc signature, no credentials needed.
./build.sh
./build.sh debug

# Release signing (build + Developer ID signature via scripts/sign-app.sh).
NGOTAK_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID1234)" ./build.sh

# Or sign an already-built bundle.
NGOTAK_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID1234)" \
  NGOTAK_TEAM_ID="TEAMID1234" \
  scripts/sign-app.sh
```

`scripts/sign-app.sh` signs embedded Mach-O files first, then the main
executable, then the bundle, with hardened runtime and a secure timestamp. It
verifies the signature and Team ID, then reports the Gatekeeper result.

## Development vs. release

- **Development** (`./build.sh`): copies the binary into `dist/Ngotak.app`, signs
  the main executable and then the bundle ad-hoc (`--force --sign -`). There is
  no hardened runtime, no timestamp, and no notarization. The build also clears
  `com.apple.quarantine` and re-registers the bundle with LaunchServices; both
  are local-development conveniences and must not be used on artifacts you
  distribute.
- **Release** (`NGOTAK_SIGN_IDENTITY` set): `build.sh` delegates to
  `scripts/sign-app.sh`. The bundle is signed with a Developer ID identity with
  hardened runtime, a secure timestamp and the entitlements file.
- **Ad-hoc is not distributable.** It has no trusted identity and no Team ID, so
  Gatekeeper rejects it on other Macs once it carries a quarantine flag.
  Notarization and stapling are also still required after Developer ID signing;
  those steps are outside these scripts.

## Entitlements

`Resources/Ngotak.entitlements` is intentionally an empty `<dict/>`. The app
needs no hardened-runtime exceptions: it uses Accessibility APIs, launches no
helper executables and loads no unsigned libraries. Do not add
`com.apple.security.app-sandbox` (it would break window control by
Accessibility) and do not add
`com.apple.security.cs.disable-library-validation` (it weakens the runtime).

## Why Accessibility grants reset after every rebuild

macOS TCC keys the Accessibility approval to the app's code signature. A rebuild
produces a new signature (ad-hoc builds get a different hash), so the existing
approval no longer matches. After each rebuild, re-enable Ngotak under
**System Settings → Privacy & Security → Accessibility**.

## Current status

The repository has no Developer ID certificate available, so the current build
path produces ad-hoc bundles only. Nothing in this tree has been signed with a
Developer ID or notarized.
