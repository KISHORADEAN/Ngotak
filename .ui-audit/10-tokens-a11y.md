# UI Tokens & Accessibility Audit — Ngotak

Scope: all UI construction in `Sources/Ngotak/*.swift`. Static read/grep only; no build, no run, no screenshots.
Line numbers are from the current working tree. Anything not provable from source is marked **UNVERIFIED**.

UI-bearing files: `SettingsWindowController.swift` (2435 lines, almost all UI), `Todo.swift`, `IntelligenceSuggestionPanel.swift`, `SnapOverlay.swift`, `ReticleOverlay.swift`, `AppDelegate.swift` (status item, menus, alerts). `Diagnostics.swift` is CLI `print` only; `main.swift` has no UI.

---

## COLOR INVENTORY

### Literal colors
**None.** Zero hex literals, zero `CGColor`, zero `NSColor(red:…)` / `NSColor(srgb:)` / `NSColor(calibrated…)` / `NSColor(named:)`. Verified by grep over `Sources/Ngotak`. Every color is a dynamic semantic system color, optionally with an alpha multiplier. No asset catalog exists (`find` for `*.xcassets` / `*.colorset` returned nothing).

### Explicit NSColor calls

| # | file:line | Value | Used for | Semantic? | Dark-mode risk |
|---|-----------|-------|----------|-----------|----------------|
| 1 | `SnapOverlay.swift:46` | `controlAccentColor.withAlphaComponent(0.22)` | Snap preview fill | Yes | Safe (dynamic). Contrast over arbitrary wallpaper not guaranteed. |
| 2 | `SnapOverlay.swift:48` | `controlAccentColor.withAlphaComponent(0.9)` | Snap preview stroke | Yes | Safe |
| 3 | `ReticleOverlay.swift:94` | `controlAccentColor` | Base for grid/highlight/crosshair | Yes | Safe |
| 4 | `ReticleOverlay.swift:123` | `labelColor` / `secondaryLabelColor` + alpha `min(1, opacity*1.2)` | Zone label text | Yes | Safe color, but alpha can reach **0.06** at min opacity (see A11Y GAPS). |
| 5 | `SettingsWindowController.swift:116` | `controlAccentColor.withAlphaComponent(0.14)` | Shortcut recorder fill while recording | Yes | Safe |
| 6 | `SettingsWindowController.swift:118` | `controlBackgroundColor` | Shortcut recorder fill idle | Yes | Safe |
| 7 | `SettingsWindowController.swift:122` | `controlAccentColor` | Shortcut recorder stroke while recording | Yes | Safe |
| 8 | `SettingsWindowController.swift:125` | `separatorColor` | Shortcut recorder stroke idle | Yes | Safe |
| 9 | `SettingsWindowController.swift:143` | `controlAccentColor` / `secondaryLabelColor` / `labelColor` | Recorder text ("Type shortcut…"/"Not set"/value) | Yes | Safe |
| 10 | `SettingsWindowController.swift:177` | `windowBackgroundColor` | Snap-area preview background | Yes | Safe |
| 11 | `SettingsWindowController.swift:183` | `underPageBackgroundColor` | Simulated screen fill | Yes | Safe |
| 12 | `SettingsWindowController.swift:185` | `secondaryLabelColor.withAlphaComponent(0.35)` | Screen outline | Yes | Low-contrast in both modes |
| 13 | `SettingsWindowController.swift:192` | `secondaryLabelColor.withAlphaComponent(0.12)` | Menu-bar hint fill | Yes | Very low contrast; effectively decorative |
| 14 | `SettingsWindowController.swift:200` | `controlAccentColor.withAlphaComponent(selected ? 0.45 : 0.22)` | Snap area fill | Yes | Safe |
| 15 | `SettingsWindowController.swift:202` | `controlAccentColor` (selected) / `.withAlphaComponent(0.7)` | Snap area stroke | Yes | Safe |
| 16 | `SettingsWindowController.swift:208` | `labelColor` | Snap area name | Yes | Safe |
| 17 | `SettingsWindowController.swift:223` | `controlAccentColor.withAlphaComponent(0.3)` | Drag-creation rect fill | Yes | Safe |
| 18 | `SettingsWindowController.swift:225` | `controlAccentColor` | Drag-creation rect stroke | Yes | Safe |
| 19 | `SettingsWindowController.swift:232` | `secondaryLabelColor` | Preview hint text | Yes | 10 pt + secondary = low |
| 20 | `AppDelegate.swift:222` | `.controlAccentColor` (`contentTintColor`) | Menu bar icon "Accent" style | Yes | Safe; non-template icon |
| 21 | `SettingsWindowController.swift:1538` | `.systemGreen` / `.systemOrange` | Accessibility permission status text | Yes | Safe (dynamic), and redundant with text |
| 22 | `SettingsWindowController.swift:2342` | `.disabledControlTextColor` | Disabled Intelligence rule row | Yes | Safe, but **color-only state** |
| 23 | `Todo.swift:193` | `.secondaryLabelColor` / `.labelColor` | Todo row text (done/pending) | Yes | Safe |
| 24 | `IntelligenceSuggestionPanel.swift:59,63,72` | `.labelColor` / `.secondaryLabelColor` | Suggestion title/rationale/confidence | Yes | **UNVERIFIED** on `.hudWindow` material (see below) |

