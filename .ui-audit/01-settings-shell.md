# 01 — Settings Window Shell & Navigation

**Scope:** `Sources/Ngotak/SettingsWindowController.swift` (read in full, 1–2435).
**Method:** read-only static audit. No build, no run. Claims about runtime appearance/constraint breaking are marked UNVERIFIED.
**Totals:** 2435 lines · 7 tabs · 134 control-construction sites (44 `NSButton`, 77 `NSTextField`, 8 `NSPopUpButton`, 3 `NSSlider`, 1 `ShortcutRecorderView`, 1 `SnapAreaPreviewView`) · ~266 live widgets on first open (Shortcuts alone = 137: 13 headers + 41 rows × 3 + 1 reset) · plus dynamic Intelligence rule/history rows.

---

## STRUCTURE

- `final class SettingsWindowController: NSWindowController` — `SettingsWindowController.swift:293`.
- Programmatic `NSWindow`, contentRect **880 × 660** — `:344`; style mask `.titled, .closable, .miniaturizable, .resizable` — `:345`; `minSize` **760 × 520** — `:349`; `isReleasedWhenClosed = false` — `:350`; `center()` — `:351`.
- **No frame autosave / state restoration.** No `setFrameAutosaveName`, `isRestorable`, `restorationClass`, or `contentMinSize` anywhere in the file (grep: none). Window size, position, and selected tab are not persisted; the window re-centers on every launch (`:351`).
- **Navigation = one top-tab `NSTabView`**, `tabViewType = .topTabsBezelBorder` — `:354–356`, installed as `window.contentView` — `:370`, autoresizing width+height — `:355`. There is **no toolbar, no sidebar, no split view, no segmented control**.
- All 7 panes are built **eagerly in `init`** — `:357–363`; every tab's views (including 41 shortcut recorders) exist before the window is first shown.
- Debug-only tab selection via `--settings-tab N` — `:364–369`. This is the only navigation-state hook.
- Single controller instance retained by `AppDelegate` — `AppDelegate.swift:12`, created once at `AppDelegate.swift:452–458`. No multi-window support.
- `showWindow` re-runs eight refresh routines on every show — `:380–390`.
- `WorkspaceManager.shared.onChange` is wired in `init` — `:371–373`; **`ConfigStore.onChange` is never subscribed**, so config changes made elsewhere do not refresh an open Settings window.
- Window has no content-view controller; pane sizing is entirely implicit (tab view fills content view via autoresizing, `:355`).

---

## PANE INVENTORY

| # | Tab | Builder / line range | Contents | Scrolls? | Control sites |
|---|-----|----------------------|----------|----------|---------------|
| 1 | **General** | `buildGeneralPane` `:401–658` | Permissions (status + grant), 9 behavior checkboxes, Gaps (uniform checkbox, gap, 4 per-edge fields, notch, maximize-gap), Ignored Apps (add/clear + label), Config export/import, hardcoded version footer | Yes (`:404–434`) | 35 |
| 2 | **Shortcuts** | `buildShortcutsPane` `:1440–1492`, `makeShortcutRow` `:1494–1525` | 13 category headers (`ActionCategory`, `Models.swift:402–415`) over 41 action rows; each row = 280 pt label + recorder + Clear; Restore Default | Yes (`:1443–1489`) | 5 sites → 137 live |
| 3 | **Snap Areas** | `buildSnapAreasPane` `:1543–1674` | Drag-to-create preview (fixed 260 pt), area popup/Add/Delete, Name, Display/Orientation popups, X/Y/Width/Height %, 4 preset buttons | **No** | 15 sites → 24 live |
| 4 | **Magnetic Snap** | `buildMagneticSnapPane` `:808–929` | Enable, edge/window distance, strength slider + %, animate/indicator/centers/fixed-size checkboxes, excluded apps | Yes (`:692–723`) | 17 |
| 5 | **Workspace** | `buildWorkspacePane` `:725–804` | Profile popup + summary, Save/Apply, Rename/Duplicate/Delete, Import/Export, launch-missing-apps checkbox, empty label | Yes (`:692–723`) | 10 |
| 6 | **Intelligence** | `buildIntelligencePane` `:933–1035` | 3 toggles, context status label, cooldown/confidence, Suggest/Clear/Refresh, rules list, suggestion history | Yes (`:692–723`) | 13 + dynamic rows |
| 7 | **Extras** | `buildExtrasPane` `:1037–1313` | Reticle, Window Throw, Mouse Triggers, Displays, Spaces (text only), Todo Mode, App Rules, Menu Bar Icon | Yes (`:1040–1070`) | 24 |

