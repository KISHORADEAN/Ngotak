# 02 — General / Appearance / Menu Bar Settings Audit

Read-only audit. Snapshot: `Sources/Ngotak/SettingsWindowController.swift` SHA-1 `e5cadfe90dde3958c0f9569f18ed90f0837701b9`, mtime 2026-11-22 20:48:49, 2625 lines. **The file was edited three times while this audit ran** (2435 → 2603 → 2625 lines); earlier findings about a missing `showWindow` refresh no longer apply — the override now exists at `:422-432`. All citations below are for the stated snapshot. No build/run. Runtime-only claims are marked **UNVERIFIED**.

## SCOPE MISMATCH — no "Appearance" or "Menu Bar" pane exists

The window now uses a sidebar (`:435-511`) with these panes: General, Snap Areas, Magnetic Snap, Workspace Profiles, Intelligence, Keyboard Shortcuts, Extras (`:347-371`). There is **no Appearance pane and no Menu Bar pane**. A repo-wide grep for "Appearance" finds only the design system's example string (`UI/NgotakDesignSystem.swift:124`), not a pane.

Covered instead:

- **General** — `buildGeneralPane()` (`:589-848`)
- **Menu Bar** — "Menu Bar Icon" section at the bottom of **Extras** (`:1470-1500`), actions `:1505-1519`
- **Appearance-adjacent** — "Reticle" (`:1262-1302`) and "Animate window moves" (`:1381-1400`), both in Extras

There is no theme/dark-mode/accent/density control. If the brief assumed an Appearance pane, it is **not implemented**.

---

## CONTROL INVENTORY

### General pane (`:589-848`)

| # | Control type | Label | Value source | Writes to config | Lines |
|---|---|---|---|---|---|
| G1 | `NSTextField` label | "Accessibility: checking…" → granted/not granted | `AXIsProcessTrusted()` on each `showWindow` | — | `:633-635`, `:1723-1729`, `:424` |
| G2 | Push button | "Open Accessibility Settings…" | — | Opens `x-apple.systempreferences:...Privacy_Accessibility` | `:636-638`, `:1969-1972` |
| G3 | Checkbox | "Snap windows by dragging" | `dragToSnapEnabled` (`:658`) | `dragToSnapEnabled` | `:655-659`, `:1974-1976` |
| G4 | Checkbox | "Use custom snap areas with no modifier" | `dragWithoutModifier` (`:664`) | `dragWithoutModifier` | `:661-665`, `:1978-1980` |
| G5 | Checkbox | "Snap to screen edges and corners while holding ⌃⌥" | `dragModifiers != 0` (`:670`) | `dragModifiers = controlOption` or `0` — hardcoded, overwrites other modifiers | `:667-671`, `:1982-1986` |
| G6 | Checkbox | "Cycle sizes when repeating half actions (½ → ⅔ → ⅓)" | `cycleHalfSizes` (`:682`) | `cycleHalfSizes` | `:679-683`, `:1988-1990` |
| G7 | Checkbox | "Move the cursor with windows across displays" | `moveCursorWithWindow` (`:688`) | `moveCursorWithWindow` | `:685-689`, `:1992-1994` |
| G8 | Checkbox | "Allow any shortcut, including keys without modifiers" | `allowAnyShortcut` (`:694`) | `allowAnyShortcut`; also loosens recorder validation (`:89`) | `:691-695`, `:1996-1998` |
| G9 | Checkbox | "Double-clicking a title bar maximizes or restores" | `doubleClickTitleBar` (`:700`) | `doubleClickTitleBar` | `:697-701`, `:2000-2002` |
| G10 | Checkbox | "Launch Ngotak at login" | `launchAtLogin` (`:706`) | `launchAtLogin` + `LaunchAtLogin.set`; **Bool return ignored** | `:703-707`, `:2039-2043` |
| G11 | Checkbox | "Use the same gap on all edges" | `useUniformGaps` (`:719`) | `useUniformGaps`; only toggles per-edge fields | `:716-721`, `:2074-2079` |
| G12 | Numeric `NSTextField` + "px" | "Space between windows:" | `config.gap` (`:727`) | `gap`, clamp 0…200, on Enter/end-edit | `:723-738`, `:2045-2050` |
| G13 | 4 × numeric fields | Left / Right / Top / Bottom under "Per-edge gaps (px):" | `gapLeft/Right/Top/Bottom` (`:747-750`) | same keys, clamp 0…200; disabled when uniform (`:759`) | `:744-764`, `:2052-2065` |
| G14 | Numeric field + "px" | "Extra gap below a notch:" | `gapNotch` (`:770`) | `gapNotch`, clamp 0…200 | `:766-781`, `:2067-2072` |
| G15 | Checkbox | "Apply gaps to maximized windows" | `gapsApplyToMaximize` (`:786`) | `gapsApplyToMaximize` | `:783-787`, `:2081-2083` |
| G16 | Push button | "Ignore Frontmost App…" | — | Appends frontmost bundle ID; self-guard makes it a no-op while Settings is key | `:805-806`, `:2179-2189` (guard `:2181`) |
| G17 | Push button | "Clear List" | — | `ignoredApps = []`, no confirmation/undo | `:807-808`, `:2191-2194` |
| G18 | `NSTextField` label | "No apps ignored." / "Ignored: com.foo, …" | `config.ignoredApps` joined as **raw bundle IDs** | — | `:813-820`, `:1949-1953` |
| G19 | Push button | "Export…" | — | NSSavePanel → encodes whole config; failures silent | `:831`, `:2004-2014` |
| G20 | Push button | "Import…" | — | Replaces the **entire** config; success alert, failure = beep | `:832`, `:2016-2037` |
| G21 | Static label | "Ngotak 1.2 — an independent window manager inspired by Rectangle Pro." | Hardcoded | — | `:842-845` |

