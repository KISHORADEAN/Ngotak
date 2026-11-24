# Ngotak 1.3.0 — Release Notes

**Status: release candidate. Not yet signed, notarized, or published.**

Ngotak is a native macOS menu-bar window manager: snap, resize, stash, and
organize windows from the keyboard, the mouse, or a saved workspace.

## Requirements

- macOS 13 Ventura or later
- Apple Silicon (arm64) for this build
- Accessibility permission

## Highlights in 1.3

- **Magnetic Snap** — drag a window with no modifier and it is pulled toward
  screen edges, centres, and other windows. Tunable strength and distance, with
  a live preview and per-app exclusions.
- **Workspace Profiles** — save a whole arrangement of apps and windows, then
  restore it later. Stored per display, so it survives resolution changes and
  reports what is missing instead of guessing.
- **Ngotak Intelligence** — on-device, rule-based suggestions for arranging
  windows. No network, no account, no model download. Nothing moves until you
  click Apply.
- **Test suite** — 59 unit tests across geometry, persistence, workspace
  matching, and Intelligence rules.

## Improvements

- A second launch now activates the running instance instead of starting a
  competing agent.
- Revoking Accessibility permission while Ngotak runs is detected and explained
  instead of failing silently.
- Hotkeys, event taps, and Accessibility observers are released cleanly on quit.
- Launch-at-login is reconciled with the saved setting at startup.
- Corrupt config, layout, workspace, and todo files are quarantined, never
  overwritten.

## Bug fixes

- Release builds failed on current Swift toolchains.
- The About dialog reported version 1.2.
- `build.sh` ignored signing failures and used `--deep`.

## Compatibility

- Window snapping, resizing, stash, throw, layouts, profiles, hotkeys, mouse
  triggers, and Intelligence do not depend on private APIs.
- **Spaces integration uses private SkyLight APIs.** It is gated by macOS
  version and fails gracefully, but Apple does not guarantee these symbols.
  If Spaces actions stop working after a macOS update, the rest of the app is
  unaffected.

## Known limitations

- **Apple Silicon only.** No universal or Intel build has been produced or
  tested for 1.3.
- Some apps refuse Accessibility resize requests (fixed-size windows, custom
  chrome). Ngotak cannot override them.
- Layout and workspace restore matches windows by bundle identifier and title;
  renamed documents may not match.
- Multi-display, Spaces, and upgrade-path scenarios have **not** been manually
  tested for this release candidate. See `RELEASE_QA.md`.
- No license has been chosen yet.

## Installation

No release has been published yet. If the `v1.3.0` assets are not available,
build from source with [INSTALLATION.md](INSTALLATION.md#building-from-source)
until a signed release exists. For a published release:

1. Download `Ngotak-1.3.0.dmg` and its `SHA256SUMS.txt`.
2. Open it and drag **Ngotak** to **Applications**.
3. Launch Ngotak and grant Accessibility permission.
4. Quit and reopen Ngotak after granting.

Full instructions: [INSTALLATION.md](INSTALLATION.md).
Problems: [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Verifying the download

```sh
shasum -a 256 -c SHA256SUMS.txt
codesign --verify --strict --verbose=2 /Applications/Ngotak.app
spctl -a -vv --type execute /Applications/Ngotak.app
```

`spctl` should report `source=Notarized Developer ID`. This release candidate
is **not** notarized, so `spctl` will reject it; do not distribute it as a
final release.

## Release assets (planned)

| File | Purpose |
| --- | --- |
| `Ngotak-1.3.0.dmg` | Installer disk image |
| `Ngotak-1.3.0.zip` | Zipped app for scripted installs |
| `SHA256SUMS.txt` | Checksums for both |
| `RELEASE_NOTES.md` | This document |

## Upgrade notes

Settings, layouts, workspace profiles, and the todo list live in
`~/Library/Application Support/Ngotak/` and are preserved across upgrades.
After replacing the app, verify Accessibility is still granted; if not, remove
and re-add Ngotak in System Settings.