**Tab order** (runtime): General → Shortcuts → Snap Areas → Magnetic Snap → Workspace → Intelligence → Extras (`:357–363`).
**File order** of builders is different and jumbled: General `:401`, Workspace `:725`, Magnetic `:808`, Intelligence `:933`, Extras `:1037`, Shortcuts `:1440`, Snap Areas `:1543`. Reading top-to-bottom does not follow the UI.

---

## LAYOUT & RESIZE RISKS

1. **Two competing scroll-shell implementations.** `makeScrollingStack()` `:692–723` is the intended helper, but General `:404–434`, Extras `:1040–1070`, and Shortcuts `:1443–1489` each re-implement it inline. Shortcuts diverges: 20 pt margins instead of 24, equal trailing instead of `lessThanOrEqual`, stack spacing 10 instead of 12 — `:1456`, `:1462–1465` vs `:417`, `:423–426`.
2. **Horizontal scrolling is structurally impossible.** In all four shells the document width is pinned to the clip width: `:422`, `:712`, `:1058`, `:1461`. Anything wider than the pane is unreachable, not scrollable.
3. **Fixed 720 pt separators conflict at minimum width.** `separator()` pins `widthAnchor == 720` — `:660–666`. With 24 pt leading + 24 pt trailing (`:423–424`, `:713–714`) the document needs ≥ **768 pt**, but the document is pinned to the clip width (`:422`), and the window minimum is **760 pt** (`:349`) before tab-bezel/scroller insets. The constraint set is unsatisfiable at min width; Auto Layout must break one constraint. *Which* constraint breaks is UNVERIFIED, but the arithmetic conflict is certain. Separators are used at `:459, 519, 599, 632, 904, 1014, 1025, 1114, 1148, 1180, 1213, 1218, 1261, 1278`.
4. **`preferredMaxLayoutWidth = 720` is hardcoded in 10 places** — `:456, 486, 609, 628, 679, 746, 798, 923, 2345, 2373`. Wrapping labels therefore never rewrap narrower than 720 and inherit the same ≥768 pt requirement as the separators. Snap Areas uses **820** (`:1579`) — needs ~860 pt, which already exceeds the 880 pt default content area once tab/scroller insets are subtracted, and is far beyond the 760 pt minimum. Text will clip or overhang the pane; exact clipping behavior is UNVERIFIED.
5. **Snap Areas has no scroll view and no bottom constraint — it will overflow at min height.** Builder `:1543–1674` contains no `NSScrollView` (the only four are `:404, 694, 1040, 1443`). Constraints pin only leading/trailing/top — `:1663–1671` — with a fixed 260 pt preview (`:1667`) + 12 pt gap + ~13 control rows. Estimated content height ≥ ~700 pt against a 520 pt minimum window (`:349`); bottom controls (presets, `:1648–1661`) become unreachable. **Certain by construction.**
6. **Hardcoded dimensions that do not adapt:**
   - number fields: 52/60/64/80 pt — `:568, 990, 541, 584, 829, 847, 973, 1133, 1172, 1203, 1249`
   - popups: 280 (`:737`), 240 (`:1588`); name field 240 (`:1607`)
   - labels: shortcut action label 280 (`:1501`), app-rule name 150 (`:1348`)
   - sliders: 180 (`:865, 1109`), 140 (`:1305`)
   - shortcut row height 32 (`:1523`) against a recorder intrinsic size of 170×26 (`:24`)
   - fixed spacer 8 (`:649`), preview height 260 (`:1667`)