### Grouped semantic text colors
`.secondaryLabelColor` is assigned at ~40 sites, e.g. `SettingsWindowController.swift:444,455,485,544,551,562,587,608,625,678,744,797,833,851,861,870,920,960,976,993,1084,1106,1128,1135,1167,1174,1198,1205,1231,1244,1251,1291,1307,1383,1471,1578,1635,2329,2359,2370`; `.tertiaryLabelColor` at `SettingsWindowController.swift:653` (11 pt footer). `.labelColor` at `SettingsWindowController.swift:143,208`, `Todo.swift:193`, `IntelligenceSuggestionPanel.swift:59`, `ReticleOverlay.swift:123`. All dynamic.

### Dark-mode verdict
- No literal color can hard-break dark mode. All values are semantic/dynamic.
- **Only real risk:** `IntelligenceSuggestionPanel.swift:35-40` uses `NSVisualEffectView(material: .hudWindow)` with `.labelColor`/`.secondaryLabelColor` text (`:59,63,72`) and no explicit `appearance`. A HUD material is dark by convention; if `.labelColor` resolves for a light app appearance, contrast can fail. **UNVERIFIED** without running.
- Alpha-based custom drawing (`0.12`, `0.14`, `0.22`, `0.35`) adapts hue but not perceived contrast; it weakens in both modes, more visibly in light mode. No increase-contrast variants exist.
- Alpha inventory (de facto color tokens): `0.12, 0.14, 0.22, 0.3, 0.35, 0.45, 0.7, 0.9` plus reticle factors `0.15, 0.35, 0.4, 0.6, 0.9` (`ReticleOverlay.swift:95-98,139`).

---

## TYPOGRAPHY INVENTORY

No custom fonts, no bundled fonts, no monospaced fonts, no `NSFont.preferredFont(forTextStyle:)` / semantic text styles. Everything is explicit `NSFont.systemFont` / `boldSystemFont` or AppKit default (system 13 regular for unstyled labels/buttons).

| Size | Weight | file:line | Role |
|------|--------|-----------|------|
| 15 | semibold | `IntelligenceSuggestionPanel.swift:58` | Suggestion card title |
| 13 | bold | `SettingsWindowController.swift:437,462,523,603,635,672,1573` | Settings section headers ("Permissions", "Dragging", "Gaps", "Ignored Apps", "Configuration", extras headers, "Snap Areas") |
| 13 | regular (default, no font set) | ~58 `NSTextField(labelWithString:)` sites, e.g. `SettingsWindowController.swift:443,536,561,739,824,860,968,985,1083,1105,1127,1166,1197,1230,1243,1290,1500,1595,1609,1624,1626,1634`; `Todo.swift:194` pending items | Body/labels/field captions |
| 12 | regular | `IntelligenceSuggestionPanel.swift:62`; `Todo.swift:194` done items | Rationale; done todo text |
| 12 | medium | `SettingsWindowController.swift:147` | Shortcut recorder value |
| 11 | regular | `SettingsWindowController.swift:624,654,745,921,961,1384`; `IntelligenceSuggestionPanel.swift:71` | Ignored apps, footer, workspace summary, excluded apps, context label, empty app rules, confidence label |
| 10 | medium | `SettingsWindowController.swift:207`; `ReticleOverlay.swift:122` | Snap-area name; reticle zone label |
| 10 | regular | `SettingsWindowController.swift:231` | Snap-area preview hint |
| 10 | bold | `SettingsWindowController.swift:1470` | Shortcut category header (uppercased) |

