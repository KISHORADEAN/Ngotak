# 08 — Menu Bar Item & Status Menu

Read-only audit. Primary files: `Sources/Ngotak/AppDelegate.swift`, `Sources/Ngotak/Models.swift`. Supporting: `SettingsWindowController.swift`, `HotKeyManager.swift`, `WindowManager.swift`, `Layouts.swift`, `WorkspaceManager.swift`, `LaunchAtLogin.swift`, `Resources/Info.plist`. No build or run performed. Anything that depends on AppKit runtime rendering or LaunchServices behavior is marked **UNVERIFIED**.

## MENU TREE

Construction: `AppDelegate.rebuildMenu()` (`AppDelegate.swift:228-333`) creates a brand-new `NSMenu` on every config/layout change (`:47-52`, `:64-66`, `:225`), then assigns it to the status item (`:332`). The status item itself is created in `applyStatusItem()` (`:198-226`). The menu is a status-bar menu, not an app main menu; `NSApp.mainMenu` is never set anywhere in `Sources/` (grep: no matches).

Counts below assume **zero saved layouts**; default shortcuts are from `WindowAction.defaultShortcut` (`Models.swift:344-399`). The live menu uses the user's config via `store.shortcut(for:)` (`AppDelegate.swift:337`), so individual shortcuts may differ.

**Totals:** 23 top-level entries (3 separators, 4 submenu parents, 16 leaves). 204 total entries = 181 actionable leaves + 18 submenu parents + 5 separators. 126 unique `WindowAction` commands; 47 displayed leaves are exact duplicates of an `All Actions` leaf. With `n` saved layouts: **207 + 2n** entries, **181 + 2n** actionable leaves.

