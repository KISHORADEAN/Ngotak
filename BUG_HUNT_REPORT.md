# Bug Hunt Report — Ngotak 1.3.0

Date: 2026-11-23
Repository: `KISHORADEAN/Ngotak`, branch `main`, HEAD `c555e4a`
Host: macOS 27.3, Apple Silicon, Xcode 27.2, Swift 6.4.2

Status vocabulary: **FIXED** (code changed and verified by build/test or
inspection), **DOCUMENTED** (no code change; limitation or owner action),
**OPEN** (reproducible, not fixed), **BLOCKED** (needs credentials, hardware,
or an owner decision).

No issue below is marked FIXED without a code change. Automated coverage is
named where it exists; issues that need a live GUI, Accessibility trust, or
multi-display hardware are marked "inspection only".

---

## 1. Confirmed bugs

| # | Severity | Bug and evidence | Status |
| --- | --- | --- | --- |
| C1 | High | A 1.2 `config.json` containing `"reticleGrid":"Quarters (4×1)"` failed to decode and the whole config was quarantined, silently resetting every preference. Fix: the legacy label now maps to `.quarters` in `ReticleGrid` decoding. Test: `testLegacyReticleGridValueMigratesInsteadOfResettingConfig`. | FIXED |
| C2 | High | A present-but-invalid `profiles` value in `workspaces.json` decoded to `[]`; the next save then overwrote the only copy. The same applied to `WorkspaceProfile.windows` and an empty `bundleID`. Fix: the envelope, profile, and window fields are strict; a bad file is quarantined, and `WorkspacePersistence` refuses to write if the file could not be moved aside. Tests: `testInvalidProfilePayloadIsQuarantinedNotEmpty`, `testInvalidWindowsPayloadIsQuarantined`, `testNewerWorkspaceVersionIsNotDowngraded`. | FIXED |
| C3 | High | A corrupt config that could not be renamed was still overwritten on the next save. Fix: `ConfigStore.readOnly` disables saves for the session after a failed quarantine. (Failure path needs a read-only parent directory to exercise; not unit-tested.) | FIXED |
| C4 | High | Shortcut collision detection compared raw `NSEvent.ModifierFlags`, while Carbon registration ignores Caps Lock/Fn. The same physical chord could be stored twice, and a ⌘-mouse binding stopped matching with Caps Lock on. Fix: only ⌃⌥⇧⌘ participate (`Shortcut.relevantModifiers`), and collision compares effective modifiers plus mouse button. Tests: `testShortcutCollisionUsesEffectiveModifiers`, `testCapsLockIsNotPartOfMouseShortcutMatching`. | FIXED |
| C5 | High | A modifier-only hold could still fire after the user pressed a real hotkey (for example ⌃⌥ then ←), performing the window action twice. Fix: global and local keyDown monitors cancel the pending hold and mark the combo consumed until release. Inspection only (event monitors are not headless-testable). | FIXED |
| C6 | High | `LaunchAtLogin.reconcile` only checked whether the agent plist existed, so a moved app kept a stale executable path. `enable()` also ran `launchctl bootstrap` with `RunAtLoad=true`, launching a duplicate instance immediately. Fix: compare the installed `ProgramArguments[0]` with the current executable; rewrite changed paths and `bootout` the old job without bootstrapping. Test: `testLaunchAgentPlistRoundTripsTheExecutablePath`; `launchctl` paths inspection only. | FIXED |
| C7 | High | `WindowManager.apply(..., animated: false)` returned before bumping the animation token, so a snap could be overwritten by an older in-flight animation. Fix: bump the token before both paths; the final animated step uses the verified apply. Inspection only. | FIXED |
| C8 | High | Every geometry retry called `usleep(80_000)` on the main thread, freezing the UI once per window during layout/workspace restores. Fix: verify immediately, then retry once asynchronously after 80 ms with the same cancellation token. Inspection only. | FIXED |
| C9 | Medium | A maximized window (`visibleFrame == frame`) was treated as fullscreen by the geometric fallback, so actions were refused. Fix: use the geometric heuristic only on displays where the visible frame is actually inset by the menu bar/Dock. Inspection only. | FIXED |
| C10 | Medium | Restore, unstash, and unstash-all applied saved frames even when the referenced display was disconnected, parking windows off-screen. Fix: `restorable(_:)` clamps to a connected display. Tests: `testIntersectionDetectsDisconnectedDisplay`, `testClampHandlesNegativeSize`. | FIXED |
| C11 | Medium | `screen(for:)` fell back to the main display when the rect center was in the gap between staggered displays. Fix: choose the display with the largest intersection first. Inspection only. | FIXED |
| C12 | Medium | Applying a layout matched the first window of an app by title, then reused `windows[0]` for every unmatched row, moving the wrong window repeatedly. Fix: each saved row consumes a distinct unmatched window. Inspection only (requires AX). | FIXED |
| C13 | Medium | `AppRules` registered launch/terminate observers on `NotificationCenter.default` instead of `NSWorkspace.shared.notificationCenter`, so new/closed apps were never observed. Ax observers were also attached before Accessibility trust and never retried. Fix: correct center; skip AX attach while untrusted and reattach when trust is granted; remove notifications and run-loop sources in `stop()`. Test coverage: none (needs a GUI session). | FIXED |
| C14 | Medium | A hung target app could block any AX call for the system default (~6 s), freezing drags and restores. Fix: global `AXUIElementSetMessagingTimeout(..., 0.75)` and no permission prompt on `--background` launches. Inspection only. | FIXED |
| C15 | Medium | `Spaces` disabled itself on macOS 28+ via a hardcoded `13...27` gate; a secondary display without a UUID match could move a window to the main display; a partial move could leave the window in two Spaces. Fix: gate on `>= 13`; return no display on an ambiguous secondary; require the remove symbol and roll back the add on failure. Inspection only (private API). | FIXED |
| C16 | Medium | Asymmetric gaps used the left inset for every display edge, so right/top/bottom snaps were offset. Fix: per-edge insets. Test: `testAsymmetricGapsUseTheInsetForEachEdge`. | FIXED |
| C17 | Medium | The reticle stayed visible with stale zones when the pointer entered the gap between displays. Fix: cancel in the gap and re-show on re-entry. Inspection only. | FIXED |
| C18 | Medium | Window throw picked a display by sorted index, so a flick right could throw to a display above/below; the velocity sampler force-unwrapped `samples.first!/last!`. Fix: choose the nearest display strictly in the flick direction; handle empty samples. Tests: `testThrowNeverCrossesAPerpendicularDisplay`, `testThrowPicksNearestDisplayInFlickDirection`. | FIXED |
| C19 | Medium | A clock moved backwards made the Intelligence cooldown negative, suppressing a rule until the wall clock caught up. Fix: treat negative elapsed as "not on cooldown". Test: `testCooldownDoesNotTrustAClockMovedBackwards`. | FIXED |
| C20 | Medium | `SuggestionHistoryEntry.confidence` was not clamped/finite-checked; `1e300` or NaN could trap `confidencePercent` and crash Settings on open. Fix: clamp finite values to 0…1 on decode and at construction. Tests: `testHistoryConfidenceIsClampedOnDecode`, `testConfidencePercentCannotOverflow`. | FIXED |
| C21 | Low | `IntelligenceRule.baseConfidence` accepted NaN, producing NaN confidence. Fix: finite check with the documented 0.6 fallback. Test: `testRuleConfidenceRejectsNaN`. | FIXED |
| C22 | High | Release workflow did not parse: `secrets` was referenced in a step-level `if`. It also targeted the retired `macos-14` runner and used tag-pinned actions. Fix: probe credentials in a script step, `macos-15`, full-SHA pins, minimal permissions, separate write-scoped publish job. YAML parses; not executed on GitHub. | FIXED |
| C23 | High | In the signed CI path, `build-release.sh` passed `$STAGE_APP` as a positional argument, but `sign-app.sh` only reads `NGOTAK_APP`; the wrong bundle was signed, then `dist/` was replaced with the unsigned staged app. Fix: `NGOTAK_APP="$STAGE_APP" scripts/sign-app.sh`. Inspection only. | FIXED |
| C24 | Medium | `verify-release.sh` did not check the DMG signature or secure timestamp, so a signed release could ship an unsigned or untimestamped disk image. Fix: those checks are hard failures under `NGOTAK_REQUIRE_SIGNED=1`. Inspection only (no identity). | FIXED |

