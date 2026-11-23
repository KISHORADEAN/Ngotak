# 03 — Snapping, Magnetic Snap, and Snap Areas

Read-only audit, completed from code plus offscreen renders (`--snapshot-ui --settings-tab 1|2`). No app launch, so runtime drag behavior is **UNVERIFIED**.

Current source: `SettingsWindowController.swift` after the sidebar shell change.

---

## CONTROL INVENTORY

### Magnetic Snap (`buildMagneticSnapPane`, `:992`)

| Control | Default | Units | Writes | Line |
|---|---|---|---|---|
| Enable Magnetic Snap | `false` (`Models.swift:602`) | — | `enabled` | `:998-1003` |
| Display edge distance | `24` | pt | `displayEdgeDistance`, clamp 4–200 | `:1005-1021`, `Models.swift:629-632` |
| Window-to-window distance | `32` | pt | `windowDistance`, clamp 4–200 | `:1023-1039` |
| Snap strength | `65%` | % | `strength`, clamp 0–1 | `:1041-1059`, `:2438-2442` |
| Animate the snap | on | — | `animate` | `:1061-1066` |
| Show the snap preview | on | — | `showIndicator` | `:1068-1073` |
| Include screen and window centers | on | — | `includeCenters` | `:1075-1079` |
| Ignore windows that cannot be resized | on | — | `excludeFixedSizeWindows` | `:1081-1086` |
| Exclude Frontmost App… | — | — | appends bundle ID | `:1095-1096` |
| Clear Excluded Apps | — | — | `excludedApps = []`, no confirm | `:1097-1098` |

### Snap Areas (`buildSnapAreasPane`, `:1727`)

| Control | Notes | Line |
|---|---|---|
| Preview canvas | fixed 260 pt tall, drag-to-create, click-to-select | `:1851`, `:162-289` |
| Area popup | 240 pt wide, lists existing areas | `:1769-1772` |
| Add / Delete | Delete acts immediately, no undo/confirm | `:1774-1782`, `:2210-2226` |
| Name | 240 pt text field, applies on change | `:1788-1791` |
| Display popup | All displays / Main display / named displays; disabled with no selection | `:1800-1803` |
| Orientation popup | Any / Landscape / Portrait | `:1804-1811` |
| X / Y / Width / Height % | 60 pt fields, normalized to 0–1, min 2% | `:1814-1830`, `:2239-2253` |
| Presets | Left Third, Right Third, Top Left, Center | `:1832-1845` |

### General → Dragging (context for both)

`Snap windows by dragging`, `Use custom snap areas with no modifier`, `Snap to screen edges and corners while holding ⌃⌥` — `:655-671`. The third control stores `dragModifiers = controlOption` and reads back only `dragModifiers != 0` (`:670`, `:1982-1986`), so it cannot represent other modifiers it accepts.

---

## GROUPING

- Magnetic Snap is one flat run: **enable → two distances → strength → four behaviour checkboxes → exclusions**. There are no "Behaviour" or "Visual" subheads, although the four checkboxes are exactly that split (`:1068-1085`).
- The enable toggle does **not** disable any dependent control. The render with Magnetic Snap off still shows every distance field, slider and checkbox enabled.
- Snap Areas mixes a creation surface, a selection popup, property fields, and presets in one column with no grouping labels.
- General's "Dragging" group also contains "Allow any shortcut", "Double-clicking a title bar", and "Launch at login" — not dragging concerns (`:691-707`).

---

## SNAP-AREA EDITOR UX

1. **Creation** is drag-only: a drag longer than 6 pt creates an area and immediately persists it (`:279-287`). There is no explicit Create/Cancel step and no undo.
2. **Editing geometry** requires typing percentages. The preview has no move or resize handles; the only direct manipulation is create and select (`:251-288`).
3. **Naming** auto-generates `Snap Area \(count + 1)` (`:2210-2215`). Delete one, add another, and two areas share a name.
4. **Deletion** is immediate, no confirmation, no undo (`:2220-2226`).
5. **Empty state**: a blank grey canvas with a 10 pt hint in the bottom-left corner. There is no call to action or illustration.
6. **Orientation/display limits** are popups that are disabled until an area exists; there is no visual indication on the canvas of which areas belong to another display or orientation.
7. **No keyboard path**: the canvas only implements `mouseDown/Dragged/Up`; it cannot be focused or operated with VoiceOver or the keyboard.
8. **No scroll shell**: the pane has a fixed 260 pt preview plus ~12 rows. At the 600 pt minimum window height the presets and lower rows are unreachable (`:1727-1850`).

---

## SLIDER & LIVE-UPDATE ISSUES

Magnetic strength writes the whole config on every drag tick:

```swift
@objc private func magneticStrengthChanged(_ sender: NSSlider) {
    store.update { $0.magneticSnap.strength = sender.doubleValue }
}
```

(`:2438-2442`; same pattern for menu bar size `:1509-1513` and reticle opacity `:2095-2097`.) `store.update` encodes the entire config and performs an atomic disk write on the main thread (`Models.swift:1009-1048`), and observers rebuild the status item and menu. Magnetic strength is at least labelled with a live percentage; reticle opacity and menu-bar icon size are not.

---

## VISUAL NOTES (rendered)

- The canvas is a flat grey block: `windowBackgroundColor` background, `underPageBackgroundColor` display, a 14 pt menu-bar strip, and a 10 pt hint (`:176-235`). In dark mode the two greys nearly merge; there is no display bezel, notch, aspect ratio, or display name.
- Area fill is accent at 22%, selected at 45%; stroke 70%/100%; radius 6 (`:196-204`). This is consistent with the reticle and snap overlay's accent language, but the canvas itself looks unfinished next to the rest of the window.
- Snap Areas is the only pane with no scroll view; everything else uses a scrolling stack.

---

## A11Y

- Zero accessibility labels or roles on the canvas, numeric fields, popups, or the Add/Delete buttons.
- The canvas has no accessible children for existing areas, so VoiceOver cannot enumerate or select them.
- The four X/Y/W/H fields are visually adjacent to labels but have no `setAccessibilityTitleUIElement` relationship.
- Delete is a plain button with no destructive announcement.
- The preview relies on color (accent vs stronger accent) to show selection; the name is drawn only if it fits, so a narrow area has no non-color indicator.

---

## RECOMMENDED FIXES

1. Gate sub-controls on `magneticSnap.enabled` and on `reticleEnabled`; disable Delete when no area is selected.
2. Group Magnetic Snap into **Behaviour** (enable, distances, strength) and **Visual** (animate, preview) with Exclusions last.
3. Give the snap editor move/resize handles and an undo stack; at minimum add Confirm/Cancel for drag-create and a confirmation for Delete.
4. Add a real empty state to the canvas ("Drag to create your first snap area") and draw a display bezel/name/orientation.
5. Commit sliders on mouse-up (or debounce `save()`), not per tick.
6. Wrap Snap Areas in a scroll view; make the preview height flexible above a 200 pt minimum.
7. Add accessibility roles/labels to the canvas and a keyboard editing path (arrow keys nudge, tab selects fields).
8. Make the edge-snap checkbox round-trip its actual modifier instead of collapsing any value to ⌃⌥.

Skipped: no live drag test, so snap feel, overlay latency, and multi-display placement are **UNVERIFIED**.