### Inconsistencies
- **Three body/secondary sizes: 11, 12, 13** for the same visual role (hints/summaries). Wrapping hints default to 13 (`:453,483,606,728,811,936,1016,1074,1118,1152,1184,1215,1222,1265,1282,1576`), while one-line hints/summaries are 11 (`:624,745,921,961`) and the suggestion rationale is 12 (`IntelligenceSuggestionPanel.swift:62`).
- Section headers are 13 bold in settings panes (`:437,462,…`) but shortcut category headers are 10 bold (`:1470`) — same hierarchy level, different size/weight.
- 10 pt is used for three different roles: overlay label (medium), preview hint (regular), section header (bold).
- Todo text shrinks 13→12 when done (`Todo.swift:194`), causing reflow.
- No text style / accessibility-size response; all sizes are fixed.

---

## SPACING VALUES

### Layout spacing values in use
| Value | Where (file:line) | Role |
|-------|-------------------|------|
| 4 | `SettingsWindowController.swift:1029` | Intelligence history row stack |
| 6 | `SettingsWindowController.swift:1020,1272` | Intelligence/app-rules row stack |
| 8 | `SettingsWindowController.swift:556,649,752,765,780,910,1001,1632,1650`; `IntelligenceSuggestionPanel.swift:47,86`; `Todo.swift:140` | Horizontal button rows, spacer height, suggestion stack/buttons, coordinate/preset rows, input→Add gap |
| 10 | `SettingsWindowController.swift:535,578,614,640,733,823,841,859,967,984,1082,1104,1126,1165,1192,1229,1289,1345,1456,1567,1584,1603,1615`; `IntelligenceSuggestionPanel.swift:68`; `Todo.swift:137,144` | Most horizontal label+field rows; Shortcuts pane stack |
| 12 | `SettingsWindowController.swift:417,442,707,1053,1498,1670`; `Todo.swift:134,135,136,138,142,143` | Vertical pane stacks, accessibility row, shortcut row, preview→controls, Todo margins |
| 14 | `IntelligenceSuggestionPanel.swift:53,54` | Suggestion card top/bottom padding |
| 16 | `IntelligenceSuggestionPanel.swift:51,52`; `SettingsWindowController.swift:1666` | Suggestion card side padding; snap preview top |
| 18 | `SettingsWindowController.swift:1476`; `:173` | Custom gap after shortcut header; preview canvas inset |
| 20 | `SettingsWindowController.swift:425,715,1061,1462,1463,1464,1465,1664,1665,1668,1669` | Shortcuts/Snap-Area pane margins; top margin of other panes |
| 24 | `SettingsWindowController.swift:423,424,426,713,714,716,1059,1060,1062` | General/Workspace/Magnetic/Intelligence/Extras pane margins |
| 40 | `Todo.swift:139` | Todo input bottom offset |
| 1 / 2 | `SnapOverlay.swift:43`; `SettingsWindowController.swift:112,198`; `ReticleOverlay.swift:120` | Stroke insets / label insets |

Distinct layout spacing values: **11** (`4,6,8,10,12,14,16,18,20,24,40`). **No scale, no constants.**