### Menu Bar Icon, Extras (`:1470-1500`)

| # | Control type | Label | Value source | Writes to config | Lines |
|---|---|---|---|---|---|
| M1 | Checkbox | "Hide the menu bar icon" | `hideMenuBarIcon` (`:1475`) | `hideMenuBarIcon`; app is `.accessory` / `LSUIElement`, so this removes the only always-visible entry point | `:1474-1476`, `:1505-1507`; `main.swift:60`, `AppDelegate.swift:18`, `Resources/Info.plist` |
| M2 | `NSPopUpButton` | "Icon:" — "Monochrome", "Accent Color" | `menuBarIconStyle` (`:1486`) | `menuBarIconStyle` | `:1480-1492`, `:1509-1513`, `Models.swift:534-539` |
| M3 | `NSSlider` 10…28 | unlabeled; "16 px" label sits **before** the slider | `menuBarIconSize` (`:1493`) | `menuBarIconSize` **every tick**; label updated per tick | `:1493-1499`, `:1515-1519` |

### Appearance-adjacent, Extras

| # | Control type | Label | Value source | Writes to config | Lines |
|---|---|---|---|---|---|
| A1 | Checkbox | "Show reticle grid while dragging" | `reticleEnabled` (`:1267`) | `reticleEnabled` | `:1266-1268`, `:2087-2089` |
| A2 | `NSPopUpButton` | "Grid:" — Off / Custom Areas Only / 2×2 / 3×3 / Quarters (4×1) / All Grids + Areas | `reticleGrid` (`:1279`) | `reticleGrid` | `:1273-1286`, `:2091-2095`, `Models.swift:515-524` |
| A3 | Checkbox | "Reticle requires the drag modifier (⌃⌥) to be held" | `reticleRequiresModifier` (`:1289`) | `reticleRequiresModifier` | `:1288-1290`, `:2097-2099` |
| A4 | `NSSlider` 0.05…1.0 | "Overlay opacity:" — **no value readout** | `reticleOpacity` (`:1297`) | `reticleOpacity` **every tick** | `:1292-1302`, `:2101-2103` |
| A5 | Checkbox + numeric field + "s" | "Animate window moves" + "Duration:" | `moveAnimationsEnabled` (`:1385`), `moveAnimationDuration` (`:1388`) | both; duration clamps 0…2 s; duration stays enabled when animation is off | `:1381-1400`, `:2147-2157` |

---

## HIERARCHY ISSUES

