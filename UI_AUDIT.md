# Ngotak UI/UX Audit — Phase 1

**Date:** 2026-11-23
**Scope:** every user-facing surface in Ngotak 1.3 — Settings, menu bar, overlays, Intelligence card, Todo, permissions/empty states.
**Method:** read-only static audit of the Swift/AppKit sources, plus offscreen renders of all seven Settings panes in Light and Dark (`--snapshot-ui`). No app launch, no TCC prompt, no global hotkeys registered.

Evidence is split into ten surface reports in `.ui-audit/` (01–10). This file is the consolidated decision document.

---

## What is verified today

- `swift build` passes with no warnings; `swift test` passes **59/59**.
- Settings now uses a **sidebar shell** with eight panes, autosaved frame, 1000×700 default, 990×600 minimum. All eight panes render in Light and Dark without constraint crashes.
- Every pane has been rendered offscreen in Light and Dark at 990×600 (`/tmp/gen-0d.png`, `/tmp/app-1c.png`, `/tmp/snap4.png`, `/tmp/mag-light.png`, `/tmp/ws-light.png`, `/tmp/int-light2.png`, `/tmp/sc-light.png`, `/tmp/ext-light.png` and their `-dark` pairs). The offscreen path is dev-only and exits before `AppDelegate` installs the LaunchAgent or hotkeys.
- The existing engine, config schema, and 49 default shortcuts are untouched.

What is **not** verified: VoiceOver output, real contrast on the HUD panel, live drag/snap feel, multi-display placement, and whether the saved window frame restores correctly on every launch. These are marked UNVERIFIED in the surface reports.

---

## Implementation progress

Phase 1 (this audit) and Phase 2 are complete. Phase 3 (Settings redesign) is implemented across all eight panes and verified by build, tests, and offscreen renders:

- **Design system adoption** — `Theme` typography, colours, spacing, and footer copy are used by every Settings section; pane headers are `GroupLabel`, hints are 11 pt with a 600 pt measure. Documented in `docs/DESIGN_SYSTEM.md`.
- **Appearance pane** — new sidebar pane containing the reticle and menu-bar icon settings, which were previously buried at the bottom of Extras. Sidebar order is now General, Appearance, Snap Areas, Magnetic Snap, Workspace Profiles, Intelligence, Keyboard Shortcuts, Extras.
- **Cards and rows** — General, Appearance, Snap Areas, Magnetic Snap, Workspace Profiles, Intelligence, and Extras use `SettingsCard`/`SettingsRow` with native switches, popups, and sliders; the Keyboard Shortcuts pane keeps a searchable list because each row is a recorder, not a preference.
- **Dependency gating** — Magnetic Snap, Intelligence, Reticle, Window Throw, Mouse Triggers, Todo Mode, menu-bar style/size, and animation duration disable when their feature is off.
- **Destructive actions** — clearing ignored apps, Magnetic exclusions, suggestion history, completed tasks, and deleting a snap area now confirm first.
- **Input feedback** — invalid numeric fields beep and restore the current value; export, import, launch-at-login, and shortcut-collision failures show feedback instead of failing silently.
- **Snap Areas** — the pane scrolls, the preview uses `Theme` colours with an empty state, and existing areas can be dragged to move them on the preview.
- **Todo** — per-row delete, strikethrough for completed tasks, an empty state, and a confirmation for Clear Completed.
- **Intelligence card** — native popover material, safety line, Dismiss as the default button, placement on the screen under the pointer, Escape to dismiss, VoiceOver announcement, and auto-dismiss paused while the pointer rests on the card.
- **Reduce Motion** — window move animations are skipped when the system setting is on.
- Copy fixes: `px` → `pt`, "Icon" → "Style", "Clear List…", "Quarters (4 × 1)".

Still open from the audit: a real menu-bar redesign (Phase 5), workspace profile previews (Phase 6), editable Intelligence rules, shortcut conflict explanations (Phase 8), and a full VoiceOver/keyboard pass (Phase 9). The Settings fitting width is still 1095 pt because legacy panes impose fixed-width controls; the 990 pt minimum is a workaround.

---

## Information architecture (current)