### Near-duplicates (same role, different number)
- Horizontal row spacing: **8 vs 10 vs 12** (`:556,752,765,780,910,1001,1632,1650` vs `:535,733,823,841,859,967,984,1082,…` vs `:442,1498`).
- Pane margins: **20 vs 24** (`:1462-1465,1664-1669` vs `:423-426,713-716,1059-1062`), and top **20** vs side **24** in the same pane.
- Vertical stack spacing: **10 vs 12** (`:1456` vs `:417,707,1053`).
- Suggestion card padding: **14** top/bottom vs **16** sides (`IntelligenceSuggestionPanel.swift:51-54`).
- Numeric field widths for the same role: **52** (`:568` edge gaps), **60** (`:990,1203,1641`), **64** (`:541,584,829,847`), **80** (`:973,1133,1172,1249`) — four widths for "number entry".
- No **7** or **9** px values exist anywhere. The smallest gap is 4; nearest duplication is 8/10/12.

### Hardcoded widths/heights (layout, not tokens)
- Settings window 880×660, min 760×520 (`SettingsWindowController.swift:344,349`).
- Separator width fixed **720** (`:664`) while panes use 20/24 side margins. At min width 760, 720 + 48 = 768 > available width → **UNVERIFIED autolayout conflict / horizontal overflow**.
- `preferredMaxLayoutWidth` **720** at 11 sites (`:456,486,609,628,679,746,798,923,2345,2373`) and **820** at `:1579` — hardcoded, not derived from the window.
- Popup/field widths 240/280 (`:737,1588,1607`); label column 280 (`:1501`); slider widths 140/180 (`:865,1109,1305`); preview height 260 (`:1667`); shortcut row height 32 (`:1523`); recorder intrinsic 170×26 (`:24`).
- Todo panel 320×420 (`Todo.swift:87`), row height 24, columns 24/260 (`:107,111,113`).
- Suggestion panel 360×164 (`IntelligenceSuggestionPanel.swift:20`), progress bar width 150 (`:80`).
- Alert accessory fields 260×24 (`SettingsWindowController.swift:2127,2158`; `AppDelegate.swift:400`).

---

## RADII

| Radius | file:line | Used for |
|--------|-----------|----------|
| 6 | `SettingsWindowController.swift:113-114` | Shortcut recorder control |
| 6 | `SettingsWindowController.swift:198` | Snap area rectangles |
| 10 | `SettingsWindowController.swift:181-182` | Simulated screen in snap-area preview |
| 10 | `SnapOverlay.swift:44-45` | Snap preview window |
| 12 | `IntelligenceSuggestionPanel.swift:40` | Suggestion card (`NSVisualEffectView.layer.cornerRadius`) |

Distinct radii: **3** (`6, 10, 12`). No radius tokens. No 4/8. Border widths are also ad hoc: 1, 1.5, 2, 3 (`SnapOverlay.swift:49`, `ReticleOverlay.swift:106,111,142`, `SettingsWindowController.swift:123,126,186,203`).

---

## EXISTING TOKENS

**None.** There is no `DesignSystem.swift`, `Theme.swift`, `Tokens.swift`, `Metrics.swift`, `Palette.swift`, color asset catalog, or shared spacing/radius/font constants. Verified by grep for token-like enums/structs/lets and by `find` for `.xcassets`/`.colorset`/`.xib`/`.storyboard`. `Package.swift` declares no resources. All visual values are inline literals at each construction site. `Config` values (e.g. `reticleOpacity`, `menuBarIconSize`) are user behavior settings, not design tokens.

---

## A11Y GAPS

### Usage counts (whole `Sources/Ngotak`)
| API | Count | Notes |
|-----|-------|-------|
| `setAccessibilityLabel` | **1** | `Todo.swift:188` only (done checkbox) |
| `accessibilityLabel` (getter) | **0** | — |
| `setAccessibilityRole` / `Value` / `Help` / `Title` | **0** | — |
| `toolTip` | **19** | `SettingsWindowController.swift:755,758,772,782,784,791,817,830,848,866,880,887,900,948,955,1003,2344,2372`; `AppDelegate.swift:223` |
| `accessibilityDescription` | **1** | `AppDelegate.swift:219` (menu bar symbol) |
| `nextKeyView` | **0** | — |
| `focusRingType` / `drawFocusRingMask` | **0** | — |
| `NSWorkspace.shared.accessibilityDisplay*` | **0** | — |