7. **Truncation risk in fixed-width labels.** App names are clamped to 150 pt (`:1348`) with no tooltip; long app names truncate. Shortcut labels are clamped to 280 pt (`:1501`) with default truncation; long action titles or larger system fonts will truncate. Font-scaling behavior is UNVERIFIED.
8. **`SnapAreaPreviewView` is the only manual-draw, non-auto-layout view** (`:162–289`); it has no intrinsic size, so it depends entirely on the 260 pt constraint (`:1667`). It scales horizontally but never vertically.
9. **Top tabs at minimum width.** 7 tab labels plus per-tab padding are estimated at ~660–700 pt, so 760 pt likely fits; label truncation at min width is UNVERIFIED.
10. **Tab view as `contentView` with autoresizing** (`:354–355, 370`) is valid, but there is no explicit `contentView` min-size propagation; the window's `minSize` (`:349`) is the only guard.

---

## CONSISTENCY DEFECTS

1. **Margins differ per pane:** 24/20/24 with spacing 12 (General `:423–426`, Workspace/Magnetic/Intelligence `:713–716`) vs 20/20/20 with spacing 10 (Shortcuts `:1456, 1462–1465`) vs 20/16/no-bottom (Snap Areas `:1664–1668`).
2. **Trailing constraint differs:** `lessThanOrEqualTo` in General/Workspace/Magnetic/Intelligence/Extras (`:424, 714, 1060`) and Snap Areas (`:1669`) vs `equalTo` in Shortcuts (`:1463`). Only Shortcuts rows stretch to full width.
3. **Three header styles:** `extrasHeader` bold 13 (`:670–674`, used at `:727, 810, 935, 1073, 1117, 1151, 1183, 1214, 1221, 1264, 1281`), inline duplicated bold 13 in General and Snap Areas (`:437, 462, 523, 603, 635, 1573`), and 10 pt bold uppercase in Shortcuts (`:1469–1471`).
4. **Two hint styles:** `extrasHint` helper (`:676–681`) vs inline `wrappingLabelWithString` in General (`:453, 483, 606`) and Snap Areas (`:1576`); max widths 720 vs 820.
5. **`extrasCheckbox` helper (`:683–688`) is used only by Extras.** General, Magnetic, Workspace, and Intelligence build `NSButton(checkboxWithTitle:)` inline — `:465, 471, 477, 489, 495, 501, 507, 513, 526, 593, 789, 814, 877, 884, 891, 897, 939, 945, 952`.
6. **The "label + field + unit" row is hand-rolled ~20 times:** `:533–548, 554–574, 576–591, 821–837, 839–855, 857–875, 965–980, 982–997, 1080–1096, 1102–1112, 1124–1139, 1163–1178, 1190–1210, 1227–1255, 1287–1310, 731–741, 1582–1599, 1601–1611, 1613–1628, 1630–1646`. No shared row builder.
7. **Numeric field widths have no shared metric:** 52 (`:568`), 60 (`:990, 1203, 1641`), 64 (`:541, 584, 829, 847`), 80 (`:973, 1133, 1172, 1249`).
8. **Popup widths are inconsistent:** 280 (`:737`), 240 (`:1588`), unconstrained (`:734, 1085, 1232, 1292, 1585, 1616, 1620`).
9. **Two refresh patterns for dynamic labels.** Every label is a stored property (`:297–341`, e.g. `:924`, `:962`) except the ignored-apps label, which is found by recursively walking the view tree by identifier (`:1759–1775`). Worse, that refresh is called during construction (`:630`) **before** the tab view is installed as `contentView` (`:370`), so the initial call is a silent no-op; only the `showWindow` call (`:385`) works. Fragile and O(subviews) on every show.
10. **Store access is inconsistent:** a `store` property (`:295`) vs hardcoded `ConfigStore.shared` in the shortcut row builder (`:1505`) and inside the recorder view (`:89`).
11. **Button styling inside one row is mixed:** Clear is `.rounded` + `.small` (`:1510–1512`), Add/Delete are `.rounded` default size (`:1590–1594`), Refresh Context is `.rounded` (`:1010–1011`), while most other buttons use default bezel. Same-row visual weight differs.
12. **Spacing drift:** horizontal row spacing 8 vs 10 vs 12 (`:556, 752, 1498, 1462`); vertical stack spacing 12 vs 10 (`:417, 1456`); section spacing overridden only for Shortcuts headers (`:1476`).
13. **Hardcoded version string** in the General footer: "Ngotak 1.2 …" (`:652`) — will drift from the bundle version.

---

## REFACTOR NOTES

