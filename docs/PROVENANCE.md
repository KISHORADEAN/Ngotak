# Provenance

Ngotak is an independent, clean-room implementation. It contains no code,
assets, or resources from any other window manager.

## How the action set was derived

The feature set was informed by observing the behaviour of a commercially
available macOS window manager that was installed on the development machine.
The observation was **static and behavioural only**: no code was copied, no
binaries were decompiled into source, and no assets were reused.

Recorded properties of the reference application (for traceability only):

| Property | Observed value |
| --- | --- |
| Version | 3.101 (build 246) |
| Binary | Universal Mach-O (arm64 + x86_64) |
| UI stack | Native Swift + AppKit |
| Window control | macOS Accessibility API (`AXUIElement`, `AXFocusedWindow`, `AXPosition`, `AXSize`) |
| Shortcuts | Carbon global hotkeys with a separate recorder module |
| Subsystems | Snap areas, reticle, window throw, stash, todo sidebar, layouts, per-display specs, pin mode, updater, licensing |

The reference application's `*Calculation` family (halves, corners, thirds,
fourths, sixths, eighths, ninths, two-thirds variants, next/previous display,
nudge, resize, maximise height/width, centre variants, gaps) informed the action
list in `WindowManager.swift`. Every calculation in Ngotak was written from
scratch and is covered by `Tests/NgotakTests/WindowGeometryTests.swift` and
`MagneticSnapGeometryTests.swift`.

## What was deliberately not copied

- No icons, sounds, or images from the reference app.
- No bundle identifiers, class names, or file names from the reference app.
- No licensing, trial, or payment code. Ngotak has no licensing subsystem.
- No Sparkle updater in 1.3 (see [UPDATE_SYSTEM.md](UPDATE_SYSTEM.md)).

## Trademarks

Ngotak is not affiliated with, endorsed by, or sponsored by the authors of any
other window manager. Product names mentioned in this repository are the
trademarks of their respective owners and are used only for factual reference.