```
- Left Half                                      ⌃⌥←
- Right Half                                     ⌃⌥→
- Top Half                                       ⌃⌥↑
- Bottom Half                                    ⌃⌥↓
- Top Left                                       ⌃⌥U
- Top Right                                      ⌃⌥I
- Bottom Left                                    ⌃⌥J
- Bottom Right                                   ⌃⌥K
- Maximize                                       ⌃⌥↩
- Center                                         ⌃⌥C
--- separator ---                                  (AppDelegate.swift:237)
- ▸ All Actions                                    (:239-251)
  - ▸ Halves
    - Left Half                                  ⌃⌥←
    - Right Half                                 ⌃⌥→
    - Top Half                                   ⌃⌥↑
    - Bottom Half                                ⌃⌥↓
  - ▸ Corners
    - Top Left                                   ⌃⌥U
    - Top Right                                  ⌃⌥I
    - Bottom Left                                ⌃⌥J
    - Bottom Right                               ⌃⌥K
  - ▸ Size & Position
    - Maximize                                   ⌃⌥↩
    - Almost Maximize                            ⌃⌥M
    - Maximize Height                            [unbound]
    - Maximize Width                             [unbound]
    - Center                                     ⌃⌥C
    - Center Half                                ⌃⌥D
    - Center Prominently                         ⌃⌥P
    - Center Three Fourths                       [unbound]
    - Reasonable Size                            [unbound]
    - Move to Center                             [unbound]
  - ▸ Thirds
    - First Third                                ⌃⌥1
    - Center Third                               ⌃⌥2
    - Last Third                                 ⌃⌥3
    - First Two Thirds                           ⌃⌥H
    - Last Two Thirds                            ⌃⌥G
    - Top Third                                  [unbound]
    - Middle Third                               [unbound]
    - Bottom Third                               [unbound]
    - Top Two Thirds                             [unbound]
    - Bottom Two Thirds                          [unbound]
    - Top Left Two Thirds                        [unbound]
    - Top Right Two Thirds                       [unbound]
    - Bottom Left Two Thirds                     [unbound]
    - Bottom Right Two Thirds                    [unbound]
  - ▸ Fourths
    - First Fourth                               ⌃⌥4
    - Second Fourth                              ⌃⌥5
    - Third Fourth                               ⌃⌥6
    - Last Fourth                                ⌃⌥7
  - ▸ Sixths
    - Top Left Sixth                             [unbound]
    - Top Center Sixth                           [unbound]
    - Top Right Sixth                            [unbound]
    - Bottom Left Sixth                          [unbound]
    - Bottom Center Sixth                        [unbound]
    - Bottom Right Sixth                         [unbound]
  - ▸ Eighths
    - First Eighth                               [unbound]
    - Second Eighth                              [unbound]
    - Third Eighth                               [unbound]
    - Fourth Eighth                              [unbound]
    - Fifth Eighth                               [unbound]
    - Sixth Eighth                               [unbound]
    - Seventh Eighth                             [unbound]
    - Last Eighth                                [unbound]
  - ▸ Ninths
    - Top Left Ninth                             [unbound]
    - Top Ninth                                  [unbound]
    - Top Right Ninth                            [unbound]
    - Left Ninth                                 [unbound]
    - Center Ninth                               [unbound]
    - Right Ninth                                [unbound]
    - Bottom Left Ninth                          [unbound]
    - Bottom Ninth                               [unbound]
    - Bottom Right Ninth                         [unbound]
  - ▸ Fifths
    - First Fifth                                [unbound]
    - Second Fifth                               [unbound]
    - Third Fifth                                [unbound]
    - Fourth Fifth                               [unbound]
    - Last Fifth                                 [unbound]
  - ▸ Displays
    - Next Display                               ⌃⌥⌘→
    - Previous Display                           ⌃⌥⌘←
    - Move to Next Display                       [unbound]
    - Move to Previous Display                   [unbound]
  - ▸ Spaces
    - Next Space                                 [unbound]
    - Previous Space                             [unbound]
    - Move Window to Next Space                  [unbound]
    - Move Window to Previous Space              [unbound]
    - Move Window to Space 1                     [unbound]
    - Move Window to Space 2                     [unbound]
    - Move Window to Space 3                     [unbound]
    - Move Window to Space 4                     [unbound]
    - Move Window to Space 5                     [unbound]
    - Move Window to Space 6                     [unbound]
    - Move Window to Space 7                     [unbound]
    - Move Window to Space 8                     [unbound]
    - Move Window to Space 9                     [unbound]
    - Move Window to Space 10                    [unbound]
  - ▸ Adjust
    - Restore                                    ⌃⌥⌫
    - Larger                                     ⌃⌥=
    - Smaller                                    ⌃⌥-
    - Move Left                                  ⌃⌥⇧←
    - Move Right                                 ⌃⌥⇧→
    - Move Up                                    ⌃⌥⇧↑
    - Move Down                                  ⌃⌥⇧↓
    - Toggle Full Screen                         [unbound]
  - ▸ Window
    - Minimize                                   [unbound]
    - Minimize Others                            [unbound]
    - Hide App                                   [unbound]
    - Unminimize All                             [unbound]
    - Cascade Windows                            [unbound]
    - Pin Window                                 [unbound]
    - Stash Left                                 ⌃⌥A
    - Stash Right                                ⌃⌥S
    - Stash Top                                  ⌃⌥T
    - Stash Bottom                               ⌃⌥B
    - Unstash All                                ⌃⌥⇧H
    - Stash Left → Tab 1                         ⌃⌥⇧A
    - Stash Left → Tab 2                         ⌃⌥⇧S
    - Stash Left → Tab 3                         ⌃⌥⇧D
    - Stash Right → Tab 1                        ⌃⌥⌘A
    - Stash Right → Tab 2                        ⌃⌥⌘S
    - Stash Right → Tab 3                        ⌃⌥⌘D
    - Stash Top → Tab 1                          ⌃⌥⇧Q
    - Stash Top → Tab 2                          ⌃⌥⇧W
    - Stash Top → Tab 3                          ⌃⌥⇧E
    - Stash Bottom → Tab 1                       ⌃⌥⌘Q
    - Stash Bottom → Tab 2                       ⌃⌥⌘W
    - Stash Bottom → Tab 3                       ⌃⌥⌘E
    - Unstash Left → Tab 1                       [unbound]
    - Unstash Left → Tab 2                       [unbound]
    - Unstash Left → Tab 3                       [unbound]
    - Unstash Right → Tab 1                      [unbound]
    - Unstash Right → Tab 2                      [unbound]
    - Unstash Right → Tab 3                      [unbound]
    - Unstash Top → Tab 1                        [unbound]
    - Unstash Top → Tab 2                        [unbound]
    - Unstash Top → Tab 3                        [unbound]
    - Unstash Bottom → Tab 1                     [unbound]
    - Unstash Bottom → Tab 2                     [unbound]
    - Unstash Bottom → Tab 3                     [unbound]
    - Next Chain Stage                           ⌃⌥⇧↩
- ▸ Stash                                         (:253-278)
  - Stash Left                                   ⌃⌥A
  - Stash Right                                  ⌃⌥S
  - Stash Top                                    ⌃⌥T
  - Stash Bottom                                 ⌃⌥B
  --- separator ---                               (:258)
  - ▸ Stash Tabs                                 (:260-273)
    - Stash Left → Tab 1                         ⌃⌥⇧A
    - Unstash Left → Tab 1                       [unbound]
    - Stash Left → Tab 2                         ⌃⌥⇧S
    - Unstash Left → Tab 2                       [unbound]
    - Stash Left → Tab 3                         ⌃⌥⇧D
    - Unstash Left → Tab 3                       [unbound]
    - Stash Right → Tab 1                        ⌃⌥⌘A
    - Unstash Right → Tab 1                      [unbound]
    - Stash Right → Tab 2                        ⌃⌥⌘S
    - Unstash Right → Tab 2                      [unbound]
    - Stash Right → Tab 3                        ⌃⌥⌘D
    - Unstash Right → Tab 3                      [unbound]
    - Stash Top → Tab 1                          ⌃⌥⇧Q
    - Unstash Top → Tab 1                        [unbound]
    - Stash Top → Tab 2                          ⌃⌥⇧W
    - Unstash Top → Tab 2                        [unbound]
    - Stash Top → Tab 3                          ⌃⌥⇧E
    - Unstash Top → Tab 3                        [unbound]
    - Stash Bottom → Tab 1                       ⌃⌥⌘Q
    - Unstash Bottom → Tab 1                     [unbound]
    - Stash Bottom → Tab 2                       ⌃⌥⌘W
    - Unstash Bottom → Tab 2                     [unbound]
    - Stash Bottom → Tab 3                       ⌃⌥⌘E
    - Unstash Bottom → Tab 3                     [unbound]
  --- separator ---                               (:275)
  - Unstash All                                  ⌃⌥⇧H
- ▸ Window                                        (:280-288)
  - Minimize                                     [unbound]
  - Minimize Others                              [unbound]
  - Hide App                                     [unbound]
  - Unminimize All                               [unbound]
  - Cascade Windows                              [unbound]
  - Pin Window                                   [unbound]
  - Toggle Full Screen                           [unbound]
  - Next Chain Stage                             ⌃⌥⇧↩
- ▸ Layouts                                       (:290, :348-391)
  - Save Current Layout…                         (:352)
  - Save as Auto-Restore Layout…                 (:358)
  - --- separator --- (only when layouts exist)  (:365)
  - Apply “<name>” (<n> windows)                 (:367; one per layout, creation order)
  - --- separator --- (only when layouts exist)  (:374)
  - ▸ Delete Layout                              (:375-386)
    - <name>                                     (:378; one per layout, deletes immediately)
- Todo List                                       (:292-296)
--- separator ---                                 (:298)
- Settings…                                      ⌘,   (:300-304)
- Check Accessibility Permission…                (:306-310)
- About Ngotak                                   (:312-316)
- Relaunch Ngotak                                (:318-322)
--- separator ---                                 (:324)
- Quit Ngotak                                    ⌘Q   (:326-330)
```

### Group / shortcut summary

| Group | Entries | Actionable leaves | Leaves showing a default shortcut |
|---|---:|---:|---:|
| Quick list | 10 | 10 | 10 |
| All Actions | 140 | 126 | 49 |
| Stash | 33 | 29 | 17 |
| Window | 9 | 8 | 1 |
| Layouts (0 saved) | 3 | 2 | 0 |
| Todo + footer | 6 | 6 | 0 |
| Top-level separators | 3 | 0 | 0 |
| **Total** | **204** | **181** | **77** |

