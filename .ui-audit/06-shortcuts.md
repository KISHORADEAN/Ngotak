# UI Audit 06 — Keyboard Shortcuts pane & shortcut recorder

Scope: `Sources/Ngotak/SettingsWindowController.swift` (pane + `ShortcutRecorderView`),
`Sources/Ngotak/HotKeyManager.swift`, `Shortcut`/`WindowAction`/`ActionCategory` in
`Sources/Ngotak/Models.swift`. Read-only, no build/run. Items that need a running app are
marked UNVERIFIED.

---

## PRESENTATION

**Not a table.** The pane is an `NSScrollView` containing a `FlippedView` document with one
vertical `NSStackView` (`SettingsWindowController.swift:1443-1466`). There is no
`NSTableView`, no column headers, no row separators, no alternating backgrounds, no sorting.
It is a plain form list: category header, then one horizontal stack row per action
(`:1468-1477`).

- **One row per action**, built by `makeShortcutRow` (`:1494-1525`): fixed-width label,
  recorder badge, "Clear" button, flexible spacer (`:1518-1521`).
- **126 actions** total (`WindowAction`, `Models.swift:87-157`; counted from the enum) are
  listed via `WindowAction.allCases.filter { $0.category == self }`
  (`Models.swift:417-419`). Nothing is filtered out of the pane.
- **13 categories**, each a 10 pt bold uppercase secondary-color header
  (`SettingsWindowController.swift:1469-1471`), in this fixed order
  (`Models.swift:402-415`), with counts:

  | Category | Actions |
  |---|---|
  | Halves | 4 |
  | Corners | 4 |
  | Size & Position | 10 |
  | Thirds | 14 |
  | Fourths | 4 |
  | Sixths | 6 |
  | Eighths | 8 |
  | Ninths | 9 |
  | Fifths | 5 |
  | Displays | 4 |
  | Spaces | 14 |
  | Adjust | 8 |
  | Window | 36 |

  Grouping is geometric (halves → corners → thirds → … → spaces → window), not alphabetical
  or by frequency. "Window" (36) is the catch-all for minimize/hide/stash/unstash tabs/chain
  (`Models.swift:320-330`) and sits last, so the least-guessable actions are the farthest
  down.
- **No pane-level explanatory text.** The pane starts directly with the "HALVES" header
  (`:1468-1472`); there is no intro, no modifier-key legend, no note about mouse triggers or
  the accessibility requirement.
- Bottom of the list: a single "Restore Default Shortcuts" button (`:1479-1482`), with no
  confirmation and no undo (see RECORDER UX).
- 126 rows × 32 pt + 10 pt stack spacing + 13 headers + 13 × 18 pt custom spacing after
  headers (`:1476`) ≈ **5,700 pt of content in a ~630 pt viewport → roughly 9 screens of
  scrolling** at the default 880×660 window (`:344`).

## RECORDER UX

`ShortcutRecorderView` is a custom-drawn `NSView` (`SettingsWindowController.swift:4-158`),
not an `NSTextField`/`NSButton`.

**Recording a combo**
1. Click the badge (`mouseDown`, `:40-47`); a second click stops without saving (`:41-43`).
2. `beginRecording` sets `isRecording`, clears `pendingModifiers`, makes itself first
   responder (`:49-54`).
3. Modifier presses are previewed via `flagsChanged` (`:70-74`) and drawn as
   "⌃⌥…" plus "Type shortcut…" (`:130-141`).
4. The next key press is captured in `keyDown` (`:56-62`) or, for key equivalents,
   `performKeyEquivalent` (`:64-68`), then `handleKey` (`:76-95`):
   - Escape cancels (`:77-80`);
   - Delete / Forward Delete **clears** the binding immediately (`:81-84`);
   - a combo is accepted if it has ⌃/⌥/⇧/⌘, is a function key, or
     `allowAnyShortcut` is on (`:87-89`); otherwise it just `NSSound.beep()`s (`:90-93`).
5. On accept, `finish` stores the value, calls `onChange` (`:103-109`), which calls
   `ConfigStore.shared.setShortcut` and refreshes **all** recorder badges
   (`:1503-1508`, `:1527-1531`). Saving is debounced 0.15 s, then hotkeys re-register via
   `ConfigStore.onChange` → `AppDelegate.registerHotKeys` (`Models.swift:1042-1048`,
   `AppDelegate.swift:47-48`, `:188-194`).

