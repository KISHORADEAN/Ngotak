# Ngotak

A native macOS menu-bar window manager — an independent, clean-room reimplementation
inspired by **Rectangle Pro** (`/Applications/Rectangle Pro.app`, v3.101).

Ngotak snaps, resizes, centers, and moves windows between displays with global
keyboard shortcuts. Drag a window onto a custom snap area to snap it, or hold
**⌃⌥** while dragging to a screen edge or corner.

> Ngotak is not affiliated with, endorsed by, or shipped by the authors of
> Rectangle or Rectangle Pro. No Rectangle Pro code or assets are used; behavior was
> observed from the installed binary and reimplemented from scratch.

## What was reverse-engineered

Target analysis (static, no execution instrumentation):

| Property | Observed value |
| --- | --- |
| Bundle | `/Applications/Rectangle Pro.app` |
| Version | 3.101 (build 246) |
| Bundle ID | `com.knollsoft.Hookshot` |
| Binary | Universal Mach-O (arm64 + x86_64), ~22 MB bundle |
| UI stack | Native Swift + AppKit (storyboards: Main, Settings, Custom, Reticle, CursorMovement, Welcome) |
| Window control | macOS Accessibility API (`AXUIElement`, `AXFocusedWindow`, `AXPosition`, `AXSize`) |
| Shortcuts | Carbon global hotkeys, with a separate `KeyBind` recorder module |
| Other subsystems | Snap areas + reticle, window throw, stash, todo sidebar, layouts, per-display specs, Pin mode, Sparkle updater, Paddle licensing |

The target's complete `*Calculation` family (halves, corners, thirds, fourths,
sixths, eighths, ninths, two-thirds variants, next/previous display, nudge,
resize, maximize height/width, center variants, gaps) informed the action set
implemented here.

## Implemented in Ngotak 1.2

- Menu-bar agent (`LSUIElement`), no Dock icon.
- Accessibility-based move/resize for the focused window.
- 100+ window actions, including:
  - Halves, four corners, thirds, two-thirds, fourths
  - Sixths, eighths, ninths, fifths
  - Corner two-thirds, vertical thirds and two-thirds
  - Maximize, almost maximize, maximize height / width
  - Center, center half, center prominently, center three-fourths
  - Move to center, reasonable size
  - Next / previous display (preserve position) and move-to-display (fill)
  - Larger / smaller, move left/right/up/down
  - Toggle full screen, minimize, minimize others, hide app, unminimize all, cascade
  - Stash left/right/top/bottom (off-screen parking slots) and stash tabs 1–3 per
    side (toggle to park/unpark a specific slot), unstash all
  - Pin window, restore the pre-snap frame
  - Spaces: next/previous space, move window to adjacent space, move window to
    Space 1–10
- Repeated half actions cycle **½ → ⅔ → ⅓** (configurable).
- **Chain stages**: any action can have a list of normalized frames it cycles
  through; `chainNext` advances the last staged action. Configure in
  `config.json` (`repetitionStages`).
- **Custom snap areas**: create arbitrary drop targets in Settings → Snap Areas by
  dragging on a visual display preview. Each area can be limited to a display and to
  landscape/portrait orientation. Drag a window onto an area with **no modifier** to
  snap to it.
- **Edge snapping**: hold **⌃⌥** while dragging to any screen edge/corner; a
  translucent preview appears and the window snaps on release.
- **Reticle**: optional full-screen zone grid while dragging; drop on the highlighted
  zone to snap (Settings → Extras).
- **Window throw**: flick a window horizontally fast enough and it flies to the next
  display; hold **⌘** on release for a long throw that keeps size/position.
- **Mouse triggers**: mouse-button shortcuts and hold-a-modifier-combo triggers
  (Settings → Extras toggles; assignments live in `config.json`).
- Per-edge gaps (left/right/top/bottom), uniform gap, notch gap, optional gaps on
  maximize.
- **Spanning**: optionally treat all connected displays as one large desktop so
  zones cover every screen (Settings → Extras → Displays).
- **App rules**: per-app snap-on-open — when a configured app opens a window it is
  immediately snapped (Settings → Extras → App Rules).
- **Menu bar icon**: monochrome or accent-colored symbol, adjustable size, or
  completely hidden (Settings → Extras → Menu Bar Icon).