| All Actions category | Leaves | Default-bound |
|---|---:|---:|
| Halves | 4 | 4 |
| Corners | 4 | 4 |
| Size & Position | 10 | 5 |
| Thirds | 14 | 5 |
| Fourths | 4 | 4 |
| Sixths | 6 | 0 |
| Eighths | 8 | 0 |
| Ninths | 9 | 0 |
| Fifths | 5 | 0 |
| Displays | 4 | 2 |
| Spaces | 14 | 0 |
| Adjust | 8 | 7 |
| Window | 36 | 18 |
| **Total** | **126** | **49** |

Unique shortcut coverage: **49 / 126 actions (38.9%)**; **77 / 181 displayed action leaves (42.5%)** show shortcut text, and **104 leaves show nothing**.

## NAMING

- **Case and spelling are consistent.** Every title is Title Case and uses US spelling. "Maximize"/"Almost Maximize"/"Maximize Height"/"Maximize Width" (`Models.swift:169-172`), "Center"/"Center Half"/"Center Prominently" (`:173-176`). No "Maximise", "Centre", "Minimise", "Behaviour" anywhere in `Sources/` (grep: no matches). This part is fine.
- **Ellipsis usage is inconsistent with the dialog rule.** Four items correctly use `…`: "Settings…" (`AppDelegate.swift:300`), "Check Accessibility Permission…" (`:306`), "Save Current Layout…" (`:352`), "Save as Auto-Restore Layout…" (`:358`). "Delete Layout" has no ellipsis (`:375`) yet deletes immediately with no confirmation (`:431-435`, `Layouts.swift:266-269`). "Relaunch Ngotak" has no ellipsis (`:318`) yet quits and relaunches immediately (`:463-468`). "About Ngotak" (`:312`) opens a dialog with no ellipsis, which is acceptable for About per HIG. "Apply “name”" (`:367`) applies immediately, so no ellipsis is correct.
- **Phrasing is not verb-first.** The quick list is mostly noun targets ("Left Half", "Top Left", `Models.swift:161-168`) with two verbs ("Maximize", "Center", `:169`, `:173`). "Adjust" mixes verbs ("Move Left", "Restore", `:231`, `:235`) and adjectives ("Larger", "Smaller", `:229-230`). "Displays"/"Spaces" use bare nouns ("Next Display", "Next Space", `:225`, `:273`) while the move variants use verbs ("Move to Next Display", "Move Window to Next Space", `:227`, `:275`). "Reasonable Size" (`:177`) is subjective. "Next Chain Stage" (`:272`) is internal jargon.
- **Two commands are behaviorally identical.** "Center" (`Models.swift:173`) and "Move to Center" (`:178`) both hit the same switch arm: `case .center, .moveToCenter: return centered(current, in: visible)` (`WindowManager.swift:732`). This is duplicate menu noise and a naming trap.
- **"Stash Left → Tab 1" does not always stash.** The action is implemented as `toggleStashTab` (`WindowManager.swift:332-343`), so the item can unstash a tab while labeled "Stash". A separate "Unstash Left → Tab 1" also exists (`Models.swift:248`, `:260`). The labels promise one-way behavior the action does not have.
- **"Unminimize All" is nonstandard.** macOS vocabulary is "Restore"/"Bring All to Front"/"Show All"; "Unminimize" is not a system term (`Models.swift:240`). "Toggle Full Screen" (`:236`) is developer-speak; macOS menus use "Enter Full Screen"/"Exit Full Screen" dynamically. "Minimize Others" (`:238`) is understandable but not an Apple term.
- **"Check Accessibility Permission…" is vague.** It does not just check; when denied it opens an alert and the system prompt, and when granted it shows a modal (`AppDelegate.swift:470-480`). "Accessibility Permission…" or "Open Accessibility Settings…" would be clearer.
- **Duplicate top-level names.** "Window" is both a top-level submenu (`AppDelegate.swift:280-288`, 8 items) and an `All Actions` category (`:241-249`, 36 items). "Stash" is a top-level submenu (`:253`) and a subset of `All Actions > Window`. "All Actions" includes the quick actions, so it is not "all except quick"; it is all 126 actions, with 47 duplicated elsewhere.
- **Two similar-but-different layout systems.** The menu's "Layouts" (`AppDelegate.swift:290`, `:348-391`) uses `LayoutStore`/`layouts.json` (`Layouts.swift:140-143`), while Settings has "Workspace Profiles" (`SettingsWindowController.swift:727-793`) backed by `WorkspaceManager`/`workspaces.json` (`WorkspaceManager.swift:39-60`). The commands "Save Current Layout…" (`AppDelegate.swift:352`) and "Save Current Workspace…" (`SettingsWindowController.swift:753`) sound interchangeable but are not. The 04 audit already notes profiles are Settings-only (`04-workspace-profiles.md:14`).
- **Internal prefix leaks into the UI.** Auto-restore layouts are stored with a `"[Auto] "` name prefix (`AppDelegate.swift:422`, matched at `Layouts.swift:292`), and the menu renders it verbatim: `Apply “[Auto] My Layout” (3 windows)` (`AppDelegate.swift:367`).
- **Generated label is sentence case among Title Case commands.** `Apply “name” (N windows)` (`AppDelegate.swift:367`) is acceptable for a generated label, but it is the only sentence-case item in the menu. The curly quotes are also unique to this label.
- **No localization.** All titles are hardcoded English strings; there are no `NSLocalizedString`/`.strings` usages in `Sources/` (grep: no matches). Not a defect for a 1.3 utility, but worth noting if localization is planned.
- **Arrow glyph in titles.** "Stash Left → Tab 1" (`Models.swift:248-271`) reads as "to" and is inconsistent with the hyphenated style used elsewhere ("Auto-Restore", "Three Fourths"). It also makes the 24-item Stash Tabs list visually noisy.

## SHORTCUT DISPLAY

- **Shortcuts are pasted into the title, not put in the native shortcut column.** `menuItem(for:)` appends four literal spaces plus `shortcut.displayString` to `action.title` (`AppDelegate.swift:336-339`) and creates the item with `keyEquivalent: ""` (`:340-342`). Therefore:
  - They are **left-aligned after a variable-width title**, not right-aligned in the key-equivalent column. Shortcuts start at a different x-position on every row and their right edges are ragged. The four spaces are the only padding; there is no tab stop or fixed column.
  - They are **not dimmed** and not rendered in the smaller monospaced key-equivalent style; they look like part of the command name.
  - They are **read as part of the title by VoiceOver**, e.g. "Left Half control option left arrow", instead of being announced as a shortcut.
  - They **cannot be activated as menu key equivalents**. Pressing the displayed combo does not trigger the menu item; the separate Carbon global hotkey does. When the menu is open, the global hotkey still fires (`HotKeyManager.swift:41-46`, `:94-99`).
