# Ngotak 1.3 — Release Readiness Audit

Audited: 2026-11-22
Repo: `/Users/pradikta/Software-Project/Ngotak`
Baseline commit: `01e2a9a Baseline: Ngotak 1.2 before 1.3 upgrade` (the 1.3 tree
is uncommitted — see B1)
Host: macOS 27.3 (26C5047e), Apple Silicon, Xcode 27.2, Swift 6.4.2

Status vocabulary: **PASS** (verified by running it), **FAIL** (ran and
failed), **BLOCKED** (needs a credential, permission, or owner decision),
**NOT TESTED** (no validation performed).

---

## 1. Verified facts

| Item | Value | Evidence |
| --- | --- | --- |
| Build system | Swift Package Manager, tools 5.9, **zero dependencies** | `Package.swift` |
| Targets | `Ngotak` (executable), `NgotakTests` (XCTest) | `Package.swift:10-18` |
| Bundle ID | `com.ngotak.app` | `Resources/Info.plist` |
| Version / build | `1.3.0` / `2` | `Resources/Info.plist` |
| Minimum macOS | 13.0 (plist, package, Mach-O agree) | `Resources/Info.plist`, `otool -l` |
| Agent type | `LSUIElement=true`, no Dock icon | `Resources/Info.plist` |
| Architecture | **thin arm64**; no universal build step | `lipo -archs` |
| Debug build | **PASS** — clean, no warnings | `swift build` |
| Release build | **PASS** — clean, no warnings | `swift build -c release` |
| Tests | **PASS** — 36 tests, 0 failures | `swift test` |
| Shortcut collisions | **PASS** — 49 bound, 0 collisions | `Ngotak --shortcut-collisions` |
| Bundle packaging | **PASS** — `dist/Ngotak.app`, 1.7 MB | `scripts/build-release.sh` |
| DMG | **PASS** — `dist/Ngotak-1.3.0.dmg`, 1.0 MB, CRC valid | `scripts/create-dmg.sh`, `hdiutil verify` |
| Artifact verification | **PASS** (dev mode) | `scripts/verify-release.sh` |
| Entitlements | empty dictionary | `Resources/Ngotak.entitlements` |
| Third-party code | none | `otool -L`, bundle listing |
| Network code | **none** | repo-wide search |
| External process | `/bin/launchctl`, fixed args | `LaunchAtLogin.swift:75` |
| Private API | SkyLight/CGS, dynamically resolved, OS-gated 13–27 | `Spaces.swift:20-60` |
| Signing identities installed | **0 valid** | `security find-identity -v -p codesigning` |
| Signature | ad-hoc only | `codesign -dvvv` |
| Hardened runtime | not enabled (unsigned artifact) | `codesign -dvvv` |
| Notarization | none | `stapler validate` |
| Gatekeeper | rejects (expected for unsigned) | `spctl -a` |
| Code volume | 32 source files, ~9.6k lines | `wc -l` |

## 2. Critical blockers

| # | Blocker | Evidence | Status |
| --- | --- | --- | --- |
| B1 | The 1.3 tree is uncommitted (40 dirty paths); a release built from HEAD is 1.2 | `git status`, `git log` | **FAIL** |
| B2 | No Developer ID identity, so no signing, notarization, or Gatekeeper acceptance | `security find-identity` → 0 | **BLOCKED** |
| B3 | No license selected; redistribution rights undefined | `LICENSE` is a placeholder | **BLOCKED** |
| B4 | Intel Macs cannot run the artifact (arm64 only) | `lipo -archs` | **FAIL** (scope decision) |

## 3. Resolved during this pass