- Move animations: window geometry changes tween over a configurable duration
  (Settings → Extras).
- Ignore list for apps with non-standard drag behavior.
- Double-click title bar to maximize/restore (optional).
- Move the cursor with windows across displays (optional).
- **Layouts**: save the current arrangement, apply it later, and mark a layout as
  auto-restore when its displays reconnect. Windows are matched by bundle ID and
  title (with a case-insensitive regex fallback on the saved title), so layouts
  keep working when window titles change. Stored in
  `~/Library/Application Support/Ngotak/layouts.json`.
- **Todo list** (floating panel) persisted to `todo.json`; Todo Mode docks it to a
  screen edge as a persistent sidebar. In Todo mode, stashing a window also files
  its title in the list so parked windows can be tracked as tasks.
- Config export/import from Settings → General.
- Haptic feedback when a snap lands.
- Configurable global shortcuts (including modifier-free keys via the “allow any
  shortcut” option), duplicate handling, and restore-defaults.
- Launch at login (per-user LaunchAgent).
- Settings persisted to `~/Library/Application Support/Ngotak/config.json`.

## Default shortcuts

All use **⌃⌥** unless noted.

| Action | Shortcut |
| --- | --- |
| Left / Right / Top / Bottom Half | `←` `→` `↑` `↓` |
| Top Left / Top Right / Bottom Left / Bottom Right | `U` `I` `J` `K` |
| Maximize | `↩` |
| Almost Maximize | `M` |
| Center | `C` |
| Center Half | `D` |
| Center Prominently | `P` |
| First / Center / Last Third | `1` `2` `3` |
| First / Last Two Thirds | `H` `G` |
| Fourths | `4` `5` `6` `7` |
| Restore | `⌫` |
| Next / Previous Display | `⌃⌥⌘→` / `⌃⌥⌘←` |
| Larger / Smaller | `=` / `-` |
| Move Left/Right/Up/Down | `⌃⌥⇧` + arrow |
| Stash Left/Right/Top/Bottom | `⌃⌥A` `S` `T` `B` |
| Stash Left Tabs 1–3 | `⌃⌥⇧A` `S` `D` |
| Stash Right Tabs 1–3 | `⌃⌥⌘A` `S` `D` |
| Stash Top Tabs 1–3 | `⌃⌥⇧Q` `W` `E` |
| Stash Bottom Tabs 1–3 | `⌃⌥⌘Q` `W` `E` |
| Unstash All | `⌃⌥⇧H` |
| Next Chain Stage | `⌃⌥⇧↩` |

Spaces actions ship unbound. Unstash-tab shortcuts ship unbound; bind them in
Settings → Shortcuts.

Every shortcut can be changed or cleared in **Settings → Shortcuts**. Sixths, eighths,
ninths, fifths and the window-management actions ship unbound.

## Build

Requirements: macOS 13+, Command Line Tools (Swift 5.9+). Xcode is **not** required.

```bash
./build.sh              # release build + ad-hoc signed dist/Ngotak.app
open dist/Ngotak.app
```

Optional app icon regeneration (already committed as `Resources/Ngotak.icns`):

```bash
./Tools/make-icon.sh
```

Debug build:

```bash
swift build
./build.sh debug
```

## First run

1. Ngotak opens its Settings window on every manual launch (the login item passes
   `--background`, so it starts quietly at login).
2. macOS asks for **Accessibility** permission. Enable Ngotak in
   *System Settings → Privacy & Security → Accessibility*.
3. If snapping does nothing, toggle Ngotak off/on in that list, or relaunch the app.

### "It looks like the app didn't open"

Ngotak is a menu-bar-only agent (`LSUIElement`): it has **no Dock icon**. Look for
the split-rectangle icon in the menu bar (you can also open it again from Finder —
that brings the Settings window forward).

If Finder refuses to launch a freshly built copy, it is an ad-hoc signed local
build. Either right-click → **Open**, or clear the quarantine flag:

```bash
xattr -dr com.apple.quarantine dist/Ngotak.app
open dist/Ngotak.app
```

Rebuilding changes the ad-hoc signature, so macOS may ask for Accessibility again.

### Running alongside Rectangle Pro