### Control inventory (construction sites → runtime instances)
| Control | Sites | Runtime notes |
|---------|-------|---------------|
| `NSButton` | 49 (23 checkbox + 26 push) | ~180 in Settings: +126 shortcut "Clear" buttons (`:1510`), +3 workspace edit, +4 presets, +N app-rule "Remove" |
| Editable `NSTextField` | 16 | Numeric/name inputs |
| `NSSlider` | 3 | `:862,1107,1303` |
| `NSPopUpButton` | 8 | `:734,1085,1232,1292,1350,1585,1616,1620` |
| `NSProgressIndicator` | 1 | Suggestion confidence (`IntelligenceSuggestionPanel.swift:73-82`) |
| `NSTableView` | 1 | Todo (`Todo.swift:83,102-116`) |
| Custom interactive `NSView` | 2 classes | `ShortcutRecorderView` (**126 instances**, one per `WindowAction`), `SnapAreaPreviewView` (1) |
| `NSMenuItem` | 18 sites | Menus are standard/accessible |
| Status item button | 1 | Image-only, labeled |

Approximate runtime interactive controls: **~340** (≈336 Settings + 4 Todo + 2 suggestion + 1 status item). This is an estimate from construction sites and the 126-case `WindowAction` enum; mark **UNVERIFIED** for exact runtime count.

### Controls lacking accessible names
- **All 16 editable fields** rely on a separate visual `NSTextField` label; no `setAccessibilityTitleUIElement`/`setAccessibilityLabel`. Representative: `SettingsWindowController.swift:537,563,580,825,843,969,986,1129,1168,1199,1245,1604,1636,2126,2157`; Todo input `Todo.swift:119` (placeholder only).
- **All 3 sliders** (`:862,1107,1303`); only strength has a tooltip (`:866`). No label, no value description.
- **All 8 popups** (`:734,1085,1232,1292,1350,1585,1616,1620`); adjacent labels are not programmatically associated.
- **Progress indicator** (`IntelligenceSuggestionPanel.swift:73-82`) has no label/value description.
- **126 shortcut recorders** (`SettingsWindowController.swift:4-158`, instantiated `:1503`): custom-drawn `NSView`, no AX role, label, value, or action. VoiceOver sees an unlabeled generic view.
- **Snap-area preview** (`SettingsWindowController.swift:162-289`, `:1546`): interactive drag canvas, no AX role/label; creation is mouse-only.
- **Todo table** (`Todo.swift:83,102-116`): `headerView = nil` (`:106`) and no table label; row text fields are static labels, only the checkbox is labeled.
- **126 "Clear" buttons** (`:1510`): all have the same accessible title "Clear"; no action context. Same ambiguity for "Remove" (`:1371`), "Apply" (`:757`, `IntelligenceSuggestionPanel.swift:90`), "Import…" (`:642,781`), "Export…" (`:641,783`), "Delete" (`:1593`), "Add" (`:1590`).
- Tooltips are not names. 19 tooltips cover ~19 of ~340 controls; checkboxes with long titles are self-labeling but the numeric inputs/popups/sliders are not.

### Image-only controls
- **1**: menu bar status item (`AppDelegate.swift:215-223`). It has `accessibilityDescription: "Ngotak"` (`:219`) and a tooltip (`:223`) → acceptable.
- Todo done checkbox has an empty title (`Todo.swift:185`) but `setAccessibilityLabel(item.text)` (`:188`) → acceptable.

### Color-only status / information
- Intelligence rules enabled vs disabled conveyed only by text color `.labelColor` vs `.disabledControlTextColor` (`SettingsWindowController.swift:2342`); no textual "(disabled)" and no non-color cue.
- Reticle highlight uses accent alpha + line width 3 vs 1.5 (`ReticleOverlay.swift:96-116`); partly redundant, but custom zones vs built-ins differ only by fill.
- Snap overlay target is color-only (`SnapOverlay.swift:46-48`).
- Accessibility status uses green/orange **plus** the words "granted"/"not granted" (`SettingsWindowController.swift:1535-1538`) → not color-only.
- Todo done state uses color + checkbox + font size (`Todo.swift:185-194`) → not color-only.
- Snap area selection uses fill alpha + stroke width (`SettingsWindowController.swift:200-203`) → partly redundant.