| Group | Pane | Source |
|---|---|---|
| General | General | `buildGeneralPane` |
| Window | Snap Areas | `buildSnapAreasPane` |
| Window | Magnetic Snap | `buildMagneticSnapPane` |
| Workspace | Workspace Profiles | `buildWorkspacePane` |
| Workspace | Intelligence | `buildIntelligencePane` |
| Interaction | Keyboard Shortcuts | `buildShortcutsPane` |
| Advanced | Extras | `buildExtrasPane` |

The sidebar fixed the flat seven-tab shell. The **content** inside each pane is still the 1.2-era layout: one long stack of bold 13 pt headers, hint paragraphs, controls, and separators. There are no cards, no dependency gating, and no page-level hierarchy beyond the sidebar label.

---

## Top issues, ranked

### P0 — trust and usability blockers

| # | Issue | Evidence | Phase |
|---|---|---|---|
| 1 | **No dependency gating.** Magnetic Snap off leaves all its controls enabled; Intelligence off leaves automatic suggestions/context/cooldown enabled; Reticle off leaves grid/opacity enabled; menu-bar style/size stay enabled when the icon is hidden; duration stays enabled when animation is off. | Renders `/tmp/tab-2.png`, `/tmp/tab-4.png`, `/tmp/tab-6.png`; `:1005-1086`, `:1123-1181`, `:1267-1300`, `:1474-1493` | 3 |
| 2 | **Destructive actions are plain buttons with no confirmation or undo.** Clear ignored apps, Delete snap area, Clear excluded apps, Clear suggestion history, Clear Completed, Delete layout. | `:2191-2194`, `:2220-2226`, `:1097-1098`, `:1188-1189`, `Todo.swift:208-210` | 3 |
| 3 | **Silent failures and swallowed input.** Invalid numbers return silently; clamping is silent; launch-at-login result is ignored; export failures are `try?`; workspace persistence errors print only. | `:2046`, `:2054`, `:2068`, `:2039-2043`, `:2021-2023`, `WorkspaceManager.swift:213-215` | 3 |
| 4 | **Shortcuts cannot be used at scale.** 126 actions in a 9-screen flat list, no search/filter, conflicts are silently last-writer-wins, and the recorder can only be started with the mouse. | `.ui-audit/06-shortcuts.md`; `Models.swift:995-1005`; `SettingsWindowController.swift:40-47` | 8 |
| 5 | **The menu bar is a 204-entry index, not a menu.** 126 unique actions, 47 duplicated leaves, shortcuts appended as spaces, no permission or empty states. | `.ui-audit/08-menu-bar.md`; `AppDelegate.swift:228-400` | 5 |
| 6 | **Accessibility is effectively absent.** One `setAccessibilityLabel` for ~340 controls; 126 identical "Clear" buttons; no keyboard path into the shortcut recorder or snap-area canvas; no heading roles; no `nextKeyView`; no Reduce Motion anywhere. | `.ui-audit/10-tokens-a11y.md`; `Todo.swift:188` | 9 |
| 7 | **Workspace Profiles has no list, no preview, no actionable report.** A single 240 pt popup, flat action buttons, raw bundle IDs in failure reports, generic success modal, and a misleading empty-state hint. | `.ui-audit/04-workspace-profiles.md`; `:909-990`, `:2110`, `:2146-2151` | 6 |
| 8 | **Mouse triggers are JSON-only.** The pane literally tells the user to edit `config.json`. | `:1336-1337` | 3/8 |
| 9 | **The snap editor has no direct manipulation.** Drag creates; editing means typing percentages; no move/resize, no undo, no keyboard, no empty state; the preview is a flat grey block. | `.ui-audit/03-snapping-magnetic.md`; `:162-289`, `:1847-1858` | 3 |
| 10 | **Todo is read-only in practice.** No per-item delete, no reorder, no inline edit, no empty state, legacy bezel border; Clear Completed is unconfirmed. | `.ui-audit/07-extras-todo.md`; `Todo.swift:81-211` | 3 |

### P1 — hierarchy, copy, and visual quality