## 2. Security risks

| # | Severity | Finding | Status |
| --- | --- | --- | --- |
| S1 | High | GitHub private vulnerability reporting is disabled, while `SECURITY.md` points users to it. The fallback text now asks for a minimal public issue, but a monitored private channel is still missing. Enabling it is a repository setting, not a code change. | OPEN — owner action |
| S2 | High | No Developer ID identity is installed. The only artifact is an unsigned, non-hardened, non-notarized development build whose DMG was built from a dirty tree (`build.txt` records `01e2a9a`, not `c555e4a`). It must never be published as an official release. | BLOCKED |
| S3 | Medium | The notary credential profile is stored in a temporary keychain, but `notarize.sh` invokes `notarytool` with only `--keychain-profile` and no `--keychain`. The temporary keychain is added to the user search list, so this is expected to work, but it was not executed. | BLOCKED — unverified |
| S4 | Medium | `SPACES` uses private SkyLight/CGS symbols. A future macOS can change them. Dynamic resolution and `>= 13` gating limit the blast radius; failures are reported instead of silently succeeding. | DOCUMENTED |
| S5 | Low | `--layout-dump` prints bundle identifiers and window titles to the terminal. This is local and user-invoked; `PRIVACY.md` now says so. | DOCUMENTED |
| S6 | Low | `LICENSE` is a placeholder (all rights reserved), while the source repository is public. Binary distribution needs an owner-selected license. | BLOCKED — owner decision |
| S7 | Info | No network code, no third-party dependencies, no committed secrets, secret scanning/push protection enabled, credential files (`*.p8`, `*.p12`, `*.cer`) and release artifacts are now ignored. Entitlements are empty (correct: Accessibility is TCC, not an entitlement). | VERIFIED |
| S8 | Medium | The publish job declares `environment: release`, but no GitHub environment, required reviewers, or tag protection exists yet. Until those are configured, a tag push with signing secrets would publish without a second approval. | OPEN — owner action |