### Other a11y gaps
- Suggestion card auto-dismisses after **15 s** (`IntelligenceSuggestionPanel.swift:114`), is `.borderless` + `.nonactivatingPanel` (`:21-24`), `becomesKeyOnlyIfNeeded = true` (`:33`). No announcement (`NSAccessibility.post` absent), so VoiceOver users may never reach it; timing is a WCAG 2.2.1 issue.
- Low-contrast custom drawing: `0.12` fill (`SettingsWindowController.swift:192`), `0.35` stroke (`:185`), 11 pt tertiary footer (`:653-654`), reticle label alpha `opacity*1.2` (`ReticleOverlay.swift:123`) with configurable opacity floor **0.05** (`Models.swift:670,913`) → effective alpha **0.06**.
- No `NSAccessibility` notifications anywhere (no `.announcementRequested`, `.layoutChanged`, `.valueChanged`).
- No `isAccessibilityElement` / custom AX children for the two custom views.

---

## KEYBOARD

| Item | file:line | Finding |
|------|-----------|---------|
| `keyDown` | `SettingsWindowController.swift:56` | Only `ShortcutRecorderView`; forwards to `super` when not recording (`:58`) |
| `performKeyEquivalent` | `SettingsWindowController.swift:64` | Only `ShortcutRecorderView`; consumes keys while recording |
| `flagsChanged` | `SettingsWindowController.swift:70` | Modifier preview while recording |
| Escape / Delete handling | `SettingsWindowController.swift:77-84` | Escape cancels; Delete/Forward Delete clears shortcut |
| Recorder activation | `SettingsWindowController.swift:40` | **Mouse-only** (`mouseDown`). No keyboard path to start recording (no `performClick`, no Space/Return handling). |
| `acceptsFirstResponder` / `becomeFirstResponder` | `SettingsWindowController.swift:27,29` | True, but no focus ring is drawn (`draw` at `:111-157` only draws border) |
| `nextKeyView` wiring | none | 0 occurrences. Relies on AppKit automatic key-view loop; recorder inclusion **UNVERIFIED**. |
| Focus ring customization | none | 0 `focusRingType` / `drawFocusRingMask`; custom views have no visible focus indicator |
| Initial first responder | `AppDelegate.swift:402` (alert field), `Todo.swift:174` (input) | Settings window sets none |
| Suggestion panel keys | `IntelligenceSuggestionPanel.swift:89,92` | Escape = Dismiss, Return = Apply. Nonactivating panel may not receive them **UNVERIFIED**. |
| Menu key equivalents | `AppDelegate.swift:302` (`,` Settings), `:328` (`q` Quit) | Action items use `keyEquivalent: ""` (`:342`) and append shortcut text to the title (`:335-338`); actual shortcuts are Carbon global hotkeys (`HotKeyManager`), not menu key equivalents |
| Tab view | `SettingsWindowController.swift:354-370` | Standard `NSTabView`; tab traversal is AppKit-default |
| Snap-area creation | `SettingsWindowController.swift:251-288` | Mouse-only drag; coordinate fields (`:1636`) are keyboard-editable only after an area exists |
| Hotkeys | `HotKeyManager.swift` | Carbon `RegisterEventHotKey`; no conflict with VoiceOver, no menu exposure |

---

## RECOMMENDED TOKEN SET

Minimum viable, maps 1:1 to values already in use. One new file `Sources/Ngotak/DesignTokens.swift` (no dependency, no asset catalog required).