**Clearing**
- Per row: the "Clear" button (`:1510-1513`) → `clearShortcut` (`:2006-2011`) →
  `store.setShortcut(nil, …)` → `refreshRecorders`.
- Delete while recording also clears (`:81-84`).
- The Clear button is **always present and enabled**, including for rows already showing
  "Not set", so it is a no-op on 77/126 rows.
- No confirmation, no undo, no "binding removed" feedback beyond the badge changing to
  "Not set".

**Restoring defaults**
- "Restore Default Shortcuts" (`:1479-1482`) → `resetShortcuts` (`:2013-2016`) →
  `ConfigStore.resetShortcuts` (`Models.swift:1019-1022`), which replaces the **entire**
  `config.shortcuts` dictionary with `Config.makeDefault().shortcuts`.
- **No confirmation dialog and no undo.** Every custom keyboard binding *and* every
  hand-edited mouse-button binding is discarded. The pane then refreshes to defaults
  (`:2015`). (Contrast: other destructive actions in this file use `NSAlert`, e.g.
  `:2123`, `:2147`.)
- There is no per-row "reset to default", so a user who clears or overwrites one default
  binding cannot see or restore that one default without wiping all 126.

**Registration / validity**
- Keyboard bindings are registered with Carbon (`HotKeyManager.swift:41-46`). Mouse-button
  shortcuts are skipped here and owned by `MouseTriggerManager` (`:22-23`).
- The pane **can display** a mouse binding ("⌃Mouse 2", `Models.swift:477-493`) if one
  exists in `config.json`, but the recorder cannot create one (a click only starts/stops
  recording, `:40-47`). Mouse triggers are config-file-only per the Extras hint
  (`SettingsWindowController.swift:1150-1153`).

## CONFLICT HANDLING

**Duplicates are silently stolen from the other action.** There is no alert, no warning
sheet, no inline error, and no beep. The only signal is that the other row's badge flips to
"Not set" when `refreshRecorders` runs — easy to miss 9 screens away.

Code path, recorder → store:

```swift
// SettingsWindowController.swift:1503-1507
let recorder = ShortcutRecorderView(shortcut: store.shortcut(for: action))
recorder.onChange = { [weak self] shortcut in
    ConfigStore.shared.setShortcut(shortcut, for: action)   // return value ignored
    self?.refreshRecorders()
}
```

```swift
// Models.swift:995-1005
if let shortcut {
    // A key combination can only belong to one action.
    for (key, existing) in config.shortcuts where key != action.rawValue
        && existing.keyCode == shortcut.keyCode
        && existing.modifiers == shortcut.modifiers
        && existing.mouseButton == shortcut.mouseButton {
        config.shortcuts[key] = nil          // <-- silently unbinds the loser
    }
}
config.shortcuts[action.rawValue] = shortcut
save()
```

So the behavior is **last-writer-wins at capture time**: the newly recorded action keeps the
combo and every previous owner is deleted. `setShortcut` is `@discardableResult`
(`Models.swift:988`) and its `Bool` is not inspected at the call site (`:1505`), though in
practice the recorder pre-validates the same modifier rule (`:87-89`), so the `false` branch
is not reachable from this UI.

Additional conflict paths with **no user-facing message at all**:

- **Hand-edited/imported config:** `HotKeyManager.register` keeps the first action seen and
  drops later duplicates, printing only to stdout:
  ```swift
  // HotKeyManager.swift:30-36
  let combo = "\(shortcut.keyCode):\(shortcut.carbonModifiers)"
  guard seen.insert(combo).inserted else {
      // Same combo bound to two actions (e.g. via config import):
      // first wins; the loser would otherwise both fire on one keypress.
      print("Ngotak: duplicate hotkey combo skipped for \(action.rawValue)")
      continue
  }
  ```
- **Registration failure** (combo already owned by macOS or another app) is also stdout-only:
  ```swift
  // HotKeyManager.swift:50-52
  } else {
      print("Ngotak: hotkey registration failed for \(action.rawValue) (status \(status))")
  }
  ```
  The row keeps showing the badge as if the shortcut works. The user gets no indication that
  ⌘Space (Spotlight) or a Raycast/Magnet shortcut was rejected.
