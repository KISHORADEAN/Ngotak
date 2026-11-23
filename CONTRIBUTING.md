# Contributing to Ngotak

Thanks for helping. Ngotak is a small native macOS app; the bar is "does it
build, does it have a test, does it keep the existing behaviour".

## Requirements

- macOS 13 or later
- Xcode command line tools (`xcode-select --install`); a full Xcode install is
  not required to build or test
- Swift 5.9 or later (the package declares `swift-tools-version:5.9`)

## Build and test

```sh
swift build            # debug
swift build -c release # release
swift test             # 36 unit tests
./build.sh             # package dist/Ngotak.app (ad-hoc signed, dev only)
```

The app is a Swift Package Manager executable target, not an Xcode project.
Keep it that way unless there is a concrete reason to change it.

## Project layout

| Path | Purpose |
| --- | --- |
| `Sources/Ngotak/AppDelegate.swift` | Menu bar, lifecycle, wiring |
| `Sources/Ngotak/WindowManager.swift` | AX window actions |
| `Sources/Ngotak/WindowGeometry.swift` | Pure geometry math (unit tested) |
| `Sources/Ngotak/MagneticSnap*.swift` | Magnetic snap engine and math |
| `Sources/Ngotak/Workspace*.swift` | Profiles, persistence, snapshots |
| `Sources/Ngotak/Intelligence*.swift` | On-device suggestions |
| `Sources/Ngotak/Spaces.swift` | Private SkyLight integration |
| `Sources/Ngotak/SettingsWindowController.swift` | Settings UI |
| `Tests/NgotakTests/` | XCTest suite |
| `scripts/` | Release, signing, notarization, DMG |
| `Tools/` | Icon generation and one-off utilities |

## Rules

1. **No new dependencies.** The project has zero package dependencies; keep it
   that way unless there is no reasonable alternative.
2. **No network code.** Ngotak is local-first. A change that adds networking
   must update `PRIVACY.md` and `SECURITY.md` in the same pull request.
3. **Never force-cast foreign data.** Accessibility values come from other
   processes. Check `CFGetTypeID` and use `unsafeDowncast` only after the
   check. `as!` on AX/CG values is a crash waiting to happen.
4. **Private APIs stay isolated.** Anything touching SkyLight/CGS belongs in
   `Spaces.swift`, must be dynamically resolved, must be gated by OS version,
   and must degrade to `false`.
5. **Preserve user data.** Corrupt stores are quarantined, never overwritten.
   Migrations must be additive and tested.
6. **Test pure logic.** Geometry, persistence, shortcut parsing, and planners
   should be testable without a running `NSApplication`. Add a test with the
   fix.
7. **Accessibility is a promise.** If a user denies permission, tell them what
   to do. Never fail silently.

## Pull requests

- Keep the diff focused; one concern per PR.
- Describe what you tested and on which macOS version and architecture.
- State clearly what you did **not** test (multi-display, Spaces, Intel, etc.).
- `swift build -c release` and `swift test` must pass.
- Shell scripts must pass `bash -n`.

## Reporting bugs

Include:

- Ngotak version (About dialog) and build number
- macOS version and architecture
- Number of displays and whether they differ in scaling
- Whether Accessibility is granted
- Steps to reproduce, expected vs actual
- Output of `Ngotak --shortcut-collisions` when shortcuts are involved

Security issues go through [SECURITY.md](SECURITY.md), not the public tracker.

## Code style

Match the file you are editing. The existing code uses:

- 4-space indentation, ~100 column soft limit
- `// MARK:` sections
- British spelling in prose comments ("behaviour"), US spelling in identifiers
- `print("Ngotak: …")` for operational logging; no logging framework

## License

By contributing you agree that your contribution is licensed under the same
terms as the project. See [LICENSE](LICENSE) — the final license choice is
pending (see the note in that file).
