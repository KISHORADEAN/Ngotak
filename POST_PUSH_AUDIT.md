# Post-Push Audit — Ngotak 1.3.0

Date: 2026-11-23
Branch: `main` at `c555e4a` (`Feat: prepare Ngotak 1.3 Public release`)
Working tree: **dirty, not committed, not pushed, not tagged**
Host: macOS 27.3 (26C5047e), Apple Silicon, Xcode 27.2, Swift 6.4.2

This audit covers the state of the repository after the 1.3 public-release
commit and the local hardening pass that followed it. Nothing in this document
was published to GitHub. "Post-push" means "after the 1.3 tree was committed
and pushed", not "this audit was pushed".

## 1. Repository state

- HEAD contains the complete 1.3 source (previously reported as uncommitted).
- There is no `v1.3.0` tag, no GitHub release, no environment, no repository
  secrets, and no branch protection on the public repository.
- The working tree is dirty (48 paths at the time of writing):
  - 7 pre-existing user changes: `CHANGELOG.md`, `RELEASE_AUDIT.md`,
    `RELEASE_QA.md`, `Sources/Ngotak/SettingsWindowController.swift`,
    `Sources/Ngotak/UI/NgotakDesignSystem.swift`, `UI_AUDIT.md`,
    `docs/DESIGN_SYSTEM.md`.
  - The rest are audit changes: source fixes, tests, workflows, scripts, and
    documentation (including audit-result updates to `RELEASE_AUDIT.md` and
    `RELEASE_QA.md`).
- `dist/Ngotak.app` and `dist/Ngotak-1.3.0.dmg` are ignored build outputs. The
  DMG records commit `01e2a9a` in `Ngotak-1.3.0.build.txt`, so it predates both
  HEAD and this fix pass and is not a release candidate.

## 2. What changed in this pass

Grouped by area; details and per-issue status are in `BUG_HUNT_REPORT.md`.

**Configuration and shortcuts**
- `ReticleGrid` migrates the 1.2 `"Quarters (4×1)"` label instead of failing
  the whole config decode.
- `ConfigStore` quarantines an unreadable config and refuses to overwrite it if
  quarantine fails.
- Shortcut modifiers are normalized to ⌃⌥⇧⌘; collision detection compares
  Carbon-effective modifiers and mouse button; bare keys remain rejected.
- Modifier-only holds are cancelled by keyDown, preventing double actions.

**Workspaces and layouts**
- `workspaces.json` uses strict profile/window decode; corrupt data is
  quarantined instead of silently becoming an empty list.
- Restore frames are clamped to a connected display; `screen(for:)` uses the
  largest display intersection; layout application stops reusing one window
  for several saved rows.
- Auto-restore/cycling share `AutoRestoreRule.matches` and are unit-tested.

**Window engine and permissions**
- Animation tokens are bumped on the immediate path, and retries no longer
  `usleep` on the main thread.
- Maximized windows are not mistaken for fullscreen; the AX timeout is 0.75 s.
- Permission is prompted on manual launch only; app-rule observers use
  `NSWorkspace.shared.notificationCenter` and reattach when trust is granted.
- Launch-at-login reconciles the installed executable path and no longer
  bootstraps a duplicate process.

**Multi-display and Spaces**
- Per-edge magnetic-snap insets.
- Reticle cancels in the gap between displays and re-shows on entry.
- Throw selects only displays in the flick direction; no force-unwrapped
  samples.
- Spaces is gated on macOS ≥ 13, refuses an ambiguous secondary-display
  fallback, and rolls back a partial move.

**Intelligence**
- Cooldown ignores negative elapsed time (clock moved backwards).
- Confidence is finite-checked and clamped on decode; `1e300` can no longer
  trap Settings.

**CI, release, and repository hygiene**
- `.github/workflows/ci.yml`: `macos-15`, full-SHA-pinned actions, minimal
  `contents: read`, plist/entitlements/shell lint, packaging and
  shortcut-collision smoke test.
- `.github/workflows/release.yml`: `macos-15`, pinned actions, credential probe
  instead of step-level `secrets`, separate write-scoped publish job with
  `environment: release`, unsigned artifacts are never published.
- `scripts/build-release.sh`: signs the staged bundle via `NGOTAK_APP`.
- `scripts/verify-release.sh`: DMG signature and secure timestamp are hard
  failures in signed mode.
- `.gitignore`: ignores signing keys/certificates and release artifacts.
- Docs corrected (README, INSTALLATION, TROUBLESHOOTING, PRIVACY, SECURITY,
  LICENSE wording, signing README, release audit/checklist/QA).

## 3. Verification results

| Check | Result |
| --- | --- |
| `swift build` | PASS |
| `swift build -c release` | PASS |
| `swift test` | PASS — 59 tests, 0 failures |
| `plutil -lint Resources/Info.plist` | PASS |
| `bash -n build.sh scripts/*.sh` | PASS — 6 files |
| Workflow YAML parse (Ruby) | PASS — both workflows |
| `Ngotak --shortcut-collisions` | PASS — 49 bound, 0 collisions |
| `security find-identity -v -p codesigning` | 0 valid identities |
| `codesign --verify --strict dist/Ngotak.app` | FAIL — unsigned dev bundle |
| `spctl -a` / `stapler validate` | FAIL / no ticket (expected) |

The test count went from 36 (baseline) to 59. New coverage: config
migration/quarantine, shortcut collisions and modifier normalization, workspace
corruption and display matching, auto-restore strictness, geometry edge cases,
magnetic-snap insets, throw direction, Intelligence cooldown/confidence, and
LaunchAgent plist shape.

## 4. What was not done

- **No commit, tag, push, release, or repository-setting change.**
- **No signing or notarization.** No Developer ID identity and no Apple
  credentials are present. The existing DMG is unsigned and was not rebuilt.
- **No end-to-end release-workflow run.** The YAML parses, but GitHub runners,
  secrets, notarization, and the publish job were not exercised.
- **No manual/GUI QA.** The app was not launched interactively; Accessibility
  trust, multi-display behavior, Spaces, drag gestures, and login-item launch
  remain untested. `RELEASE_QA.md` §3 is still NOT TESTED.
- **No Intel or macOS 13/14 testing.**
- **No dependency, license, or architecture change.**

## 5. Remaining blockers

1. Commit the fix pass, then tag `v1.3.0` from a clean tree.
2. Install a Developer ID Application certificate and notary credentials; run
   the release workflow and verify the signed, stapled artifact.
3. Choose and commit a license (source repository is already public; binary
   distribution is the open question).
4. Decide arm64-only versus universal.
5. Execute the manual QA matrix on macOS 13+ and two displays.
6. Enable private vulnerability reporting or publish a monitored contact.
7. Add required reviewers to the `release` environment (and tag protection)
   before storing signing secrets.
8. Rebuild `dist/` from the tagged commit so `build.txt` provenance matches.

## 6. Recommended next steps

1. Review the working-tree diff; the 7 user-owned files were not rewritten.
2. Commit the audit changes and push when the owner approves.
3. Create the tag only after the manual QA and signing prerequisites are
   scheduled; the release workflow requires the tag to match
   `CFBundleShortVersionString`.
4. Run the release workflow with secrets present and inspect the signed DMG,
   notarization log, `spctl` verdict, and `SHA256SUMS.txt` before publishing.