- **No system-level conflict check** anywhere: the recorder/store never queries
  `RegisterEventHotKey` before saving, never checks `NSEvent` system shortcuts, and never
  checks the Mouse Triggers / modifier-only maps.

Does the UI tell the user? **Only indirectly**, by the displaced row silently becoming
"Not set". There is no text, badge, color, or announcement that a replacement happened.

## FINDABILITY

**No search and no filter.** `buildShortcutsPane` has no `NSSearchField`, no predicate, no
collapse/expand, no "jump to category" control (`:1440-1492`). Grep for
`Search`/`search`/`filter` in the file returns nothing in this pane.

With **126 rows across 13 categories (~9 screens)**, finding an action requires scrolling and
visually scanning. The category headers help, but:

- There is no index/sidebar or keyboard type-to-select.
- Row labels are the only identifiers; no command/keyword aliases ("left", "half", "throw",
  "stash").
- Rows for the 77 unbound actions are visually identical to bound ones except the badge text
  ("Not set", `:140`), so scanning for "what is free" is not possible.
- `ActionCategory.allCases` order is hard-coded (`Models.swift:402-415`); there is no
  "recently used" or "modified" section. A user who just changed one shortcut and returns
  later must find it again by scrolling.

**Verdict: a user cannot realistically find one action among 126 without scrolling.** This is
the single biggest usability gap in the pane.

## LABELS

**Action names** come from `WindowAction.title` (`Models.swift:159-288`) and are mostly plain
English: "Left Half", "Maximize", "Move Window to Next Space", "Stash Left → Tab 1". Quality
issues:

- Geometric names require domain knowledge: "First Third" / "Center Third" / "Last Third",
  "First Fourth" … "Last Fourth", "First Fifth", "Top Left Ninth", "First Eighth". For
  "Ninths" (9 cells) and "Eighths" (8) there is no diagram or ordering hint in the pane, and
  "First" vs "Top Left" mixes row-major and grid naming. A user must already know the
  Rectangle-style vocabulary.
- "Reasonable Size", "Almost Maximize", "Center Prominently", "Center Three Fourths",
  "Maximize Height/Width" are vague without a preview.
- "Next Chain Stage" (`:272`) means nothing without knowing the repetition-stage feature;
  it beeps unless a stage exists (`WindowManager.swift:325-331`).
- "Stash Left → Tab 1" vs "Unstash Left → Tab 1" are distinguishable, good. But there are 24
  of these tab actions plus 12 stash/4 unstash basics in one "WINDOW" bucket, which is a lot
  of near-identical labels.
- "Pin Window" (`:242`) does not say what pinning does (float above others? sticky across
  spaces?). No tooltip on rows.

**Modifier symbols are never explained.** The badges use bare glyphs: `⌃⌥⇧⌘`
(`Models.swift:495-500`). There is no legend in the Shortcuts pane, no tooltip on the badge,
and no textual expansion. The only place the glyphs are spelled out in words is an unrelated
General checkbox title, "Snap to screen edges and corners while holding ⌃⌥"
(`SettingsWindowController.swift:477`), and "Hold ⌘…" in Extras (`:1141`) — neither explains
what ⌃/⌥/⇧/⌘ are. A user who does not know the Mac glyphs has no in-app reference.

**Key labels** are reasonable for common keys (`KeyLabel`, `Models.swift:1058-1077`):
"↩", "⇥", "Space", "⌫", "⎋", arrows, Home/End/PgUp/PgDn, F1–F12. Gaps:

- **F13–F20 are accepted** by `isFunctionKey` (`Models.swift:462-466`, key codes 105/107/
  113/106/64/79/80/90) but are **not** in `KeyLabel.special` (`:1059-1065`), so they fall
  through to `charactersIgnoringModifiers` and can render as a private-use glyph or
  "Key 105" instead of "F13". UNVERIFIED exact glyph without running, but the mapping is
  demonstrably incomplete.
- Mouse bindings display as "Mouse 1…5" (`:485-493`) — only 5 buttons named, higher buttons
  fall back to "Mouse N".
- The badge never shows the words "Shortcut" or "Click to record"; an unset row says
  "Not set" (`:140`) which is clear, but nothing says the badge is interactive. Discoverability
  relies on the user guessing that the rounded box is clickable.

## A11Y

Code-inspection findings (no accessibility overrides exist anywhere in this file; the only
`setAccessibilityLabel` in the whole app is in `Todo.swift:188`):