## 3. Compatibility risks

| # | Risk | Status |
| --- | --- | --- |
| X1 | The artifact is thin arm64; Intel Macs cannot run it and no universal build exists. | DOCUMENTED |
| X2 | Minimum macOS is 13.0, but only macOS 27.3 was available. macOS 13/14 behavior is unverified. | NOT TESTED |
| X3 | Two last-resort helpers return `NSScreen.main ?? NSScreen.screens[0]`; a third indexes `screens[0]` behind `count > 1`. With any display attached they are safe; with zero displays the app cannot have AX windows. Display hot-plug was not exercised. | DOCUMENTED |
| X4 | Fullscreen detection depends on `AXFullScreen` plus a geometric fallback. Apps that report neither may be treated as normal windows. | NOT TESTED |
| X5 | Layout/workspace matching is bundle-ID + title; renamed windows can miss and are then matched by index where available. | DOCUMENTED |
| X6 | Spaces may break on a macOS release that removes the private symbols. Snapping, stash, throw, layouts, and profiles are independent. | DOCUMENTED |
| X7 | Fixed-size windows cannot be resized through AX; `AXMinimumSize` is not read. | DOCUMENTED |
| X8 | First launch after a rebuild can require granting Accessibility again because the ad-hoc signature changed. | DOCUMENTED |

## 4. Missing tests

