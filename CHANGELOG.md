# Changelog

All notable changes to Ngotak are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions use `MAJOR.MINOR.PATCH`.

## [1.3.0] — unreleased

### Added

- **Magnetic Snap** — while dragging with no modifier, windows are pulled
  toward display edges, display centres, and other windows. Enter distance,
  strength, animated commit, preview overlay, and per-app exclusions are
  configurable. Detection is pure geometry; the frame is written once on
  release.
- **Workspace Profiles** — save, rename, duplicate, delete, and import/export
  named arrangements of application windows. Geometry is stored per display
  UUID, so profiles survive resolution changes; missing displays fall back to
  the main screen with an explicit report. Starter profiles are seeded once.
- **Ngotak Intelligence** — local, rule-based workspace suggestions. No
  network, API keys, or model files. Rules match running application groups,
  expose confidence and priority, support cooldowns, and never move a window
  without an explicit Apply.
- **Unit test suite** — 59 XCTest cases covering magnetic snap geometry,
  Intelligence rules and cooldowns, workspace matching/persistence/migration,
  and shared window geometry.

### Changed

- Settings now uses a sidebar with a dedicated Appearance pane, semantic design
  tokens, grouped section labels, and readable hint text. Controls that depend
  on a disabled feature are disabled with it. Every settings pane groups
  related controls into cards with native switches and trailing controls, and
  Keyboard Shortcuts gains a search field and feedback when a combination is
  already taken.
- Destructive settings actions (clearing ignored apps, exclusions, suggestion
  history, completed tasks, and deleting a snap area) ask for confirmation.
  Invalid numeric input and failed config import/export or launch-at-login
  changes now show feedback instead of failing silently.
- The Snap Areas pane scrolls at small window sizes, shows an empty state, and
  lets an existing area be dragged to a new position on the preview. The todo
  list gains per-row delete, strikethrough for completed tasks, and an empty
  state.
- The Intelligence card uses native popover material, appears on the screen
  under the pointer, makes Dismiss the default action, closes on Escape, pauses
  auto-dismiss while the pointer rests on it, and states that Ngotak moves
  windows only when Apply is clicked.
- Window move animations respect Reduce Motion.
- Corrupt persistence files are quarantined as `<name>.corrupt-<timestamp>`
  instead of being overwritten, so the only copy of a user's data is never
  destroyed.
- Private SkyLight/CGS calls are gated by macOS version and resolved
  dynamically; a missing symbol degrades to a reported failure instead of a
  crash.
- Accessibility values are type-checked with `CFGetTypeID` before use; forced
  casts of foreign AX data were removed.
- `build.sh` no longer swallows signing failures and no longer uses
  `codesign --deep`.

### Fixed

- Release build failed on Swift 6 toolchains ("conditional downcast to
  CoreFoundation type will always succeed").
- About dialog reported version 1.2.
- A second launch could start a second agent that fought over hotkeys and the
  LaunchAgent label. Ngotak now activates the existing instance and exits.
- Accessibility permission revoked while running failed silently. It is now
  detected on activation and reported with a button to the right settings pane.
- Carbon hotkeys, event taps, and AX observers were not released on quit.
- Launch-at-login could drift from the saved preference; it is reconciled at
  startup.

### Security

- Documented the privacy model: no networking code, no telemetry, no cloud
  dependency ([PRIVACY.md](PRIVACY.md)).
- Added a vulnerability disclosure policy ([SECURITY.md](SECURITY.md)) and a
  release security checklist ([RELEASE_SECURITY_CHECKLIST.md](RELEASE_SECURITY_CHECKLIST.md)).

### Known limitations

- The 1.3 artifact is **arm64 only**; Intel Macs need a universal build, which
  has not been produced or tested.
- Spaces features depend on private APIs and may break on a future macOS.
- The project has no license yet; the choice is pending the release owner.
  See [LICENSE](LICENSE).

## [1.2.0]

Baseline release. Menu-bar agent with 100+ Accessibility-based window actions,
edge snapping, custom snap areas, reticle, window throw, stash, mouse triggers,
per-app rules, layouts, todo list, launch at login, and configurable global
shortcuts.

[1.3.0]: #130--unreleased