11. **Panes are flat and uniform.** Every setting has the same visual weight; section headers, hints, rows, and controls all sit in one column. The new `SettingsCard`/`SettingsRow`/`GroupLabel` exist but are unused outside the sidebar.
12. **The window minimum is 990 pt** because the legacy content still requires 767 pt after the 220 pt sidebar. The fixed 720 pt separator was made a soft preference to stop the window from locking, but the content is not fluid yet.
13. **Label debt.** `px` for points, "Icon:", "Configuration", "Clear List", raw bundle IDs, "Quarters (4×1)", developer copy in Intelligence rules, "Starting context detection…" while disabled, and a stale "Ngotak 1.2" footer.
14. **Two exclusion lists with different names and no explanation** (Ignored Apps vs Excluded Applications).
15. **Long line lengths.** Hints run the full 700+ pt content width; reading would improve at ~560–600 pt measure.
16. **The Intelligence card is the only HUD surface** (`.hudWindow`, radius 12) in an otherwise native app; it can appear on the wrong display and auto-dismisses in 15 s.
17. **Overlay language is close but not systematic:** radius 10 (snap/reticle would be 0), stroke 2 vs 1.5/3, labels 10 pt in two different color treatments.
18. **No success feedback** for toggles, exports, or profile saves; only failures (sometimes) alert.
19. **No Restore Defaults** outside shortcuts.
20. **Import replaces the entire config with no pre-confirmation** and refreshes only part of the UI, leaving General/Menu Bar/Reticle stale.

---

## Surface summaries

### Shell and navigation — `.ui-audit/01-settings-shell.md`

Addressed in this pass: sidebar, autosave, 1000×700 default, 990×600 minimum, soft separator width, eager pane construction preserved, `showWindow` refresh restored. Remaining: panes are not fluid below 990 pt; Snap Areas has no scroll shell; three header/hint/row systems remain; dead code (`areaControls`, `addButton`, `selectedArea()`, `appRulesList()`).

### General / appearance — `.ui-audit/02-general-appearance.md`

No Appearance or Menu Bar pane exists. Menu Bar Icon is the last section of Extras. "Dragging" contains shortcut, double-click, and login settings. Gaps are four controls for one model with unexplained precedence. Ignored apps show bundle IDs. Import/Export live under a vague "Configuration" header. Sliders write the full config to disk on every tick.

### Shortcuts — `.ui-audit/06-shortcuts.md`

126 rows, 13 hard-coded category headers, 49 bound by default. No search, no "unassigned" filter, no column headers. Conflict resolution deletes the previous owner silently. Recorder requires a mouse; Escape cancels, Delete clears; modifiers or a function key are required unless the unsafe escape hatch is on. F13–F20 are accepted but missing from the label table.

### Workspace Profiles — `.ui-audit/04-workspace-profiles.md`

One popup, seven flat buttons, one summary line. No profile list/cards, no display/window counts per row, no layout preview even though normalized frames per display are stored. Empty state copy says starter profiles reappear but they do not. Restore reports are generic; missing apps are raw IDs; `isComplete` is unused. Import is merge-only and accepts junk JSON as "Imported 0 profiles".

### Intelligence — `.ui-audit/05-intelligence.md`

Panel is safe (Apply only, non-activating) but HUD-styled, 15 s timeout, main-screen placement, no "never automatic" line, no accessibility labels. Settings show a wall of config-file documentation and raw bundle IDs; rules are not editable; disabled state does not gate sub-controls; empty history has no action.

### Snapping / Magnetic / Snap Areas — `.ui-audit/03-snapping-magnetic.md`

Magnetic is a flat list with no behaviour/visual split and no dependency gating. Snap editor is drag-create + typed percentages; no move/resize handles, undo, keyboard path, or empty state. Preview is a flat grey canvas with a 10 pt hint. Delete is immediate. The pane does not scroll at the 600 pt minimum.

### Extras / Todo — `.ui-audit/07-extras-todo.md`

Eight unrelated sections in one scroll. Mouse triggers are JSON-only. App rules use "frontmost app" as the picker. Todo has no delete/reorder/edit/empty state, no frame autosave, and docks to `NSScreen.main`. Menu Bar and animation settings are buried at the bottom.

### Menu bar — `.ui-audit/08-menu-bar.md`

204 entries at zero layouts, 181 actionable leaves, 126 unique actions, 47 duplicates. Quick list then a 140-entry "All Actions" tree, 33-entry Stash, 9-entry Window, layouts, then app items. Shortcuts are appended to titles with four spaces; no native key column. No permission status, recent layouts, profile shortcuts, or About details. Hidden-icon recovery points at a nonexistent System Settings pane.

### Overlays — `.ui-audit/09-overlays.md`