1. **Menu Bar settings are still buried.** They are the last section of the longest pane (Extras), below Reticle, Throw, Mouse Triggers, Displays, Spaces, Todo Mode and App Rules (`:1470`). Sidebar group is "Advanced" (`:368`) and the pane is titled "Extras" (`:358`), so the user path is **Advanced → Extras → scroll to bottom**. No Appearance pane exists.
2. **Two heading systems in one window.** Sidebar groups are 10 pt uppercase tertiary (`:560-564`); pane sections are 13 pt bold sentence case (`:626-628`, `:651-653`, `:712-714`, `:792-794`, `:824-826`). There is no shared heading component; the design system's `GroupLabel` exists but is unused outside the sidebar.
3. **The design system is only half-adopted.** `UI/NgotakDesignSystem.swift` defines `GroupLabel` (`:124-140`), `SettingsCard` (`:142`), `SettingsRow` (`:169-230`), `EmptyStateView` (`:232`) and 40/50 pt row heights (`:77-79`). `SettingsWindowController` uses only `Theme` colors/fonts/spacing in the sidebar shell (`:438`, `:497`, `:538-539`, `:555-564`); **none** of the card/row/heading components are referenced anywhere outside that file. General is still a flat `NSStackView` with ad-hoc rows and 12 pt spacing (`:604-617`).
4. **Hard-coded 720 pt separators no longer fit the content column.** Window content is 940 pt (`:384`), sidebar 220 pt (`:497`, `Theme.Spacing.sidebarWidth`), divider 1 pt (`:502`) → content column **719 pt**. General's stack inset is 24 pt (`:613-614`) and `separator()` is fixed at 720 pt (`:850-854`), so 24 + 720 = 744 > 719 at the default size, and 744 > 639 at the 860 pt minimum (`:389`). This is an unsatisfiable-constraint/overflow situation in every pane that uses `separator()`; the visual result (clipping vs broken constraint) is **UNVERIFIED** without running.
5. **The "Dragging" group contains three non-dragging settings:** "Allow any shortcut" (`:691`), "Double-clicking a title bar" (`:697`), "Launch Ngotak at login" (`:703`). The first belongs with Keyboard Shortcuts; the last is app lifecycle. Grouping is still insertion order, not meaning.
6. **Gaps are internally contradictory.** "Use the same gap on all edges" (`:716`), "Space between windows" (`:726`), "Per-edge gaps" (`:740`) and "Extra gap below a notch" (`:769`) are four controls for one model with no stated precedence. `toggleUniformGaps` only disables per-edge fields (`:2074-2079`); "Space between windows" stays editable when uniform is off even though `gap` is then ignored (`Models.swift:928-935`). When uniform is on, stale per-edge values remain visible but disabled.
7. **Destructive controls are not separated.** "Clear List" sits beside "Ignore Frontmost App…" with the same default bezel (`:805-811`), no divider, no confirmation, no undo. "Import…" (`:832`) replaces every setting with no pre-confirmation; the success alert appears only afterwards (`:2033-2036`). There is no Restore Defaults for General/Extras; the only reset is "Restore Default Shortcuts" at the bottom of another pane (`:1669-1672`).
8. **Two exclusion lists, two vocabularies.** General: "Ignored Apps" / "Ignore Frontmost App…" / "Clear List" (`:792-811`). Magnetic Snap: "Excluded Applications" / "Exclude Frontmost App…" / "Clear Excluded Apps" (`:1095-1104`). No cross-reference; users cannot tell which list suppresses which behavior.
9. **Import/Export live in General** under a vague "Configuration" header (`:824-835`), despite affecting every pane.
10. **Accessibility status is a single inline line** (`:630-641`), not a persistent banner; every control remains enabled when permission is missing. The only remediation is a button that leaves the app (`:636`).
11. **Marketing/version footer inside Settings** (`:842-845`) — not a settings row, and hard-codes a stale version (see labels).
12. **Sidebar structure has odd nesting:** group "Advanced" contains one row "Extras"; group "Workspace" contains "Workspace Profiles" (duplicated word) (`:355-368`). No icons, unlike System Settings.

## LABEL ISSUES