```swift
import AppKit

enum UI {
    enum Color {
        static let accent            = NSColor.controlAccentColor
        static let accentFillSubtle  = accent.withAlphaComponent(0.14) // recorder, hover
        static let accentFill        = accent.withAlphaComponent(0.22) // overlay/area
        static let accentFillStrong  = accent.withAlphaComponent(0.45) // selected area
        static let accentStroke      = accent.withAlphaComponent(0.9)  // overlay border
        static let label             = NSColor.labelColor
        static let secondary         = NSColor.secondaryLabelColor
        static let tertiary          = NSColor.tertiaryLabelColor
        static let separator         = NSColor.separatorColor
        static let panel             = NSColor.windowBackgroundColor
        static let canvas            = NSColor.underPageBackgroundColor
        static let success           = NSColor.systemGreen
        static let warning           = NSColor.systemOrange
        // increase-contrast variants, resolved at draw time
        static var isHighContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    }

    enum Font {
        static let overlayLabel = NSFont.systemFont(ofSize: 10, weight: .medium)
        static let caption      = NSFont.systemFont(ofSize: 11)
        static let secondary    = NSFont.systemFont(ofSize: 12)
        static let body         = NSFont.systemFont(ofSize: 13)
        static let section      = NSFont.boldSystemFont(ofSize: 13)
        static let title        = NSFont.systemFont(ofSize: 15, weight: .semibold)
    }

    enum Space { // 4-point scale
        static let xs: CGFloat = 4
        static let s:  CGFloat = 8
        static let m:  CGFloat = 12
        static let l:  CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let control: CGFloat = 6
        static let overlay: CGFloat = 10
        static let panel:   CGFloat = 12
    }

    enum Control {
        static let fieldWidth: CGFloat = 64   // replaces 52/60/64/80
        static let rowHeight:  CGFloat = 32
        static let recorderSize = NSSize(width: 170, height: 26)
    }

    enum Motion {
        static let duration: TimeInterval = 0.2
        static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    }
}
```

### Migration notes (highest value first)
1. **A11y helpers before tokens.** Add `setAccessibilityLabel`/`setAccessibilityTitleUIElement` to the 16 fields, 8 popups, 3 sliders, progress indicator. Give each of the 126 Clear buttons a unique label, e.g. `"Clear \(action.title) shortcut"`.
2. **ShortcutRecorderView**: set `.button` role, label "Shortcut for <action>", value = `displayString`, implement `accessibilityPerformPress()`, add Return/Space activation, and draw a focus ring. This is the largest single a11y hole (126 instances).
3. **SnapAreaPreviewView**: expose role `.group` + label/help, and rely on the existing numeric fields as the keyboard alternative; add a "Create Area" button so keyboard users can add one.
4. **Motion**: gate `WindowManager` animation (`WindowManager.swift:535-543`) on `UI.Motion.isReduced`; collapse to an immediate set.
5. **Increase Contrast / Differentiate Without Color**: bump alpha fills/strokes when `isHighContrast`; add a textual "(disabled)" or a badge for disabled Intelligence rules (`SettingsWindowController.swift:2342`).
6. **Timing**: make the suggestion card dismiss on hover/focus or extend to 30 s when VoiceOver is active; post an announcement when shown.
7. **Contrast**: raise the reticle label alpha floor (clamp `opacity` to ≥ 0.3 for text), and replace the 0.12 menu-bar hint fill with `separatorColor` or a token.
8. **Layout tokens**: delete fixed `720` separator width (`SettingsWindowController.swift:664`) and 720/820 `preferredMaxLayoutWidth`; derive from the pane width to avoid the min-size conflict.
9. **Typography**: collapse 11/12/13 to `caption/secondary/body`; use one section-header token (13 bold) including shortcut headers (`:1470`); stop changing Todo size when done.
10. **Spacing**: replace 6/10/14/18/20 with the 4/8/12/16/24 scale; unify numeric field width to 64.

### Unverified items
- Exact runtime control count (~340 estimated from 126 `WindowAction` cases and construction sites).
- Light/dark contrast of the `.hudWindow` suggestion card.
- VoiceOver traversal order and whether AppKit exposes `toolTip` as `AXHelp` for these controls.
- Automatic key-view loop inclusion/order for `ShortcutRecorderView` in the settings window.
- Autolayout behavior at the 760 pt minimum width with the fixed 720 pt separator and 820 pt preferred width.