- **Unbound actions show nothing at all.** The suffix is only appended when `store.shortcut(for:)` is non-nil (`AppDelegate.swift:337-339`). There is no dash, "Unassigned", or placeholder, so a row with no shortcut is indistinguishable from a row whose shortcut is simply not displayed. 77 of 126 unique actions (61%) are unbound by default (`Models.swift:344-399`; the 49 `return Self.make` arms). Notable unbound groups: all Spaces (14), all Sixths/Eighths/Ninths/Fifths (28), 9 of 14 Thirds, 12 specific Unstash Tab actions, and the entire top-level Window menu except "Next Chain Stage".
- **Two different shortcut visual systems in one menu.** "Settings…" (`AppDelegate.swift:300-302`) and "Quit Ngotak" (`:326-329`) use native `keyEquivalent` (`","` and `"q"`, default Command mask), so AppKit renders them right-aligned as `⌘,` / `⌘Q` in the standard dimmed column. The other 181 action leaves use inline title text. The result is one menu with two alignment rules and two font styles.
- **Mouse-button bindings are shown as if they were keyboard shortcuts.** `Shortcut.displayString` renders them as `⌃⌥Mouse 1` etc. (`Models.swift:477-493`), and the menu includes that text (`AppDelegate.swift:337-339`). But `HotKeyManager.register` explicitly skips mouse-button shortcuts (`HotKeyManager.swift:22-23`); they only work if `MouseTriggerManager` is enabled and configured. The menu implies a keyboard shortcut that does not exist.
- **No indication of registration failure.** `HotKeyManager.register` prints failures to stdout only (`HotKeyManager.swift:47-52`, `:54`) and the menu still shows the shortcut text as if it were live. A shortcut taken by another app, the system, or a secure-input field looks identical to a working one. This is especially relevant because the defaults deliberately mirror Rectangle (`Models.swift:343`).
- **No indication of duplicate ownership.** `ConfigStore.setShortcut` silently removes the same combo from every other action (`Models.swift:996-1002`) and `HotKeyManager` silently keeps the first combo it sees (`HotKeyManager.swift:30-36`). A hand-edited/imported config can show the same shortcut on two menu rows; the menu has no duplicate marker.
- **Modifier order is standard.** `displayString` emits `⌃⌥⇧⌘` in that order (`Models.swift:495-500`), matching Apple's convention. Key labels come from `KeyLabel` (`Models.swift:1058-1077`) and use `↩`, `⌫`, arrows, `Space`, `F1`–`F12`; these are conventional enough.
- **Long titles push the shortcut far right.** The menu width is driven by the longest title; e.g. "Move Window to Previous Space" (34 chars) would put its shortcut far from "Center". Since there is no column, the eye cannot scan shortcuts vertically. No truncation or tooltip is applied.
- **Shortcut text changes the menu item width when a shortcut is added/removed**, because the title itself changes. The menu is rebuilt on config change (`AppDelegate.swift:47-52`), so the width jump is immediate and visible.

## GROUPING

- **The menu is long, but the top level is not the main problem.** 23 top-level entries is manageable; the problem is the 3-level `All Actions` tree with 140 entries, and the 36-item `Window` category inside it (`Models.swift:320-330`, rendered at `AppDelegate.swift:241-249`). 36 rows is taller than many laptop screens and will scroll (UNVERIFIED exact height).
- **47 of 181 action leaves are duplicates.** The quick 10, the 29 Stash leaves, and the 8 Window leaves all reappear under `All Actions`:
  - Quick 10 → `All Actions > Halves/Corners/Size & Position`.
  - Stash 29 → `All Actions > Window`.
  - Window 8 → `All Actions > Window/Adjust`.
  Only 134 unique commands are displayed 181 times (35% duplication). This makes the menu feel bigger than it is and creates two places to maintain/learn.
- **Category order is wrong for the fraction families.** `ActionCategory.allCases` order is Halves, Corners, Size & Position, Thirds, Fourths, Sixths, Eighths, Ninths, **Fifths**, Displays, Spaces, Adjust, Window (`Models.swift:402-415`). Fifths appears after Ninths instead of between Fourths and Sixths. The `Window` category, arguably the most-used management group, is last.
- **The most-used actions are underrepresented in the quick list.** The quick list is the 8 halves/corners + Maximize + Center (`AppDelegate.swift:231-233`). It omits:
  - **Restore** (`⌃⌥⌫`, `Models.swift:369`) — the universal undo for a snap; buried in `All Actions > Adjust`.
  - **Next Display / Previous Display** (`⌃⌥⌘←/→`, `:370-371`) — common multi-monitor actions; buried in `All Actions > Displays`.
  - **Almost Maximize** (`⌃⌥M`, `:355`) — a Rectangle staple; buried in `All Actions > Size & Position`.
  - **Center Half** (`⌃⌥D`, `:358`) — common; buried.
  These five (including both display directions) deserve promotion more than a 10th grid variant.