1. **"Use custom snap areas with no modifier"** (`:661`) — no verb/object, app jargon. Better: "Snap to custom areas without holding a modifier key".
2. **"Snap to screen edges and corners while holding ⌃⌥"** (`:667`) — the state check is `dragModifiers != 0` (`:670`), so any other modifier shows the box on; toggling off/on silently rewrites it to ⌃⌥ (`:1982-1986`). The control does not round-trip its displayed value.
3. **"px" used for point values.** Gap (`:733`), "Per-edge gaps (px)" (`:740`), notch (`:776`), todo width (`:1440`) say px, but the model is points and Magnetic Snap correctly says "pt" (`:1022`, `:1040`). The menu bar icon label says "px" (`:1496`) while `AppDelegate` applies it as `SymbolConfiguration(pointSize:)` (`AppDelegate.swift:217`) — it is a point size, not pixels.
4. **Gap semantics are unexplained.** Insets are halved (`Models.swift:928-935`): entering 20 gives 20 pt between adjacent windows but only 10 pt from a screen edge. The label implies a uniform 20 pt margin.
5. **"Extra gap below a notch"** (`:769`) — which notch, on which display, why "extra"? No tooltip.
6. **"Allow any shortcut, including keys without modifiers"** (`:691`) — no warning that bare-key global hotkeys can steal typing or collide with system shortcuts. Riskiest toggle in General, unexplained.
7. **"Icon:"** (`:1480`) labels a style popup; the unlabeled slider beside it controls size. The "16 px" label before the slider (`:1496-1498`) reads like a second title; every other slider puts its value after the track (e.g. Magnetic strength, `:1058-1064`).
8. **"Configuration"** (`:824`) is vague for Import/Export; **"Clear List"** (`:807`) does not say which list and is inconsistent with "Clear Excluded Apps".
9. **Ignored apps are raw bundle IDs** (`:1952`), e.g. `com.apple.finder`, not display names. Long lists truncate with no tooltip (`:817-818`).
10. **Stale hardcoded version:** footer says "Ngotak 1.2" (`:842`) while the bundle is 1.3.0 (`Resources/Info.plist:22`).
11. **Misleading recovery hint:** "If hidden … open Settings from System Settings" (`:1472-1473`). No preference-pane bundle exists in `Resources/` (only Info.plist, entitlements, icon). Only relaunching the app works. **UNVERIFIED** at runtime, but nothing supports the System Settings path.
12. **"Quarters (4×1)"** (`Models.swift:520`) is ambiguous next to 2×2/3×3; "Grid: Off" (`Models.swift:516`) duplicates the "Show reticle grid" checkbox — two controls for one off-state.
13. **"Per-edge gaps (px):"** is gray helper text (`:740-742`), not a subheading, so it reads as a caption rather than a section label.

## MISSING STATES

1. **Invalid numeric input is silently swallowed.** `guard let value = Double(...) else { return }` leaves bad text in the field with no error styling: gap (`:2046`), edge gaps (`:2054`), notch (`:2068`), magnetic distances (`:2430-2442`). Clamping is silent: 500 becomes 200 with no explanation (`:2047-2048`).
2. **No success feedback.** Toggles and numeric fields save silently; `ConfigStore.save()` only prints on failure (`Models.swift:1034-1053`). Only Import shows an alert (`:2033-2036`); Export shows nothing even on success (`:2004-2014`).
3. **Import does not refresh General/Menu Bar/Reticle.** After `replace(with:)` it refreshes recorders, snap areas, accessibility, workspaces, magnetic and intelligence (`:2026-2032`) but **not** General checkboxes, gap fields, reticle controls, menu bar controls, ignored-apps label, or app rules. The visible UI can disagree with the imported config; toggling a stale checkbox writes the wrong value back. Failure is a bare beep (`:2023`).
4. **Launch-at-login failure is hidden.** `LaunchAtLogin.set` returns `Bool` (`LaunchAtLogin.swift:10`) but the caller ignores it (`:2039-2043`), so the checkbox can show "on" while no LaunchAgent was written.
5. **Accessibility state goes stale while the window stays open.** It is recomputed only in `showWindow` (`:422-424`, `:1723-1729`). Grant permission in System Settings, return to the still-open window: it still says "not granted" until Settings is reopened. No `didBecomeActive` observer in this file.
6. **"Ignore Frontmost App…" cannot work as labeled.** The action rejects the frontmost app when it is Ngotak itself (`:2181`). Clicking the button makes the Settings window key, so Ngotak *is* frontmost and the action returns with no feedback. Magnetic Snap's version has no self-guard and would add Ngotak's own bundle ID. **UNVERIFIED** by running; the logic is direct.
7. **Hidden menu bar icon has no confirmation or in-app recovery.** No alert, no grace period, no "show icon again" hotkey; no Dock icon (`main.swift:60`, `AppDelegate.swift:18`). The hint (`:1472-1473`) is the only warning and names a nonexistent System Settings pane.
8. **Dependent controls are never disabled:** menu bar style/size stay enabled when the icon is hidden (`:1474-1499`); duration stays enabled when animations are off (`:1381-1400`); reticle grid/modifier/opacity stay enabled when the reticle is off (`:1266-1302`); "Grid: Off" duplicates the reticle checkbox.
9. **Gaps: ignored field stays editable.** With uniform off, "Space between windows" still writes `gap`, which `effectiveInsets` ignores (`Models.swift:928-935`); with uniform on, per-edge values remain visible but stale (`:2074-2079`).
10. **Ignored apps has an empty state** ("No apps ignored.", `:1952`) — good — but no confirmation/undo after "Clear List".
11. **No restore-defaults path** for General, Menu Bar, Reticle or animation settings (repo-wide grep finds only `:1669`). A user who breaks the menu bar icon or gaps must edit `config.json` or import a file.

