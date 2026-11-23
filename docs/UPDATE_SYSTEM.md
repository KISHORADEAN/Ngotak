# Update system — architecture note (deferred)

**Status: not implemented in 1.3. Target: 1.4 or later.**

Ngotak 1.3 has no auto-update mechanism and makes no network requests. This
note records the design constraints so the eventual implementation does not
undermine the privacy and security model.

## Why not in 1.3

- Adding an updater adds the first network code in the project, which changes
  the privacy disclosure and the security surface.
- Sparkle needs a hosted appcast, an EdDSA key pair, and a release process that
  can roll back. None of that exists yet.
- 1.3 must ship signed and notarized first; an updater that installs unsigned
  builds is worse than no updater.

## Recommended approach: Sparkle 2

Sparkle 2 supports sandboxed and non-sandboxed apps, EdDSA signatures, and
delta updates.

### Requirements

1. **Dependency**: add `sparkle-project/Sparkle` as a Swift Package dependency.
   This breaks the current "zero dependencies" property and must be a deliberate
   decision recorded in `PRIVACY.md` and `CHANGELOG.md`.
2. **Framework embedding**: `Sparkle.framework` must be copied into
   `Contents/Frameworks` and signed **before** the app bundle
   (`codesign --deep` is not acceptable; sign nested code in order).
   `scripts/sign-app.sh` already signs nested Mach-O files first — verify it
   picks up the framework's helpers (`Autoupdate.app`, `Updater.app`).
3. **Info.plist keys**: `SUFeedURL`, `SUPublicEDKey`, `SUEnableAutomaticChecks`.
   `SUFeedURL` must be HTTPS.
4. **Entitlements**: a non-sandboxed Developer ID app needs no extra
   entitlement for Sparkle. If the app is ever sandboxed, it needs
   `com.apple.security.network.client` and XPC entitlements for the installer.
5. **Hardened runtime**: keep it enabled. Sparkle's XPC services are signed
   with the same identity and inherit the runtime flag.

### Appcast hosting

- Static HTTPS host (GitHub Pages or the release CDN). No query strings, no
  user identifiers.
- One appcast per channel (`stable`, `beta`).
- The appcast must be served with a stable URL that never redirects to a
  tracking domain.

### EdDSA signing

- Generate a key pair once: `generate_keys` from Sparkle's tooling.
- The **private** key lives only in the release keychain/CI secret
  (`SPARKLE_PRIVATE_KEY`), never in the repository and never in a workflow log.
- The public key goes into `Info.plist` (`SUPublicEDKey`) and is committed.
- Every update archive is signed with `sign_update`; the signature goes into
  the appcast `<enclosure sparkle:edSignature=…>`.
- Rotation: publish a transitional release signed with the old key that ships
  the new public key, then rotate.

### Update verification

Sparkle verifies, in order: EdDSA signature → code signature of the downloaded
app → bundle identifier and version monotonicity. Do not disable any of these.
Do not add a "skip signature check" debug flag to a release build.

### Version migration

- `CFBundleVersion` must increase monotonically; Sparkle compares it
  numerically. Keep it an integer string.
- `CFBundleShortVersionString` is display-only.
- Migrations of `~/Library/Application Support/Ngotak/*.json` must be additive
  and idempotent, and must run before the new version writes anything.
- A failed migration must leave the old file untouched (the existing
  quarantine-on-corruption behaviour already provides this).

### Rollback

- Keep the previous two DMGs published so a bad release can be superseded by a
  higher `CFBundleVersion` pointing at the old binary, or delisted.
- Sparkle cannot downgrade. A rollback means shipping a new version number.
- Never delete an appcast entry that users may already have fetched; mark it
  `criticalUpdate` or publish a replacement.

## Checklist before enabling updates

- [ ] `PRIVACY.md` updated: the app now contacts one HTTPS host
- [ ] `SECURITY.md` updated with the update trust model
- [ ] Framework embedded and signed in the correct order
- [ ] `SUPublicEDKey` committed; private key in CI secrets only
- [ ] Appcast reachable over HTTPS with a valid certificate
- [ ] Signed + notarized 1.3 shipped first
- [ ] Manual test: update from 1.3 to 1.4 on a clean machine
- [ ] Manual test: tampered archive is rejected