- **The top-level Window submenu has almost no shortcut coverage.** 7 of its 8 items are unbound by default: Minimize, Minimize Others, Hide App, Unminimize All, Cascade Windows, Pin Window, Toggle Full Screen (`Models.swift:344-399`; only `chainNext` is bound). A whole top-level submenu shows no shortcut hints, which makes it look less capable than it is.
- **The Stash Tabs list is the noisiest submenu.** 24 rows are interleaved stash/unstash per tab (`AppDelegate.swift:262-271`). Half are unbound specific "Unstash … Tab N" actions; the corresponding "Stash … Tab N" action already toggles (`WindowManager.swift:332-343`). The interleaving makes it hard to find "Stash Top → Tab 2" among 24 rows. Group by side, or show 12 toggles with state.
- **Spaces and low-frequency grids are noise at the leaf level.** Spaces contributes 14 rows, all unbound (`Models.swift:273-286`, `:397`). Sixths/Eighths/Ninths/Fifths contribute 28 rows, all unbound (`:197-224`, `:397`). Keeping them nested is defensible, but they inflate the All Actions tree to 140 entries and make the common actions harder to reach.
- **"Move to Center" is pure duplicate noise.** It is behaviorally identical to "Center" (`WindowManager.swift:732`) and unbound (`Models.swift:397`). Remove one.
- **"Relaunch Ngotak" and "Check Accessibility Permission…" are top-level noise.** Both are rare, maintenance-only commands, yet they sit at the same level as Settings and About (`AppDelegate.swift:306-322`). "Relaunch" is also destructive/unconfirmed (`:463-468`). "Check Accessibility" duplicates a state that should be shown, not checked on demand.
- **"Todo List" is grouped with window actions.** There is no separator between Window, Layouts, and Todo (`AppDelegate.swift:288-296`); the first separator after the action block is at `:298`. So a task manager and saved-layout commands visually belong to the window-action block.
- **No separators inside All Actions.** The 13 category submenus are a flat list of submenu parents; that is fine, but there is no grouping of "geometry" vs "management" vs "system/Spaces".
- **Layouts list is creation-order, not recency.** `LayoutStore.layouts.append(layout)` (`Layouts.swift:261`) and load order determine the menu order (`AppDelegate.swift:366`). There is no "recent", no "last applied" checkmark, and no sort. With many layouts, the menu becomes a long, unsorted list.
- **Layouts are listed twice.** Each layout appears once under "Apply …" and once under "Delete Layout" (`AppDelegate.swift:366-386`), so `n` layouts add `2n` rows. Deletion is immediate and unconfirmed (`:431-435`).
- **`All Actions` is 3 levels deep.** Top level → category → leaf. That is acceptable for 126 commands, but the 36-item Window category and 24-item Stash Tabs category are the outliers that need splitting.

## ICON