## A11Y

- **No programmatic accessibility labels anywhere in this file.** Grep for `setAccessibilityLabel` / `accessibilityLabel` / `accessibilityDescription` returns zero; only `toolTip` is used, and only in Workspace/Magnetic/Intelligence (e.g. `:945`, `:989-1072`, `:1120-1175`). Numeric fields and popups have adjacent `NSTextField` labels but no `NSAccessibility` title relationship, so VoiceOver will likely announce unnamed "text field"/"pop-up button". **UNVERIFIED** at runtime.
- **Sliders are unnamed.** Menu bar icon size (`:1493`) and reticle opacity (`:1297`) have no accessible label. Opacity additionally has **no visible value** (`:1292-1302`), so neither sighted nor VoiceOver users know the current percentage.
- **No headings.** Pane section headers (`:626`, `:651`, `:712`, `:792`, `:824`) and sidebar group rows (`:560-564`) are plain text, with no `NSAccessibilityHeadingRole`; the VoiceOver rotor cannot navigate sections. Sidebar group rows are also non-selectable (`:573-575`), so they may be skipped or announced as disabled rows.
- **Disabled per-edge fields leave the focus order** with no explanation (`:759`); a VoiceOver user cannot discover the values or why they are ignored.
- **Sidebar selection is painted manually** with `.alternateSelectedControlTextColor` (`:537-540`) instead of letting `NSTableView` handle emphasis. In an inactive window the selection background is unemphasized (light gray), where white text may be unreadable. **UNVERIFIED** visually, but the hard-coded white is a contrast risk.
- **Initial sidebar selection may be mis-colored.** `select(.general)` (`:510`) calls `updateSidebarSelectionAppearance()` before any cell exists; `view(atColumn:row:makeIfNecessary:false)` returns nil (`:535`), so the first selected row can keep `textPrimary` on the accent highlight until the user clicks. **UNVERIFIED** visually.
- **Color is not the sole indicator** for accessibility status: it pairs text with green/orange (`:1728`). Good.
- **Tooltip coverage is inconsistent:** General has none despite several jargon labels; Magnetic Snap has eight. Tooltips are not accessible names.
- **Checkboxes/push buttons have titles**, so their accessible names exist (`:655`, `:805`). "Clear List" gives no destructive hint.

## PERF / UX — controls that write on every slider tick

Menu bar icon size:

```swift
@objc private func menuBarIconSizeChanged(_ sender: NSSlider) {
    let value = Double(sender.doubleValue)
    store.update { $0.menuBarIconSize = value }
    iconSizeLabel?.stringValue = String(format: "%.0f px", value)
}
```
(`SettingsWindowController.swift:1515-1519`)

Reticle opacity:

```swift
@objc private func reticleOpacityChanged(_ sender: NSSlider) {
    store.update { $0.reticleOpacity = Double(sender.doubleValue) }
}
```
(`SettingsWindowController.swift:2101-2103`)

Every tick calls `ConfigStore.update` → `save()`, which JSON-encodes the **entire** config and performs a synchronous atomic disk write on the main thread (`Models.swift:1009-1012`, `:1034-1048`). The code documents it: `// slider drags save per tick; coalesce observers` (`Models.swift:1042`). Observers are debounced 0.15 s, but disk writes are not. Then `store.onChange` runs `registerHotKeys()` and `applyStatusItem()`, rebuilding the status-item image and the whole menu (`AppDelegate.swift:47-52`, `:205-226`). Dragging the size slider therefore causes repeated disk writes plus repeated menu rebuilds while the user is still dragging. Magnetic strength has the same pattern (`:2444-2448`).

## RECOMMENDED FIXES

**P0 — correctness / trust**