1. **The recorder is invisible to VoiceOver.** `ShortcutRecorderView` is a bare `NSView`
   with custom `draw(_:)`; it sets no `accessibilityRole`, `accessibilityLabel`,
   `accessibilityValue`, or `accessibilityPerformPress`
   (`SettingsWindowController.swift:4-158`; grep for `setAccessibility|accessibilityLabel|
   accessibilityValue|accessibilityRole|accessibilityPerformPress|isAccessibilityElement|
   nextKeyView` finds none here). VoiceOver will likely expose an unlabeled generic group
   with no value and no action. UNVERIFIED exact VO announcement, but the code provides
   nothing to announce.
2. **Recording cannot be started from the keyboard.** `beginRecording()` is only called from
   `mouseDown` (`:40-47`); `becomeFirstResponder` just returns `true` (`:29`), and `keyDown`
   with `isRecording == false` forwards to `super` (`:56-59`). So Tab-to-focus + Space/Return
   does nothing; a keyboard-only or switch-control user cannot record a shortcut at all.
   `performKeyEquivalent` also returns false when not recording (`:64-65`).
3. **Focus is invisible.** `draw` only styles the accent border when `isRecording`
   (`:115-128`); there is no focus ring, no `focusRingType`, no first-responder check. A
   keyboard user cannot tell which badge has focus.
4. **No accessibility association between label and recorder.** Each row is an `NSStackView`
   of a label, the custom view, and a button (`:1494-1521`). There is no
   `setAccessibilityLabel` on the recorder, no `accessibilityChildren` grouping, and no
   `nextKeyView` chain. A VoiceOver user hears the action name, then an unlabeled element,
   then "Clear, button" — with no statement of which shortcut is set.
5. **126 identical "Clear" buttons.** The action is encoded in
   `NSUserInterfaceItemIdentifier` (`:1513`), which is not spoken by VoiceOver; the button
   title is always "Clear" (`:1510`). Each button should be labeled "Clear shortcut for
   <action>" (and disabled when already unset).
6. **Keyboard navigation of the list is not defined.** The pane is a scroll view + stack
   view, not a table with row selection. There is no arrow-key navigation, no type-to-select,
   no `nextKeyView` wiring. Tab order is left to AppKit's default key-view loop, which may
   not even include the custom view. UNVERIFIED tab behavior, but nothing is explicitly set.
7. **Resigning focus silently discards a recording** (`:31-38`) — no announcement, no
   "recording cancelled" feedback. With VoiceOver focus changes this can happen unexpectedly.
8. **Category headers are plain labels**, not accessibility headings/group labels
   (`:1469-1472`), so VO users cannot jump between categories.
9. Positive: standard `NSButton` Clear/Restore controls and `NSTabView` tabs are accessible
   by default, and the pane is inside the standard tab view (`:354-370`).

## Actions listed but not bindable / not working (Q8)

All 126 actions are listed and all are keyboard-recordable (subject to the modifier rule),
so there is no action that is inherently mouse-only. But the pane does not distinguish
"bindable" from "won't do anything yet":

- **Unbound by default: 77 of 126.** 49 have defaults (`Config.defaultShortcuts`,
  `Models.swift:713-721`; `defaultShortcut` `:343-399`); 3 explicitly return nil
  (`maximizeHeight`, `maximizeWidth`, `toggleFullScreen`, `:356`/`:378`) and 74 fall through
  `default: return nil` (`:397`). The UI shows "Not set" (`SettingsWindowController.swift:
  140`) for all of them — accurate, but it does not distinguish "never had a default" from
  "you cleared this".
- **`Next Chain Stage`** beeps unless `lastStagedAction` is set
  (`WindowManager.swift:325-331`); the shortcuts pane never says this action requires a
  repetition chain to be configured.
- **`Move Window to Space 1…10`** depend on the private CGS API; the caveat exists only in
  the Extras tab (`SettingsWindowController.swift:1215-1216`), not here.
- **`Next Space` / `Previous Space`** depend on the Mission Control "Move left/right a space"
  shortcuts being enabled; again documented only in Extras (`:1216`).
- **`Unstash … Tab 1–3`** are no-ops/beeps when nothing is stashed in that tab
  (`WindowManager.swift:344-347`); no hint here.