- **Symbol:** `rectangle.split.2x1` (`AppDelegate.swift:218`), an SF Symbol showing a rectangle split into two vertical panes. It is generic and easily confused with editor/split-view icons; it does not communicate "window snapping" or the Ngotak brand. Accessibility description is `"Ngotak"` (`:219`); tooltip is `"Ngotak — window snapping"` (`:223`), which is good.
- **Size clamping is consistent but measured in the wrong unit.** The value is clamped to `10...28` in three places: `applyStatusItem` (`AppDelegate.swift:216`), config decode (`Models.swift:915`), and the Settings slider (`SettingsWindowController.swift:1303-1304`). It is passed as `NSImage.SymbolConfiguration(pointSize: size, weight: .regular)` (`AppDelegate.swift:217`), i.e. **points**, but the Settings label says `"%.0f px"` (`SettingsWindowController.swift:1306`) — it is not pixels. Also, the status item is created with `NSStatusItem.squareLength` (`AppDelegate.swift:213`), a fixed system width/height; a 28 pt symbol will be scaled down to the status bar height, so the upper half of the slider range is likely ineffective (UNVERIFIED without a visual check). The slider promises a size the menu bar cannot show.
- **Template vs accent is likely broken for the accent style.** Default is `.template` (`Models.swift:765`), which is correct: `button.image?.isTemplate = config.menuBarIconStyle == .template` (`AppDelegate.swift:221`) and `contentTintColor = nil` for template, so the system tints it for light/dark menu bars. For `.accent`, the code sets `isTemplate = false` **and** `contentTintColor = .controlAccentColor` (`:221-222`). SF Symbol images are template by default; once `isTemplate` is false, `NSButton.contentTintColor` (documented as tinting the button's *template* image) is unlikely to apply, so the accent style may render as an untinted black symbol — nearly invisible on a dark menu bar. **UNVERIFIED** without running, but the correct pattern is normally `isTemplate = true` + `contentTintColor = .controlAccentColor`.
- **No health/state badge.** The icon is the same whether Accessibility is granted, revoked, snapping is paused (no pause exists), or a layout is auto-restoring. The only feedback for revoked permission is an alert on app activation (`AppDelegate.swift:100-108`, `:120-135`), not the icon. There is no red/orange dot or alternate symbol.
- **No alternate/dark-mode asset and no brand mark.** Only the one SF Symbol is used (`AppDelegate.swift:218`). No custom template PDF/asset, no badge, no "N" mark.
- **Hidden-icon mode removes the only visible entry point.** `hideMenuBarIcon` calls `NSStatusBar.system.removeStatusItem` and nils the item (`AppDelegate.swift:205-211`). The app is `LSUIElement` (`Info.plist:29-30`) and sets `.accessory` activation (`AppDelegate.swift:18`; `main.swift:57-60`), so there is **no Dock icon and no app menu**. When the icon is hidden, there is:
  - no menu,
  - no Dock icon,
  - no global hotkey to reopen Settings or re-show the icon (none registered; `registerHotKeys` only registers `WindowAction` shortcuts, `AppDelegate.swift:188-194`),
  - no URL scheme (`Info.plist` has no `CFBundleURLTypes`),
  - no status-bar warning.
  The only recovery paths are: relaunch the app from Finder/Spotlight (which opens Settings unless `--background`, `AppDelegate.swift:83-88`, `:91-94`), edit `config.json`, or rely on the Settings hint (`SettingsWindowController.swift:1282-1283`). The hint says "relaunch it from Finder (or open Settings from System Settings)"; macOS has no app-settings pane for Ngotak, so the "System Settings" half is misleading.
- **Hidden-icon recovery has a race.** A second launch hits the single-instance guard (`AppDelegate.swift:22-28`): it calls `other.activate()` and terminates. `activate()` on an accessory app with no windows may do nothing visible. A Finder double-click normally sends a reopen Apple Event to the existing instance, which `applicationShouldHandleReopen` turns into `openSettings()` (`:91-94`), but if LaunchServices starts a new process instead, the user may see nothing. **UNVERIFIED**; a deterministic notification/URL scheme would remove the doubt.
- **Login launches are intentionally silent.** `LaunchAtLogin` writes `--background` into the LaunchAgent (`LaunchAtLogin.swift:31-36`), and `applicationDidFinishLaunching` skips the Settings window when that flag is present (`AppDelegate.swift:83-88`). So a hidden icon plus login start gives the user no visible sign the app is running.
- **Status item behavior is plain.** No `statusItem.autosaveName`, no alternate/right-click menu, no double-click action, no `button.sendAction`. Left-click opens the menu (default), which is fine, but there is no second affordance.

## MISSING AFFORDANCES

- **No recent layouts.** The Layouts submenu is creation-order (`Layouts.swift:261`, `AppDelegate.swift:366`); no "Recent", no "Last applied" checkmark, no keyboard shortcut for any layout. `LayoutStore.cycleLayoutNext()` exists but has **no caller** (`Layouts.swift:328-347`), so even cycling is unreachable from the menu. There is no rename/reorder UI for LayoutStore layouts anywhere; the only management is Save, Apply, Delete in this menu.
- **No workspace-profile shortcuts and no profiles in the menu.** `WorkspaceManager` has built-in profiles ("Coding", "Research", "Productivity", "Meeting", "Custom") and full apply/rename/duplicate/delete support (`WorkspaceManager.swift:39-60`, `:68-77`, `:116-119`; `WorkspaceProfile.swift:126-153`), but the status menu never references it (`AppDelegate.swift:228-333`). Profiles are Settings-only (`SettingsWindowController.swift:727-793`; also `04-workspace-profiles.md:14`). There is no shortcut model for profiles; `Shortcut` is tied to `WindowAction` only (`Models.swift:424-435`, `:980-1007`).
- **No permission status.** "Check Accessibility Permission…" is a static command (`AppDelegate.swift:306-310`); it does not show granted/denied, has no checkmark, and is never disabled. When untrusted, every window action remains enabled but `WindowManager.perform` just beeps (`WindowManager.swift:258-263`), so the menu looks functional while doing nothing. The app also prompts at launch (`AppDelegate.swift:78`) even on `--background` login launches, because the prompt is before the background check (`:83`). There is no status-bar warning badge.
- **Version is in About, but incomplete.** `showAbout` displays `Ngotak <CFBundleShortVersionString>` (`AppDelegate.swift:484`; `Info.plist:21-24` says `1.3.0`). The fallback string is `"1.3"` (`AppDelegate.swift:484`), inconsistent with `1.3.0`. It shows **no build number** (`CFBundleVersion` is `2`, `Info.plist:23-24`), **no copyright** (the plist has `NSHumanReadableCopyright`, `Info.plist:33-34`, unused), **no website/license/help links**, and **no update check**. There is no updater in 1.3 by design (`docs/UPDATE_SYSTEM.md:3-5`), so "Check for Updates" should not be added until one exists.
- **No launch-at-login toggle in the menu.** It exists only in Settings (`Config.launchAtLogin`, `Models.swift:660`; reconciled at `AppDelegate.swift:30`). A menu-bar-only app commonly exposes this.
- **No pause/disable switch.** There is no "Pause snapping" or "Disable until relaunch" item. Users must quit or unbind shortcuts.
- **No undo / restore-last.** "Restore" (`Models.swift:235`) restores the saved frame, but there is no "Undo last snap" or "Restore all windows". `restore` is buried in `All Actions > Adjust`.
- **No dynamic state or validation.** There is no `validateMenuItem`/`NSMenuItem.state` use in `AppDelegate` (grep: no matches). Consequences:
  - "Pin Window" never shows a checkmark, although `isPinned` exists (`WindowManager.swift:1123-1134`).
  - "Unstash All" is always enabled, although `hasStashedWindows`/`stashedCount` exist (`WindowManager.swift:253-254`).
  - "Next Chain Stage" is always enabled, but beeps when no chain is staged (`WindowManager.swift:325-330`).
  - "Minimize Others"/"Hide App"/"Cascade" are enabled even with no focused window; they beep (`WindowManager.swift:264-268`).
  - Stash tabs show no occupied/empty state.
- **No feedback for layout save/apply/delete.** `saveLayout` ignores a `nil` return (no windows captured) (`AppDelegate.swift:409-415`, `Layouts.swift:219-221`); `applyLayout` applies silently and `WindowManager.apply(layout)` skips missing apps/windows with only `print` (`WindowManager.swift:1229-1265`); delete is immediate (`AppDelegate.swift:431-435`). The Workspace Profiles path shows a restore report (`SettingsWindowController.swift:2140-2151`); Layouts does not.
- **No "no layouts" empty state.** With zero layouts, the Layouts submenu is just the two save commands (`AppDelegate.swift:348-362`); it does not say "No saved layouts".
- **No delete confirmation for layouts.** `deleteLayout` removes and persists immediately (`AppDelegate.swift:431-435`, `Layouts.swift:266-269`). This is destructive and easy to hit from a submenu.
- **No help/legend for jargon.** "Chain", "Stash", "Auto-Restore", "Reasonable Size", and the arrow syntax have no explanation in the menu. There is no "Help" or "Quick Start" item.
- **No "Show menu bar icon" recovery command** (impossible when hidden, but there is also no hotkey/URL scheme to reopen Settings).
- **No keyboard shortcut for Settings or the menu itself.** Only the menu's `⌘,` key equivalent exists, and it is not app-global (see below).
- **No display of active layout/profile.** Applying a layout gives no checkmark or title change, so the user cannot tell which layout is current.
- **No app-level "About" / "Quit" main menu.** For an accessory app this is acceptable, but it means the standard `⌘,`/`⌘Q` conventions are not available outside the open status menu (see Keyboard access).

## KEYBOARD ACCESS

- **Only two menu items have key equivalents:** "Settings…" (`keyEquivalent: ","`, `AppDelegate.swift:300-302`) and "Quit Ngotak" (`keyEquivalent: "q"`, `:326-329`). No modifier mask is set, so both default to Command (`⌘,` / `⌘Q`). The other 181 action leaves use `keyEquivalent: ""` (`:340-342`) and rely on separate Carbon global hotkeys.
- **Those two key equivalents are not app-global.** No `NSApp.mainMenu` is installed anywhere (grep: no matches), the app is `.accessory`/`LSUIElement` (`AppDelegate.swift:18`, `main.swift:57-60`, `Info.plist:29-30`), and the menu is attached only to the status item (`AppDelegate.swift:332`). A status menu's key equivalents are handled only while that menu is open (UNVERIFIED, but consistent with AppKit behavior). So `⌘,` will not open Settings while the Settings window is key, and `⌘Q` will not quit Ngotak while another app is frontmost. The menu displays them as if they were standard app shortcuts.
- **Keyboard-only access to the menu is the system path.** The user must use `⌃F8` (or the equivalent) to focus the menu bar, then arrow through 204 entries. There is no in-app "open menu" hotkey. The 49 default global hotkeys are the only fast keyboard path to actions (`Models.swift:344-399`), and they do not cover Settings, Layouts, profiles, Todo, or the menu itself.
- **No conflict with default global hotkeys.** All defaults are `⌃⌥`-prefixed (`Models.swift:334-341`, `:344-399`), while the two menu key equivalents are `⌘`-prefixed. No overlap by default.
- **Users can create conflicts.** `ConfigStore.setShortcut` accepts any combo with any of ⌃⌥⌘⇧ (`Models.swift:456-460`, `:989-1007`); there is no reserved list for `⌘Q`, `⌘,`, `⌘W`, `⌘H`, `⌘M`, `⌘Space`, Mission Control `⌃↑/↓`, etc. `ShortcutRecorderView` only checks `hasRequiredModifier || isFunctionKey || allowAnyShortcut` (`SettingsWindowController.swift:76-95`). So a user can bind `⌘Q` to "Left Half"; `HotKeyManager` registers it as a Carbon global hotkey and steals Quit system-wide. The menu would then show `⌘Q` next to Quit and next to Left Half.
- **Default hotkeys collide with Rectangle/Rectangle Pro/Magnet.** The code explicitly models the defaults on Rectangle (`Models.swift:343`). If another `⌃⌥` window manager is running, Carbon registration can fail; `HotKeyManager` only prints the failure (`HotKeyManager.swift:47-52`) and the menu still shows the shortcut as active. There is no conflict warning in the menu or Settings.
- **Duplicate combos are silent.** `HotKeyManager` keeps the first combo and skips later ones with a `print` (`HotKeyManager.swift:30-36`); `setShortcut` silently removes the combo from other Ngotak actions (`Models.swift:996-1002`). A config import can therefore display two rows with the same shortcut, one of which does nothing.
- **`--shortcut-collisions` is CLI-only and only checks defaults.** `Diagnostics.runShortcutCollisions()` compares default shortcuts among themselves (`Diagnostics.swift:95-108`; invoked from `main.swift:22-25`). It does not check macOS/system shortcuts, other apps, or user-configured combos, and it is not reachable from the menu.
- **Mouse-button "shortcuts" are not keyboard-accessible.** They are displayed in the menu (`Models.swift:477-493`) but skipped by `HotKeyManager` (`:22-23`); they only work through `MouseTriggerManager` when enabled. A keyboard user sees a shortcut that does nothing.
- **Secure input is not accounted for.** Carbon hotkeys generally do not fire while a secure input field (password prompt) is focused; the menu would still show them as active. UNVERIFIED for this build, but it is the standard Carbon limitation.
- **Menu items are always enabled**, so keyboard navigation can land on items that only beep (no focused window, untrusted AX, empty chain, empty stash). There is no `validateMenuItem` to disable them and no explanation. This makes keyboard traversal of 181 leaves noisier than necessary.

## RECOMMENDED FIXES

Ordered by impact-to-effort. The first group fixes correctness/traps; the second reduces menu size and improves scanning; the third is polish.

### P0 — correctness / traps

1. **Fix the accent icon.** Keep `isTemplate = true` for both styles and tint the template with `contentTintColor = .controlAccentColor` for `.accent`; do not set `isTemplate = false` (`AppDelegate.swift:221-222`). Verify in dark and light menu bars. If accent cannot be tinted reliably, drop the style rather than ship an invisible icon.
2. **Make hidden-icon mode recoverable.** Add a deterministic way back: a `ngotak://settings` URL scheme (`Info.plist` `CFBundleURLTypes`) and/or a global hotkey for Settings, and make the second-instance branch (`AppDelegate.swift:22-28`) notify the existing instance to open Settings instead of calling `activate()` on an accessory app. Confirm before hiding the icon, and correct the Settings hint (`SettingsWindowController.swift:1282-1283`) — remove the "open Settings from System Settings" claim.
3. **Add a reserved-combo guard.** In `ConfigStore.setShortcut` (`Models.swift:989-1007`) and `ShortcutRecorderView` (`SettingsWindowController.swift:76-95`), reject/confirm system and app-reserved combos (`⌘Q`, `⌘,`, `⌘W`, `⌘H`, `⌘M`, `⌘Space`, `⌃↑/↓`, etc.). Do not silently steal a combo from another action; show which action lost it.
4. **Surface hotkey registration failures.** Have `HotKeyManager.register` return the failed actions (`HotKeyManager.swift:47-52`) and mark those menu rows (e.g. "⚠︎ not registered") or show a one-time alert. A shortcut that looks active but is not is worse than no shortcut.
5. **Stop invalid menu items from being enabled.** Implement `validateMenuItem` in `AppDelegate` and disable:
   - all window actions when `!AXIsProcessTrusted()` (or replace them with a single "Grant Accessibility…" item),
   - "Unstash All" when `!hasStashedWindows` (`WindowManager.swift:253-254`),
   - "Next Chain Stage" when `lastStagedAction == nil` (`WindowManager.swift:325-330`),
   - "Pin Window" with a state checkmark (`WindowManager.swift:1123-1134`).
6. **Confirm layout deletion and give feedback.** Add an `NSAlert` confirmation to `deleteLayout` (`AppDelegate.swift:431-435`), and show a result alert for save/apply (including skipped apps/windows from `WindowManager.apply(layout)` at `WindowManager.swift:1229-1265`). Currently a save with no capturable windows silently does nothing (`Layouts.swift:219-221`, `AppDelegate.swift:409-415`).

### P1 — structure and scanning

7. **Remove the 47 duplicate leaves.** Pick one canonical location per command:
   - Either drop the top-level `Window` submenu and keep `All Actions > Window`, or keep `Window` and remove the Window category from `All Actions`.
   - Either drop the `Stash Tabs` submenu (the `Stash … Tab N` actions already toggle) or remove the 24 stash-tab items from `All Actions > Window`.
   This alone takes the menu from 204 to ~157 entries with no loss of commands.
8. **Split the 36-item Window category.** Use `Window` (minimize/hide/cascade/pin/full screen/chain), `Stash` (4 stash + Unstash All + 12 toggles), and keep Spaces separate. 36 rows is a scrolling submenu on most laptops.
9. **Order categories by fraction and usage.** Move Fifths between Fourths and Sixths, and move `Window` earlier (after Size & Position) (`Models.swift:402-415`, rendered at `AppDelegate.swift:241`). Optionally add counts to category titles ("Window (36)") so users know what they are opening.
10. **Promote the high-frequency commands to the quick list.** Add `Restore` (`⌃⌥⌫`), `Next Display`/`Previous Display` (`⌃⌥⌘←/→`), and `Almost Maximize` (`⌃⌥M`) (`Models.swift:355`, `:369-371`); consider `Center Half` (`⌃⌥D`, `:358`). Remove `Move to Center` entirely — it is identical to `Center` (`WindowManager.swift:732`).
11. **Align and dim the shortcut column.** Replace the four-space title suffix (`AppDelegate.swift:336-339`) with an `NSAttributedString` title that uses a right-aligned tab stop and `.secondaryLabelColor` for the shortcut, or a two-column `NSMenuItem.view`. Show `—` or "Unassigned" for unbound rows so the column is never ragged. Do not put mouse-button bindings in the keyboard column; show them in a tooltip or a separate "Mouse" column.
12. **Make Layouts usable.** Sort newest-first or add a "Recent Layouts" submenu (3 items), add a checkmark for the last applied layout, strip the `[Auto] ` prefix from the display name or render it as a badge (`AppDelegate.swift:367`, `:422`), and expose `cycleLayoutNext` (`Layouts.swift:328-347`) or delete it as dead code. Add a "No saved layouts" placeholder.
13. **Fix the naming.** Standardize on verb-first for commands, macOS terms for full screen, and honest toggle labels:
   - "Stash Left → Tab 1" → "Toggle Left Tab 1" (or "Stash/Unstash Left Tab 1"), since it toggles (`WindowManager.swift:332-343`).
   - "Unminimize All" → "Restore All Windows" or "Show All Windows".
   - "Toggle Full Screen" → dynamic "Enter Full Screen"/"Exit Full Screen" (`Models.swift:236`).
   - "Next Space"/"Previous Space" → "Switch to Next Space"/"Switch to Previous Space" (`:273-274`).
   - "Check Accessibility Permission…" → "Accessibility Permission…" or "Open Accessibility Settings…" (`AppDelegate.swift:306`).
   - Remove or rename "Move to Center" (`Models.swift:178`).
   - Use "Delete Layout…" once it confirms (`AppDelegate.swift:375`).
14. **Group the app commands separately.** Add a separator after the action block and before Layouts/Todo (`AppDelegate.swift:288-290`), and move "Relaunch Ngotak" (`:318`) into a small "Advanced" submenu or add a confirmation. Consider moving "Check Accessibility Permission…" into the status/permission area rather than the footer.
15. **Show permission status in place of the check command.** Replace the static item with a disabled "Accessibility: Granted" / "Accessibility: Required" row, plus a "Grant…" action when required (`AppDelegate.swift:306-310`, `:470-480`). Add a small warning badge to the status icon when untrusted (`:215-224`).

### P2 — polish

16. **Add workspace profiles to the menu** (a "Profiles" submenu with Apply items, or merge LayoutStore and WorkspaceManager). This removes the "Layouts vs Workspace Profiles" confusion and gives profiles a discoverable entry point (`SettingsWindowController.swift:727-793`, `WorkspaceManager.swift:39-60`).
17. **Complete About.** Show version + build (`CFBundleShortVersionString` + `CFBundleVersion`), the existing copyright (`Info.plist:33-34`), and a Help/Troubleshooting link if a stable URL exists. Do not add "Check for Updates" until an updater ships (`docs/UPDATE_SYSTEM.md:3-5`). Fix the `"1.3"` fallback to match `1.3.0` (`AppDelegate.swift:484`).
18. **Add a distinctive template icon.** A custom template PDF/asset or a less generic SF Symbol; keep the tooltip. Consider a permission/paused badge.
19. **Cap the icon size to the status bar.** Either clamp the slider to the real status bar height (~18–20 pt) or set `statusItem.length` to a variable width that matches the image. Label the control "pt", not "px" (`SettingsWindowController.swift:1306`).
20. **Add state to the menu.** Checkmarks/counts for Pin, Stash, active layout, and permission. Use `NSMenuItem.state` and `validateMenuItem`; the underlying state already exists (`WindowManager.swift:253-254`, `:1123-1134`).
21. **Add the missing toggles.** "Launch at Login" (mirror `Config.launchAtLogin`, `Models.swift:660`) and "Pause snapping" (a new runtime flag) are common menu-bar expectations. Do not add them as new persistence fields unless needed.
22. **Consider a minimal app main menu** with Settings…/Quit so `⌘,` and `⌘Q` work when the Settings window is key, even with `LSUIElement`. Alternatively, handle `performKeyEquivalent` in the Settings window. Today the two displayed key equivalents are not app-global (no `NSApp.mainMenu`; `AppDelegate.swift:300-302`, `:326-329`).
23. **Add a Help/legend item** explaining "Chain", "Stash", and the arrow notation, or add tooltips to the submenu parents. This is cheaper than renaming every command.
24. **Remove or hide the dead `cycleLayoutNext` path** if it is not going to be exposed (`Layouts.swift:328-347`); dead UI-adjacent code invites future confusion.

---

### Summary of the biggest risks

- **Hidden icon is a near one-way door**: no Dock icon, no menu, no hotkey/URL, and the second-instance path may not open Settings. (`AppDelegate.swift:22-28`, `:205-211`; `Info.plist:29-30`; `SettingsWindowController.swift:1282-1283`)
- **Accent icon likely renders untinted** because `isTemplate` is false before `contentTintColor` is applied. (`AppDelegate.swift:221-222`) — UNVERIFIED.
- **Shortcuts look like native menu shortcuts but are not**: they are inline title text, not aligned/dimmed, and some are not registered. (`AppDelegate.swift:336-342`; `HotKeyManager.swift:47-52`)
- **204 entries, 47 duplicates, and a 36-item submenu** make the menu much larger than its 134 unique commands. (`AppDelegate.swift:231-288`; `Models.swift:402-415`)
- **No permission state, no layout/profile recency, no dynamic enablement**; invalid actions beep silently. (`AppDelegate.swift:306-310`; `WindowManager.swift:258-268`; `Layouts.swift:328-347`)