| Issue | Resolution |
| --- | --- |
| **Release and debug builds failed on Swift 6.4** ("conditional downcast to CoreFoundation type will always succeed") at 6 sites | Replaced guarded `as?` casts with `CFGetTypeID` + `unsafeDowncast` (`WindowManager.swift`, `AppRules.swift`, `Diagnostics.swift`) |
| Forced `as!` casts on foreign AX data (`AppRules.swift`, `Diagnostics.swift`) | Same fix: type check first |
| About dialog reported "Ngotak 1.2" | Reads `CFBundleShortVersionString` |
| No duplicate-instance prevention | Second launch activates the existing instance and exits |
| Accessibility revocation while running failed silently | Detected on `applicationDidBecomeActive`, reported once with a settings button |
| No orderly shutdown | `applicationWillTerminate` stops drag snap, mouse triggers, app rules, context monitor, and unregisters Carbon hotkeys |
| Launch-at-login could drift from config | `LaunchAtLogin.reconcile` runs at startup |
| `verify-release.sh` missing | Added, with `NGOTAK_REQUIRE_SIGNED` gate |
| Release workflow missing | `.github/workflows/release.yml`, refuses to publish unsigned |
| No privacy/security documentation | `SECURITY.md`, `PRIVACY.md`, `RELEASE_SECURITY_CHECKLIST.md`, `INSTALLATION.md`, `TROUBLESHOOTING.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `RELEASE_QA.md`, `RELEASE_NOTES.md`, `docs/UPDATE_SYSTEM.md` |

Already fixed before this pass (verified in code): corrupt-store quarantine
(`Todo.swift`, `WorkspacePersistence.swift`), CGS version gating and nil checks
(`Spaces.swift`), signing failure propagation and removal of `--deep`
(`build.sh`), and the signing/notarization/DMG scripts.

## 4. Warnings

- **Settings churn:** every settings change re-registers all hotkeys and
  restarts mouse monitors (`AppDelegate.swift:35-40`). Noticeable with ~49
  bindings; debounce when convenient.
- **Main-thread blocking:** AX enumeration has no `AXUIElementSetMessagingTimeout`;
  an unresponsive app can stall the UI (`MagneticSnapEngine.swift`,
  `WorkspaceManager.swift`).
- **`usleep(80_000)`** on the main thread per snap (`WindowManager.swift`).
- **Title regex:** saved window titles are compiled as regex; a pathological
  title could be slow.
- **Minimum size:** `AXMinimumSize` is not read, so fixed-size windows are
  partially moved rather than refused.
- **Animation frames** are not re-validated if a display disconnects mid-animation.
- **Unbounded bookkeeping:** `repeats`, `pinned`, `animationTokens` grow per window.
- **Swift 6 language mode** is not enabled (Swift 5 mode). Strict concurrency
  would surface warnings; defer to a dedicated change.
- **Docs drift:** the README comparison table against Rectangle Pro could not be
  re-verified (Rectangle Pro is not installed).

## 5. Missing requirements

| Requirement | State |
| --- | --- |
| License | pending owner decision (BLOCKED) |
| Developer ID certificate | not installed (BLOCKED) |
| Notarization submission | not attempted (BLOCKED) |
| Committed 1.3 tree + `v1.3.0` tag | pending (FAIL) |
| Universal (Intel) build | not produced |
| Manual QA execution | not run — see `RELEASE_QA.md` |
| Screenshots for README | not produced |

## 6. Release readiness assessment

**Release candidate is buildable and verifiable; it is not publishable.**

- Code health: good. Builds clean, 36 tests pass, no third-party
  dependencies, no network code, private APIs isolated and guarded.
- Distribution: scripts exist and were executed end to end. The DMG is
  produced and verified as a **development artifact**.
- Remaining work is credential- and decision-bound: a Developer ID certificate
  (B2), a license (B3), committing the tree (B1), and an Intel decision (B4).
- Manual QA has **not** been executed and must not be reported as passing.

Expected verdict after B1–B3 are cleared and `RELEASE_QA.md` §3 is executed:
ready to publish.

### Audit limitations

- The GUI was not launched interactively; only diagnostics mode was executed.
- Multi-display, Spaces, and upgrade paths were not exercised.
- Notarization was not attempted (no identity, no credentials).
- The arm64-only artifact was not run on Intel hardware.