1. **Refresh General/Menu Bar/Reticle after Import**, or reload the window: after `replace(with:)` (`:2026`) rebuild the checkboxes, gap fields, reticle and menu-bar controls, ignored-apps label and app rules. Add a pre-import confirmation and show the decode error instead of a beep (`:2020-2024`).
2. **Fix "Ignore Frontmost App…"** (`:2179-2189`): remember the previously frontmost non-Ngotak app, or surface an error ("Ngotak is frontmost; switch to the app you want to ignore"). Current behavior is a silent no-op.
3. **Confirm destructive actions:** confirmation or undo for "Clear List" (`:2191-2194`) and Import (`:2016`); style them as plain/destructive rather than default push buttons (`:807`).
4. **Handle `LaunchAtLogin.set` failure** (`LaunchAtLogin.swift:10`, caller `:2039-2043`): revert the checkbox and show an alert.
5. **Fix or remove the false recovery hint** (`:1472-1473`); there is no System Settings pane. Prefer a confirmation dialog naming the real recovery path (relaunch `Ngotak.app`) or a "show icon" hotkey.
6. **Resolve the 720 pt separator overflow** (`:850-854`): make separators width-flexible (`leading/trailing` to the stack) instead of a fixed 720, or raise the minimum window width. This currently conflicts with the 719 pt content column (`:384`, `:497`, `:502`, `:613-614`).

**P1 — structure and labels**

7. **Reuse the existing design system** instead of new layout code: `GroupLabel`, `SettingsCard`, `SettingsRow` and `EmptyStateView` already exist (`UI/NgotakDesignSystem.swift:124-260`) and provide accessible headings, 40/50 pt rows and consistent spacing. Wiring General/Menu Bar to them fixes several hierarchy and a11y items at once and is smaller than another bespoke layout.
8. **Give Menu Bar and Appearance real homes.** Split Extras: move "Menu Bar Icon" (`:1470`) and "Reticle"/animation into an "Appearance" pane, or at minimum move Menu Bar Icon to the top of General. This directly addresses the brief's missing panes.
9. **Regroup General:** keep only drag/snap behavior under "Dragging"; move "Allow any shortcut" next to Keyboard Shortcuts, "Launch at login" to an App/Startup group, "Double-click title bar" to Window Behavior (`:651-707`). Move Configuration/Import/Export to an Advanced section (`:824-835`).
10. **Replace "px" with "pt"** in General (`:733`, `:740`, `:776`) and for icon size (`:1496`), matching Magnetic Snap's "pt" (`:1022`, `:1040`). Explain that gap values are per-side and halved at the screen edge (`Models.swift:928-935`), and add a tooltip to "Extra gap below a notch" (`:769`).
11. **Rename/rewrite ambiguous labels**: "Use custom snap areas with no modifier" (`:661`), "Icon:" (`:1480`), "Configuration" (`:824`), "Clear List" (`:807`). Show app display names rather than raw bundle IDs (`:1952`).
12. **Fix the edge-snap checkbox round-trip** (`:667-671`, `:1982-1986`): display the actual configured modifier, or make the box explicitly mean "use ⌃⌥" and rewrite config only on explicit change.
13. **Derive the footer version** from `Bundle.main` instead of hardcoding "1.2" (`:842`), or remove the marketing line.
14. **Disable dependent controls:** "Space between windows" when uniform is off, menu bar style/size when the icon is hidden (`:1474-1499`), duration when animations are off (`:1381-1400`), reticle sub-controls when the reticle is off (`:1266-1302`). Remove the redundant "Grid: Off" option or the reticle checkbox (`Models.swift:516`).

**P2 — feedback, a11y, polish**

15. **Validate inline:** on parse failure, mark the field (red text/border or `NSAlert`) and restore the last valid value instead of returning silently (`:2046`, `:2054`, `:2068`). When clamping, say so ("Adjusted to 200 pt").
16. **Commit sliders on mouse-up**, or update a local preview and call `store.update` once on release. At minimum debounce `save()`; the observer debounce (`Models.swift:1043-1048`) does not cover disk I/O. Handlers: `:1515-1519`, `:2101-2103`.
17. **Add an opacity readout** ("60%") next to the reticle slider (`:1292-1302`), and move the icon-size value **after** its slider (`:1496-1499`).
18. **Accessibility pass:** `setAccessibilityLabel` on every numeric field, popup and slider; `setAccessibilityTitleUIElement` linking each field to its visible label; mark pane headers and sidebar groups with `NSAccessibilityHeadingRole` (`:626`, `:651`, `:712`, `:792`, `:824`, `:560-564`); give the reticle slider an accessibility value formatter; add tooltips or visible help text for jargon labels in General.
19. **Refresh accessibility status on app activation** while the window is open (`:1723-1729`), not only in `showWindow` (`:422-424`).
20. **Use system selection colors in the sidebar** instead of manual font/color painting (`:531-541`); let `NSTableView`/`NSTableCellView` handle emphasized and inactive states, and re-apply after the first layout (`:510`).
