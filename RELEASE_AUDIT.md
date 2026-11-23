# Ngotak 1.3 — Release Readiness Audit

Audited: 2026-11-23
Repo: `KISHORADEAN/Ngotak` (public)
Baseline commit: `c555e4a Feat: prepare Ngotak 1.3 Public release`
The 1.3 tree is committed; the fix pass has uncommitted changes and no
`v1.3.0` tag exists (see B1).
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
| Tests | **PASS** — 59 tests, 0 failures | `swift test` |
| Shortcut collisions | **PASS** — 49 bound, 0 collisions | `Ngotak --shortcut-collisions` |
| Bundle packaging | **PASS** — `dist/Ngotak.app`, 1.9 MB, rebuilt after the UI fix pass | `scripts/build-release.sh` |
| DMG | **PASS** — `dist/Ngotak-1.3.0.dmg`, 1.1 MB, CRC valid | `scripts/create-dmg.sh`, `hdiutil verify` |
| Artifact verification | **PASS** (dev mode) | `scripts/verify-release.sh dist/Ngotak-1.3.0.dmg` |
| Entitlements | empty dictionary | `Resources/Ngotak.entitlements` |
| Third-party code | none | `otool -L`, bundle listing |
| Network code | **none** | repo-wide search |
| External process | `/bin/launchctl`, fixed args | `LaunchAtLogin.swift:75` |
| Private API | SkyLight/CGS, dynamically resolved, gated to macOS ≥ 13 | `Spaces.swift` |
| Signing identities installed | **0 valid** | `security find-identity -v -p codesigning` |
| Signature | ad-hoc only | `codesign -dvvv` |
| Hardened runtime | not enabled (unsigned artifact) | `codesign -dvvv` |
| Notarization | none | `stapler validate` |
| Gatekeeper | rejects (expected for unsigned) | `spctl -a` |
| Code volume | 33 source files, ~10.8k lines | `wc -l` |

## 2. Critical blockers

| # | Blocker | Evidence | Status |
| --- | --- | --- | --- |
| B1 | No `v1.3.0` tag, and the working tree has uncommitted 1.3 follow-up fixes; the built DMG records `c555e4a` | `git status`, `git log`, `dist/Ngotak-1.3.0.build.txt` | **FAIL** |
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

Additional fixes in the 2026-11-23 post-push pass:

| Issue | Resolution |
| --- | --- |
| 1.2 configs with `"Quarters (4×1)"` quarantined the whole file | `ReticleGrid` decodes the legacy label to `.quarters` |
| Corrupt `workspaces.json` profile/window data was silently replaced by an empty list | Strict envelope/profile decode; unreadable file is quarantined, and writes are refused if it cannot be moved aside |
| Launch-at-login kept a stale executable path; `bootstrap` with `RunAtLoad` launched a duplicate | Reconcile compares the installed path and only reloads the agent |
| Immediate window applies did not cancel an in-flight animation; each layout write slept 80 ms on the main thread | Token is bumped before both paths; retry is asynchronous |
| A maximized window could be mistaken for fullscreen | Geometric fallback only on displays with a reduced visible frame |
| Restore/stash frames could land off-screen after a display is disconnected | Frames are clamped to a connected display; `screen(for:)` uses largest overlap |
| Applying a layout reused `windows[0]` for several saved rows | Windows are matched by title/index without reuse |
| App-rule observers registered on the wrong notification center and stayed silent before AX trust | `NSWorkspace.shared.notificationCenter`; observers reattach when trust is granted; removed on stop |
| Hung target apps blocked AX calls for the system default timeout | Global AX messaging timeout 0.75 s; permission prompt only on manual launch |
| Spaces disabled itself from macOS 28, could move a window to the wrong display, and left a window in two Spaces on a partial move | Gate on macOS ≥ 13; no cross-display fallback; remove symbol required; rollback on failure |
| Asymmetric gaps used the left inset on every edge | Per-edge insets |
| Reticle stayed visible when the pointer entered the gap between displays | Cancel in the gap and re-show on re-entry |
| Throw could pick a perpendicular display; force-unwrapped samples | Direction-only selection and safe optional handling |
| Caps Lock/Fn bits broke shortcut matching; collisions compared raw modifiers; a modifier hold could fire after a real hotkey | Only ⌃⌥⇧⌘ participate; collision uses Carbon modifiers/button; keyDown cancels the pending hold |
| Clock skew skipped Intelligence forever; `1e300` confidence could trap Settings | Negative elapsed disables the cooldown check; confidence is clamped and finite-checked on decode |
| Release workflow did not parse, used a retired runner, and unpinned actions; signed CI path signed `dist/` instead of the staged bundle | Rewritten workflows with pinned SHAs, `macos-15`, credential probe, and `NGOTAK_APP="$STAGE_APP"`; DMG signature/timestamp verified |

## 4. Warnings

- **Settings churn:** every settings change re-registers all hotkeys and
  restarts mouse monitors (`AppDelegate.swift:35-40`). Noticeable with ~49
  bindings; debounce when convenient.
- **Main-thread AX work:** magnetic snap still enumerates other apps' windows
  on the main thread every 0.2 s while dragging. The 0.75 s messaging timeout
  bounds the damage, but a very large window count can still cost frame time.
- **Title regex:** saved window titles are compiled as regex; a pathological
  title could be slow.
- **Minimum size:** `AXMinimumSize` is not read, so fixed-size windows are
  partially moved rather than refused.
- **Animation frames** are computed from the geometry at apply time; if a
  display disconnects mid-animation the final frame is not recomputed.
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
| Committed 1.3 tree + `v1.3.0` tag | 1.3 committed at `c555e4a`; follow-up fixes uncommitted; tag missing (FAIL) |
| Universal (Intel) build | not produced |
| Manual QA execution | not run — see `RELEASE_QA.md` |
| Screenshots for README | not produced |

## 6. Release readiness assessment

**Release candidate is buildable and verifiable; it is not publishable.**

- Code health: good. Builds clean, 59 tests pass, no third-party
  dependencies, no network code, private APIs isolated and guarded.
- Distribution: packaging scripts were executed end to end for the baseline
  artifact. The DMG is a **development artifact**; signing and notarization
  scripts were not executed.
- Remaining work is credential- and decision-bound: a Developer ID certificate
  (B2), a license (B3), committing and tagging the fixed tree (B1), and an
  Intel decision (B4).
- Manual QA has **not** been executed and must not be reported as passing.

Expected verdict after B1–B3 are cleared and `RELEASE_QA.md` §3 is executed:
ready to publish.

### Audit limitations

- The GUI was not launched interactively; only diagnostics mode was executed.
- Multi-display, Spaces, and upgrade paths were not exercised.
- Notarization was not attempted (no identity, no credentials).
- The arm64-only artifact was not run on Intel hardware.