- **Every action requires Accessibility permission**; failure beeps
  (`WindowManager.swift:258-263`), and the permission status/controls live only in the
  General tab (`SettingsWindowController.swift:440-451`, refreshed at `:1533-1539`). The
  Shortcuts pane never shows whether hotkeys can actually fire.
- **Mouse-button bindings** are displayable here but not creatable here; the Extras hint says
  they live in `config.json` (`:1150-1153`). The pane does not mention this, so a user who
  wants "mouse 4 = Left Half" has no path from this screen.
- **Modifier-only combos** (e.g. hold ⌃⌥) likewise cannot be recorded here; they are
  config-only (`Extras`, `:1160-1162`).

---

## RECOMMENDED FIXES

Ordered by user impact per unit of change.

1. **Make conflicts explicit (highest priority).** Change `ConfigStore.setShortcut` to return
   the displaced action(s) instead of mutating silently (`Models.swift:995-1005`). In
   `recorder.onChange` (`SettingsWindowController.swift:1504-1507`) show an inline note or
   `NSAlert` — "⌃⌥← was assigned to Previous Display. Reassign?" — or, better, block the save
   and highlight the conflicting row. Also surface `HotKeyManager` registration failures
   (`HotKeyManager.swift:50-52`) as an inline warning on that row instead of stdout.
2. **Add search.** An `NSSearchField` at the top of the pane filtering the stack by
   `action.title` (and aliases) is ~20 lines and solves the 126-row findability problem. Hide
   category headers with no matches; optionally add a "Modified only" / "Unassigned only"
   filter — the latter directly answers "which keys are free?".
3. **Make the recorder keyboard- and VoiceOver-operable.** In `ShortcutRecorderView`:
   `setAccessibilityRole(.button)`, `setAccessibilityLabel("Shortcut for \(action.title)")`
   (pass the action in), `accessibilityValue` = `displayString` or "Not set",
   `accessibilityPerformPress` → `beginRecording()`, and start recording on Space/Return in
   `keyDown` when not recording (`:56-59`). Draw a focus ring when first responder
   (`:111-128`) and set `nextKeyView` chains in `makeShortcutRow`.
4. **Label the Clear buttons** "Clear shortcut for <action>" and disable them when
   `store.shortcut(for:) == nil` (`:1510-1513`). Same for the recorder's VO label.
5. **Confirm "Restore Default Shortcuts"** with an `NSAlert` that states how many custom
   bindings will be replaced, and mention that mouse-button bindings are included
   (`:2013-2016`, `Models.swift:1019-1022`). Add a per-row "reset to default" affordance, or
   show the default value in the row when it differs from the current one.
6. **Add a pane header/legend**: "Click a shortcut to record. ⌃ Control · ⌥ Option · ⇧ Shift ·
   ⌘ Command. Delete clears. Bare keys need the 'Allow any shortcut' option in General."
   Move or duplicate the `allowAnyShortcut` checkbox into this pane (`:501-505`), because the
   recorder's beep (`:90-93`) is otherwise unexplained.
7. **Improve row layout**: add a two-column header ("Action" / "Shortcut"), a hairline
   separator or alternating row background so 126 rows are scannable, and disable Clear when
   unset. Consider replacing the stack with an `NSTableView` (view-based, two columns) to get
   row selection, keyboard navigation, and VoiceOver table semantics for free.
8. **Say which actions need setup**: append a secondary hint to `chainNext`,
   `moveWindowToSpace*`, `next/previousSpace`, and `unstash*Tab*` rows, and show the
   Accessibility status in this pane (not only General).
9. **Fix function-key labels**: add F13–F20 to `KeyLabel.special` (`Models.swift:1059-1065`)
   or derive the label from the function-key code table used by `isFunctionKey` (`:462-466`).
10. **Show mouse/modifier-only bindings honestly**: either add a mouse-button capture mode to
    the recorder or add a note on rows whose binding has `mouseButton != nil` that it is
    edited in Extras/config.json.

---

### Unverified / not checked
- Exact VoiceOver announcements, tab order, and focus-ring behavior (no run allowed).
- Whether `NSTextField(labelWithString:)` truncates with an ellipsis at 280 pt (longest title
  is ~190 pt at 13 pt, so likely moot at the 760 pt minimum window width, `:349`).
- Whether Carbon `RegisterEventHotKey` rejects specific system combos on the tested macOS
  version, and whether the private CGS space API still works.