Both apps ship the same default ⌃⌥ bindings. Quit one of them, or change the
conflicting shortcuts in Ngotak's Settings → Shortcuts, otherwise one app wins
nondeterministically.

### Self-test

A hidden diagnostic snaps the frontmost (or named) app's focused window and
restores it:

```bash
./dist/Ngotak.app/Contents/MacOS/Ngotak --snap-test
./dist/Ngotak.app/Contents/MacOS/Ngotak --snap-test TextEdit
./dist/Ngotak.app/Contents/MacOS/Ngotak --perform topLeftNinth TextEdit
./dist/Ngotak.app/Contents/MacOS/Ngotak --area-test TextEdit
./dist/Ngotak.app/Contents/MacOS/Ngotak --frames
./dist/Ngotak.app/Contents/MacOS/Ngotak --spaces-dump
./dist/Ngotak.app/Contents/MacOS/Ngotak --set-frame 100 100 800 600 TextEdit
./dist/Ngotak.app/Contents/MacOS/Ngotak --layout-dump
./dist/Ngotak.app/Contents/MacOS/Ngotak --shortcut-collisions
```

`--frames` prints the computed frame for every action on the main display.
`--perform` snaps a named app's focused window to one action; `--area-test` uses
the first configured custom snap area. `--spaces-dump` lists the managed Spaces and
is read-only. `--set-frame` sets an absolute frame (useful for recovery).
`--shortcut-collisions` prints any duplicate default keyboard shortcuts (the
default set ships clean). Diagnostics fall back to the app's main/first window
when nothing is focused.

Note: when the screen is locked (or the display sleeps), macOS hides windows from
the Accessibility API, so geometry-dependent diagnostics report no windows. Unlock
the display first.

Ngotak needs Accessibility only to read and set window geometry. It does not
inspect window contents.

## Project layout

```
Package.swift
Sources/Ngotak/
  main.swift                  App entry point + hidden diagnostics
  AppDelegate.swift           Menu bar, hotkeys, layouts, todo wiring
  Models.swift                Actions, shortcuts, snap areas, config persistence
  WindowManager.swift         Accessibility frame engine + all calculations
  Spaces.swift                Mission Control / Spaces integration (CGS private API)
  AppRules.swift              Per-app snap-on-open rules (AX window observer)
  HotKeyManager.swift         Carbon global hotkeys
  DragSnapManager.swift       Custom-area + edge/corner drag detection
  SnapOverlay.swift           Translucent snap preview
  ReticleController.swift     Reticle zone grid controller
  ReticleOverlay.swift        Reticle overlay window
  ThrowManager.swift          Velocity-based window throw between displays
  MouseTriggerManager.swift   Mouse-button + modifier-only triggers
  SettingsWindowController.swift  General / Shortcuts / Snap Areas / Extras UI
  Layouts.swift               Save, apply and auto-restore window layouts
  Todo.swift                  Floating todo list + persistence
  LaunchAtLogin.swift         LaunchAgent helper
  Diagnostics.swift           Hidden self-checks
Resources/Info.plist
Resources/Ngotak.icns
Tools/make_icon.swift, Tools/make-icon.sh
build.sh
```

## Known limitations (vs. Rectangle Pro)

Still not implemented in this version:

- Mouse-button and modifier-only trigger *recording UI* — assignments must be
  written into `config.json` (`mouseButton` on a shortcut; `modifierOnlyTriggers`
  for combos); the Extras tab only toggles the features. Next/Previous Space
  uses synthetic ⌃← / ⌃→, so the Mission Control keyboard shortcuts must stay
  enabled in System Settings → Keyboard → Keyboard Shortcuts.
- Stage Manager-specific handling, iCloud config sync, Sparkle updates, and
  Paddle licensing (Rectangle Pro 3.101 ships no AppleScript dictionary either)
- Layout auto-restore is heuristic (matching apps by bundle ID and windows by
  title); stash-to-todo is a one-way note written at park time, not a live view

Frame math uses the screen's visible frame (menu bar and Dock excluded), per-edge or
uniform gaps, and optional notch clearance. Windows that are full-screen are ignored.
A few apps with non-standard window implementations may refuse AX geometry changes;
relaunch that app or add it to the ignore list.