**View construction is mixed with business logic.**
- Pane builders invoke refresh routines that read global runtime state during `init`: `:630` (ignored apps), `:802` (workspace), `:927` (magnetic), `:1023` + `:1033` (intelligence), `:1276` (app rules). `refreshIntelligence` reads `ApplicationContextMonitor.shared` at `:2305` while the controller is still being constructed.
- `previewView.onCreate` mutates `ConfigStore` from inside the pane builder closure — `:1548–1558`.
- Actions own domain logic, file I/O, and OS side effects: config export/import (`:1814–1847`, with a silent `try?` on write at `:1822`), workspace save/apply/rename/duplicate/delete/import/export (`:2122–2215`), `LaunchAtLogin.set` (`:1851`), `NSWorkspace.shared.open` (`:1781`), `ApplicationContextMonitor.start/stop` (`:2381, 2394, 2396`), `IntelligenceEngine.shared.clearHistory` (`:2428`), `NotificationCenter.post` (`:2424`), modal alerts (`:1843–1846, 2146–2151, 2417–2422`).
- `ShortcutRecorderView` reads `ConfigStore.shared.config.allowAnyShortcut` directly from `draw`/key handling (`:89`) — a view layer reaching into persistence.

**Import leaves parts of the UI stale (user-visible).** `importConfig` refreshes recorders, snap areas, accessibility, workspace, magnetic, and intelligence — `:1836–1842` — but omits the ignored-apps label (`:1759`) and the App Rules list (`:1337`). Those two keep showing the pre-import state until the next `showWindow` (`:385–386`). General-pane checkboxes (`:465–517`) are never refreshed at all: they are local variables with no stored references and there is no `refreshGeneral` (grep count 0), so they stay stale even after reopening the window.

**Dead code / dead state.**
- `areaControls` (`:310`) is assigned (`:1569`) and never read.
- `addButton` (`:311`) is assigned (`:1592`) and never read.
- `selectedArea()` (`:1745–1748`) is never called.
- `appRulesList()` (`:1333–1335`) is a one-line wrapper used once (`:1338`).
- Extras **"Spaces" section is content-free**: separator + header + hint + separator, zero controls — `:1212–1218`. It duplicates the informational role of the Shortcuts "Spaces" category (`Models.swift:413`) and provides no settings.
- No dead or unreachable tab: all 7 are added at `:357–363`. No duplicated pane.

**Duplicated logic.**
- Snap-area creation exists twice: preview drag closure (`:1548–1558`) and `addSnapArea` (`:2026–2034`). Both auto-name `"Snap Area \(count)"` using `count = areas.count + 1`, so deleting an area and adding a new one produces duplicate names.
- `buildSnapAreasPane` attaches a controller-owned stored view (`previewView`, `:303`) to the pane (`:1547`); rebuilding the pane would reparent it.
- `makeScrollingStack` exists but is bypassed three times (see Layout risk 1).

**Suggested minimal refactor (not implemented).**
1. Route all six scrolling panes through `makeScrollingStack()`; delete the three inline copies.
2. Add one `settingsRow(label:control:unit:)` and one `numberField(width:)` helper; replace the ~20 hand-rolled rows.
3. Replace `separator()`'s fixed 720 width with a trailing pin to the stack, and replace `preferredMaxLayoutWidth = 720` with a constraint tied to the clip width.
4. Give Snap Areas a scroll shell or a flexible preview height; drop the fixed 260.
5. Store the ignored-apps label as a property (as every other label already is) and delete `findIgnoredLabel`.
6. Add a single `refreshAll()` covering all 7 panes and call it from both `showWindow` and `importConfig`; store references for General checkboxes.
7. Subscribe to `ConfigStore.onChange` instead of relying on manual refreshes.
8. Delete `areaControls`, `addButton`, `selectedArea()`, and the `appRulesList()` wrapper.
9. Either give the Extras "Spaces" section controls or remove the header/hint pair.

---

### Unverified items
- Which Auto Layout constraint is broken at <768 pt document width (risk 3).
- Visual clipping vs overhang for over-wide wrapping labels (risk 4).
- Tab-label truncation at 760 pt (risk 9).
- Exact live-widget total depends on default Intelligence rules/history; the ~266 figure excludes those dynamic rows.
