# 07 — Extras and Todo

Read-only audit, completed from code plus an offscreen render of Extras. No live Todo interaction, so focus/drag behavior is **UNVERIFIED**.

---

## EXTRAS INVENTORY

`buildExtrasPane` (`SettingsWindowController.swift:1221-1497`). Sections in order:

| Section | Controls | Line |
|---|---|---|
| **Reticle** | show grid checkbox, Grid popup, require-modifier checkbox, Overlay opacity slider (0.05–1.0, no readout) | `:1257-1300` |
| **Window Throw** | enable, flick velocity threshold (pt/s), ⌘-long-throw checkbox, haptic checkbox | `:1301-1331` |
| **Mouse Triggers** | enable, right-click, modifier-only, hold time (s) | `:1335-1362` |
| **Displays** | Treat all displays as one; Animate window moves + Duration (s) | `:1367-1394` |
| **Spaces** | **information only** — header + hint, zero controls | `:1398-1400` |
| **Todo Mode** | enable sidebar, Sidebar edge popup, Width (px), stash-to-todo checkbox | `:1405-1443` |
| **App Rules** | Add Frontmost App…, rule list | `:1448-1460` |
| **Menu Bar Icon** | Hide icon, style popup, size slider 10–28 "px" with value **before** the slider | `:1465-1494` |

The pane is a single scrolling stack of six unrelated product areas. Menu Bar and animation are the only appearance controls, and they sit under **Advanced → Extras → scroll to bottom**.

---

## APP RULES

- The only add path is `"Add Frontmost App…"` (`:1451`), which uses whatever app is frontmost when clicked. As with General's ignore button, opening Settings makes Ngotak frontmost, so the target must be chosen before the click and the action has no picker.
- Rules are rendered as a vertical `NSStackView` (`:1454-1459`) refreshed by `refreshAppRules()`. Names are clamped to 150 pt (`:1532`); long names truncate with no tooltip.
- There is no per-rule edit affordance beyond delete; no enable/disable; no empty state beyond an empty stack.
- No confirmation on delete.
- A11y: no labels/roles on the add button or rule rows.

---

## MOUSE TRIGGERS

The UI is **toggles plus hand-edited JSON**. The hint says so verbatim:

> "Mouse buttons and modifier-only combos can trigger actions. Mouse button shortcuts are stored in config.json (mouseButton); modifier-only combos map their raw modifier bits to an action in modifierOnlyTriggers."

(`:1336-1337`)

- There is no recorder, no action picker, no list of configured mouse bindings, and no way to discover which raw modifier bits map to which action from the UI.
- The three checkboxes (`:1338-1346`) and the delay field (`:1350-1357`) are the entire visible surface.
- This is a plain usability defect for a feature the app advertises: a normal user cannot configure it, and a power user must edit JSON while the app runs.

---

## TODO UI

`TodoWindowController` (`Todo.swift:81-211`):

- **Window**: `NSPanel` 320×420, `.titled, .closable, .resizable, .utilityWindow`, floating, all Spaces, full-screen auxiliary (`:87-96`). No frame autosave; `panel.center()` every launch (`:97`).
- **Todo Mode** docks it to `NSScreen.main`'s visible frame, full height, configurable width and left/right edge (`:157-170`). Docking uses the main display, not necessarily the display the panel was on, and there is no exit affordance inside the panel.
- **List**: `NSTableView`, row height 24, bezel border, two columns (24 pt checkbox, 260 pt text) (`:102-116`).
- **Add**: text field + Add button; Return adds (`:119-127`, `:198-201`). Blank input is rejected silently by `TodoStore.add`.
- **Toggle**: checkbox per row (`:184-189`).
- **Delete**: **no UI**. `TodoStore.remove` exists (`Todo.swift:55-58`) but nothing calls it; users can only complete or clear everything.
- **Reorder**: not supported (`NSTableView` has no drag source/destination).
- **Edit**: `TodoStore.update` exists (`:49-53`) but the text column is a label, not an editable field.
- **Clear Completed**: immediate, no confirmation, no count (`:208-210`).
- **Empty state**: an empty bordered table with no message or call to action.
- **Visual**: `.bezelBorder` is a legacy look; row typography changes size (12 → 13) when done rather than using strikethrough or a muted color only; the checkbox column is unlabeled.
- **A11y**: the only accessibility label in the entire app is the checkbox (`:188`). The text column is a static label; rows are not described as a group; the add field has a placeholder but no label.

---

## MIS-GROUPING

- **Menu Bar Icon** belongs in General or a new Appearance/Menu Bar pane, not the bottom of Extras.
- **Animate window moves + Duration** is appearance/behaviour, not Displays.
- **Todo Mode** is a feature surface, not an "Extra"; docking controls could live with Todo itself.
- **Spaces** is a content-free section: separator + header + hint + separator, no settings (`:1398-1400`). It duplicates documentation that belongs in help.
- **Mouse Triggers** is a feature with no real UI; it inflates the pane without giving the user control.
- **Reticle** is visual behaviour and could sit with Snapping or Appearance.

---

## A11Y

- Zero labels/roles on popups, sliders, numeric fields, rule rows, or the mouse-trigger toggles.
- The Reticle opacity slider has neither a visible value nor an accessible value; the menu-bar size slider's value sits before the track, reading like a title.
- Todo checkbox labels use the full item text (good) but there is no row-level action or delete command for keyboard/VoiceOver users.
- App Rules rows are static text with no delete button exposed per row (button lookup is by view walk).
- No Reduce Motion handling for the "Animate window moves" feature; the toggle is the only control.

---

## RECOMMENDED FIXES

1. Split Extras: **Appearance** (menu bar icon, reticle, animations), **Input** (shortcuts, mouse triggers), **Advanced** (Spaces, config import/export, app rules).
2. Give mouse triggers a real recorder and action picker, or remove the toggles until one exists; never tell users to edit `config.json` in a settings pane.
3. Add per-row delete (with undo) and inline rename to Todo; add drag-to-reorder; add an empty state with "Add your first task"; confirm Clear Completed.
4. Autosave the Todo panel frame; dock on the screen it was last on; add an "Undock" control in the panel.
5. Replace `.bezelBorder` with a flat list matching the sidebar/table style; use a strikethrough for done items.
6. App Rules: add an app picker (NSOpenPanel) instead of "frontmost", show app icons/names, add enable/disable and delete-with-undo.
7. Move "Spaces" copy into help; delete the empty section.
8. Disable dependent controls: reticle sub-controls when the grid is off, duration when animation is off, menu-bar style/size when the icon is hidden, Todo edge/width when Todo Mode is off.
9. Replace "px" with "pt" for icon size and todo width; put slider values after the track; add an opacity percentage.
10. Add accessibility labels and heading roles throughout, and keyboard paths for the todo list and rule list.

Skipped: no interaction test, so panel docking, focus, and drag behavior are **UNVERIFIED**.
