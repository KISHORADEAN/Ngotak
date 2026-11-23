# Release QA — Ngotak 1.3.0

Test date: 2026-11-23
Host: macOS 27.3 (build 26C5047e), Apple Silicon (arm64), Xcode 27.2,
Swift 6.4.2.

Status vocabulary: **PASS** (ran and passed), **FAIL** (ran and failed),
**BLOCKED** (cannot run without credentials/permission/hardware),
**NOT TESTED** (no validation performed).

> Nothing in this document is marked PASS unless the command was actually run
> on the date above.

## 1. Automated results

| Check | Command | Result | Notes |
| --- | --- | --- | --- |
| Debug build | `swift build` | PASS | clean, no warnings |
| Release build | `swift build -c release` | PASS | clean, no warnings |
| Unit tests | `swift test` | PASS | 59 tests, 0 failures (36 baseline + 23 regression) |
| Default shortcut collisions | `Ngotak --shortcut-collisions` | PASS | 49 bound, 0 collisions |
| Bundle packaging | `scripts/build-release.sh` | PASS | `dist/Ngotak.app`, 1.9 MB |
| DMG creation | `scripts/create-dmg.sh` | PASS | `dist/Ngotak-1.3.0.dmg`, 1.1 MB |
| DMG integrity | `hdiutil verify` | PASS | CRC valid |
| Settings rendering | `Ngotak --snapshot-ui` | PASS | 8 panes at 990×600 content; dark mode spot-checked |
| Artifact verification | `scripts/verify-release.sh` | PASS | dev mode, signature checks skipped |
| Checksums | `dist/SHA256SUMS.txt` | PASS | generated for app binary and DMG |
| Info.plist lint | `plutil -lint Resources/Info.plist` | PASS | |
| Shell script syntax | `bash -n build.sh scripts/*.sh` | PASS | 6 of 6 |
| Workflow YAML | Ruby `YAML.load_file` | PASS | `ci.yml`, `release.yml` parse |
| Network-code scan | `rg "URLSession\|NWConnection\|http"` | PASS | no matches in `Sources/` |
| Signature | `codesign -dvvv` | BLOCKED | 0 valid identities installed |
| Notarization | `notarytool` | BLOCKED | requires Developer ID + Apple account |
| Gatekeeper | `spctl -a` | FAIL | expected: artifact is unsigned |

## 2. Manual test results

**No manual/interactive tests were run.** The application was not launched in
a GUI session during this pass, because doing so would install a LaunchAgent,
request Accessibility permission, and register global hotkeys on the test
machine. Only the non-interactive diagnostics mode was executed.

Everything in section 3 is therefore NOT TESTED, not "assumed working".

## 3. Manual test matrix (NOT TESTED)

### 3.1 Installation

| Scenario | Status |
| --- | --- |
| Fresh install from DMG | NOT TESTED |
| Upgrade over 1.2 (settings preserved) | NOT TESTED |
| Application replacement (drag over) | NOT TESTED |
| First launch (Settings window appears) | NOT TESTED |
| Login-item launch (`--background`) | NOT TESTED |
| Removal + LaunchAgent cleanup | NOT TESTED |

### 3.2 Permissions

| Scenario | Status |
| --- | --- |
| Accessibility granted | NOT TESTED |
| Accessibility denied at first launch | NOT TESTED |
| Permission revoked while running | NOT TESTED |
| Permission restored + relaunch | NOT TESTED |
| Ngotak missing from the Accessibility list | NOT TESTED |

### 3.3 Core features

| Feature | Status |
| --- | --- |
| Halves / quarters / thirds snapping | NOT TESTED |
| Magnetic Snap | NOT TESTED |
| Custom Snap Areas | NOT TESTED |
| Edge snapping with ⌃⌥ | NOT TESTED |
| Reticle overlay | NOT TESTED |
| Window Stash + tabs + unstash all | NOT TESTED |
| Window Throw (short and long) | NOT TESTED |
| Global hotkeys (all 49 defaults) | NOT TESTED |
| Mouse triggers | NOT TESTED |
| Workspace Profiles (save/restore/import/export) | NOT TESTED |
| Ngotak Intelligence (suggest + apply) | NOT TESTED |
| Layouts (save/apply/auto-restore) | NOT TESTED |
| Todo list + Todo Mode | NOT TESTED |
| Per-app rules | NOT TESTED |
| Launch at Login toggle | NOT TESTED |
| Config export/import | NOT TESTED |
| Menu bar icon styles + hide | NOT TESTED |
| Duplicate-launch guard | NOT TESTED |

### 3.4 Multi-display

| Scenario | Status |
| --- | --- |
| Single display | NOT TESTED |
| Two displays, same resolution | NOT TESTED |
| Displays with different scaling (Retina + non-Retina) | NOT TESTED |
| Display positioned left of / above primary (negative origin) | NOT TESTED |
| Disconnect a display while windows are stashed | NOT TESTED |
| Reconnect + auto-restore layout | NOT TESTED |
| Rearrange displays in System Settings | NOT TESTED |

### 3.5 Compatibility

| Scenario | Status |
| --- | --- |
| macOS 13 (minimum) | NOT TESTED — host is macOS 27 |
| macOS 14 / 15 | NOT TESTED |
| macOS 27 (host) | NOT TESTED interactively |
| Apple Silicon | PASS (build + diagnostics execute) |
| Intel / universal binary | NOT TESTED — arm64-only artifact |

### 3.6 Security

| Check | Status |
| --- | --- |
| `codesign --verify --strict` | BLOCKED (unsigned) |
| Hardened runtime flag | BLOCKED (unsigned) |
| `spctl` acceptance | FAIL (expected pre-notarization) |
| Stapled ticket | BLOCKED |
| Entitlements inspection | PASS (file is empty by design) |
| Dependency inspection (`otool -L`) | PASS (system libraries only) |
| No secrets in repo | PASS |
| No network code | PASS |

## 4. Known limitations (verified by inspection, not by testing)

- arm64-only artifact; no universal build step exists.
- In a signed release the DMG is Developer ID signed and contains a stapled
  app, but the DMG is not separately notarized/stapled. This flow was not run
  (no identity).
- Spaces depends on private APIs; failure mode is graceful but untested on a
  macOS release that removed the symbols.
- Fixed-size windows cannot be resized by Accessibility; Ngotak does not read
  `AXMinimumSize` to pre-empt this.
- Layout/workspace matching is title-based and can miss renamed windows.
- `NSScreen.screens[0]`-style access was removed from the audited crash paths.
  Two last-resort helpers still end in `NSScreen.main ?? NSScreen.screens[0]`
  and one spanning calculation indexes `screens[0]` after checking
  `count > 1`; display hot-plug behaviour was not exercised.

## 5. Exit criteria for the release candidate

1. All section 3 manual tests executed on at least macOS 13 and the current
   macOS, with two displays.
2. Developer ID signature + hardened runtime verified.
3. Notarization accepted and ticket stapled.
4. License chosen and `LICENSE` replaced.
5. 1.3 committed and tagged.