Automated tests now cover the headless-safe logic: config migration and
quarantine, shortcut collisions and modifier normalization, workspace decode
and matching, layout/display matching, geometry clamping and intersection,
magnetic-snap insets, throw direction, Intelligence cooldown/confidence, and the
LaunchAgent plist shape. **59 tests pass.**

Still not covered by automation:

- Live AX geometry apply/retry/animation, restore and unstash on real windows.
- App-rule observer lifecycle and trust reattachment.
- Launch-at-login `launchctl` reconciliation, duplicate-instance guard.
- Spaces moves, rollback, and display selection.
- Reticle gap behavior and throw gesture integration.
- Modifier-hold cancellation (needs event taps).
- Every scenario in `RELEASE_QA.md` §3 (manual matrix) remains NOT TESTED.
- Signed/notarized artifact verification (no identity, no Apple credentials).
- macOS 13/14 and Intel hardware.

## 5. Documentation inconsistencies

Fixed in this pass:

- `README.md` claimed a downloadable 1.3.0 release (none exists), said
  Accessibility is used "only to read and set window geometry" (titles are
  read), put the menu-bar icon in Extras (it is in Appearance), and described
  the old 4-pane Settings.
- `INSTALLATION.md` and `RELEASE_NOTES.md` started with a DMG download that
  does not exist.
- `TROUBLESHOOTING.md` pointed at a nonexistent "Gaps" pane.
- `PRIVACY.md` claimed `config.json` stores rule window titles (it does not),
  omitted the 50-entry Intelligence history, said only `todo.json` is `0600`
  (all four stores are), and said logs never contain titles (the opt-in
  `--layout-dump` does).
- `RELEASE_AUDIT.md` claimed the 1.3 tree was uncommitted with 76 dirty paths
  and used a local absolute path; `RELEASE_SECURITY_CHECKLIST.md` repeated the
  stale status.
- `SECURITY.md` described notarized official builds as if one existed and
  pointed only at disabled private reporting.
- `LICENSE` called the already-public repository a blocker.
- `scripts/README-signing.md` omitted the CI secret names.

Remaining documentation owned by the release owner: choose a license, enable
private vulnerability reporting, and publish release notes only after a signed
build exists. `CHANGELOG.md` and the design-system documents contain
uncommitted user edits and were not rewritten.

## 6. Release blockers

| # | Blocker | Required action |
| --- | --- | --- |
| B1 | No `v1.3.0` tag; fix pass is uncommitted; DMG provenance is `01e2a9a` | Commit, tag, rebuild from the tagged clean tree |
| B2 | No Developer ID identity / Apple credentials | Install a Developer ID Application certificate and notary credentials; run the release workflow |
| B3 | No license | Owner selects and commits a license |
| B4 | Intel support | Decide whether to ship arm64-only or add a universal build |
| B5 | Manual QA not run | Execute `RELEASE_QA.md` §3 on macOS 13+ and a two-display setup |
| B6 | Private vulnerability reporting disabled | Enable it in repository settings or publish a monitored contact |
| B7 | Release workflow never run end to end | Trigger it on a tag after B1/B2; verify the signed DMG, staple, and Gatekeeper |
| B8 | No protected `release` environment or tag rules | Add required reviewers/tag protection before storing signing secrets |

## 7. Verification performed

| Command | Result |
| --- | --- |
| `swift build` | PASS |
| `swift build -c release` | PASS |
| `swift test` | PASS — 59 tests, 0 failures |
| `plutil -lint Resources/Info.plist` | PASS |
| `bash -n build.sh scripts/*.sh` | PASS — 6 files |
| `ruby -ryaml -e YAML.load_file(...)` on both workflows | PASS |
| `Ngotak --shortcut-collisions` | PASS — 49 bound, 0 collisions |
| `security find-identity -v -p codesigning` | 0 valid identities |
| `codesign --verify --strict dist/Ngotak.app` | FAIL (unsigned development bundle) |
| `spctl -a` / `stapler validate` | FAIL / no ticket (expected) |

Signing, notarization, Gatekeeper acceptance, and publication were **not**
executed. No GitHub repository settings, tags, or releases were changed.