Snap and reticle reuse one window, use semantic accent, cover all Spaces, and work with negative display origins. Reticle repaints the whole screen on every pointer move. No Reduce Motion anywhere; window-move and magnetic tweens ignore it. Intelligence HUD is the only dark surface. Radius/stroke/label treatment is not systematic.

---

## Visual system baseline

`Sources/Ngotak/UI/NgotakDesignSystem.swift` now defines:

- semantic colors: background, sidebar, card, selection, separator, border, three label levels, accent, success/warning/danger;
- type scale: 22 title, 13 section, 10 group label, 13 body, 11 secondary, 10 caption, 11 mono shortcut;
- 4 pt spacing scale plus content inset, row inset, row heights, sidebar width;
- radii 6/8/10;
- `Theme.Motion` with Reduce Motion support;
- `GroupLabel`, `SettingsCard`, `SettingsRow`, `EmptyStateView`, `ShortcutBadge`.

Only the sidebar shell currently uses it. Phase 2 is adoption, not invention.

**Native constraint:** all colors are semantic system colors or appearance-adaptive; no hardcoded hex is used in views. The dark appearance render is clean. No gradients, glass, or decorative motion is proposed.

---

## Copy debt (fix in the pane that owns it)

- `px` where the value is points: gaps, icon size, todo width.
- `Icon:` labels a style popup; the size value sits before its slider.
- `Clear List`, `Configuration`, `Quarters (4×1)`, `Extra gap below a notch`.
- Raw bundle IDs in ignored apps, exclusions, workspace reports, app rules, Intelligence rules.
- "Rules are stored in config.json…" and the mouse-trigger JSON sentence.
- "Starting context detection…" while Intelligence is off.
- "Ngotak 1.2" footer; "open Settings from System Settings" recovery hint.
- "Workspace" vs "Workspace Profiles"; "Ignore" vs "Exclude".

---

## Phase plan

**Phase 2 — Design system adoption.** Replace ad-hoc headers/hints/rows with `GroupLabel`, `SettingsCard`, `SettingsRow`, `EmptyStateView`; route every pane through one scrolling helper; add disabled/destructive/validation styles. Acceptance: no literal font/color/spacing values in pane code outside `Theme`; all panes render at 990×600 and 1200×800.

**Phase 3 — Settings redesign.** Split Extras into Appearance, Menu Bar, Input, Advanced; move Menu Bar and animation out of Extras; add dependency gating, inline validation, confirmations/undo, success feedback, and a real empty state per pane; make Snap Areas scroll; make rows fluid.

**Phase 4 — Dashboard.** A Home pane/popover with permission status, active profile, quick actions, recent activity, and "nothing leaves this Mac" reassurance.

**Phase 5 — Menu bar.** Cut the 204-entry tree to a curated quick list + searchable All Actions; native right-aligned shortcuts; permission-aware validation; recent layouts; About with version/build.

**Phase 6 — Workspace Profiles.** Profile list/cards, per-display layout preview, preflight report with app names and fixes, empty state, import validation.

**Phase 7 — Intelligence.** Panel on the active display, pause-on-hover, Dismiss as default, explicit safety copy, editable rules, actionable empty states, replace HUD.

**Phase 8 — Magnetic Snap + shortcuts.** Recorder keyboard path, conflict prompt, search/“unassigned only”, snap-area handles/undo, grouped Magnetic settings, commit-on-release sliders.

**Phase 9 — Interaction and accessibility.** Labels/roles/headings for every control, key-view loops, focus rings, VoiceOver announcements, Reduce Motion, Increase Contrast, color-independent state.

**Phase 10 — Regression.** Rebuild, 36 tests, all-pane Light/Dark snapshots at min and default size, release artifact verification, manual QA matrix.

---

## Unverified / risks

- VoiceOver order and announcements; contrast of the HUD card and reticle labels at low opacity.
- Live snap/magnetic feel, reticle frame cost on 5K displays, multi-display placement.
- Window frame restoration across launches (autosave was exercised offscreen only).
- Whether any third-party automation depends on `--settings-tab N`; the pane order changed with the sidebar (General, Snap Areas, Magnetic, Workspace, Intelligence, Shortcuts, Extras). No references were found in the repo.
- The 990 pt minimum is a workaround for legacy fixed widths; Phase 3 must remove the underlying 767 pt requirement before the minimum can drop.

No signing, notarization, distribution, or production-readiness claim is made here. Release blockers remain in `RELEASE_AUDIT.md`.
