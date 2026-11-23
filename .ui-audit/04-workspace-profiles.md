# 04 — Workspace Profiles UI & Restore/Report Presentation

Read-only audit. Files read: `SettingsWindowController.swift`, `WorkspaceManager.swift`, `WorkspaceProfile.swift`, `WorkspaceSnapshot.swift`, plus `WorkspacePersistence.swift`, `WindowManager.captureWindows`, `AppDelegate` menu. No build/run performed; anything not provable from code is marked UNVERIFIED.

## LIST UI

- The pane is a single Settings tab labelled "Workspace" (`SettingsWindowController.swift:361`) containing one vertical scrolling stack (`:725-727`). There is **no NSTableView and no card list**.
- Profiles are listed **only in an `NSPopUpButton`**, fixed 280 pt wide (`SettingsWindowController.swift:734-740`). The popup is cleared and rebuilt from `WorkspaceManager.shared.profiles` on every refresh (`:2102-2106`). Insertion order = capture/import order; no sort, search, or grouping.
- Row content is **just the profile name** (`:2104`). No description (the model has no description field at all, `WorkspaceProfile.swift:82-98`), no display name, no window count, no preview thumbnail, no built-in badge. Long names truncate at 280 pt with no tooltip.
- The only detail for the selected profile is one line of text below the popup (`SettingsWindowController.swift:743-748`, populated at `:2110`): `"N windows · M apps · D displays"` from `WorkspaceProfile.previewSummary` (`WorkspaceProfile.swift:116-122`). No per-window list, no app names, no display names.
- Selection falls back to the first profile whenever the selected ID is nil/stale (`SettingsWindowController.swift:2089-2093`, `:2099-2101`), which can mask a "nothing selected" state.
- Apply/Rename/Duplicate/Delete are disabled when no profile is selected (`:2112-2113`). Save/Import/Export stay enabled.
- First launch seeds five starter profiles ("Coding", "Research", "Productivity", "Meeting", "Custom"), but only when `workspaces.json` does not exist (`WorkspaceManager.swift:59-62`, `WorkspaceProfile.swift:126-153`). They are visually indistinguishable from user profiles: `isBuiltIn` is never shown.
- Workspaces are reachable **only through this Settings tab**. The status-bar menu (`AppDelegate.swift:228-325`) has no workspace/profile entries; Settings is the sole entry point (`AppDelegate.swift:300-304`). There is no keyboard shortcut or menu action to apply a profile.

## ACTIONS

| Action | Trigger / UI | Confirmation | Feedback | Notes / citations |
|---|---|---|---|---|
| Save | Button "Save Current Workspace…" (`SettingsWindowController.swift:753-756`); modal `NSAlert` with name field prefilled "Workspace N+1" (`:2122-2138`) | No (create, not destructive); name dialog is the only step | Success: silent, selection moves to new profile (`:2136-2137`). Failure: alert "No windows were available to capture. Make sure Ngotak has Accessibility permission." (`:2132-2135`) | Name silently uniquified to "Name 2" (`WorkspaceManager.swift:73`, `:218-225`); user is not told. No pre-save window count or exclusion choice. Captures all accessible non-minimized, non-fullscreen regular-app windows (`WindowManager.swift:1155-1186`). |
| Apply | Button "Apply" (`SettingsWindowController.swift:757-760`) | No | Always a modal alert with the restore report (`:2140-2144`, `:2146-2151`), even on full success | Synchronous on the main thread; no progress indicator, possible UI stall with many windows (UNVERIFIED perf). No undo. No shortcut/menu. |
| Rename | Button "Rename…" (`:767`); alert with text field (`:2153-2165`) | Modal, but no collision check | None; popup refreshes (`:2164`) | `WorkspaceManager.rename` (`WorkspaceManager.swift:80-87`) does **not** call `uniqueName`, so two profiles can share a name and become ambiguous in the popup. Empty/whitespace name is silently ignored (`:82-83`) while the alert closes and shows no error. |
| Duplicate | Button "Duplicate" (`:768`); immediate (`:2167-2172`) | No | None | Copy named "Name Copy", uniquified (`WorkspaceManager.swift:89-101`); `isBuiltIn` reset to false (`:97`); selection moves to the copy (`:2170`). |
| Delete | Button "Delete" (`:769`); confirm alert (`:2174-2185`) | Yes: "Delete “name”? This cannot be undone." (`:2176-2180`) | Popup refresh (`:2184`) | **Default button is Delete** (added first, `:2179`), so Return destroys the profile; alert is not `.warning`, no destructive styling. Built-in starter profiles can be deleted and never return (seeding requires missing file, `WorkspaceManager.swift:59-62`). Persistence failure is silent (`:103-106`, `:208-216`). |
| Import | Button "Import…" (`:781`); `NSOpenPanel`, `.json`, single file (`:2187-2199`) | None | Alert "Imported N profiles." (`:2195`) or "Import failed: …" (`:2197`) | Merge-only, never overwrites: colliding IDs get a new UUID and all names are uniquified (`WorkspaceManager.swift:186-195`). No pre-import count/preview. Repeated imports create duplicates. Imported profile is not selected afterward (`:2099-2109`). |
| Export | Button "Export…" (`:783`); `NSSavePanel`, default `Ngotak-workspaces.json` (`:2201-2211`) | Standard NSSavePanel overwrite prompt (not customized) — UNVERIFIED by run | **No success feedback**; only failure alert (`:2208-2210`) | Exports all profiles plus the `launchMissingApps` preference (`WorkspaceManager.swift:200-204`). No per-profile export. |
| Launch missing apps | Checkbox "Launch missing applications when applying a profile" (`:789-793`) → `:2213-2215` | n/a | None; takes effect on the next Apply | Off by default. Report lists launched apps and says "apply again once their windows appear" (`WorkspaceManager.swift:32-34`), but nothing offers that retry. |
| Apply from Intelligence | Suggestion panel Apply (`AppDelegate.swift:179-183`) | Click required | **Report discarded** (`_ = WorkspaceManager.shared.apply`) | Failures/partial restores are invisible on this path. |

## EMPTY & ERROR STATES

### Zero profiles
- Popup is empty with no placeholder; the summary label is blank (`SettingsWindowController.swift:2110`); Apply/Rename/Duplicate/Delete are disabled (`:2112-2113`).
- The empty-state label exists but is placed at the **bottom** of the pane, after Import/Export and the launch checkbox (`:795-800`), and is hidden whenever any profile exists (`:2111`). No CTA button inside it.
- Its copy is misleading: "No profiles yet. Save the current workspace to create one; the starter profiles appear on first launch." (`:796`). Starters are seeded only when the file is absent (`WorkspaceManager.swift:59-62`), so after deleting all profiles they never reappear.
- Export with zero profiles is still allowed and writes an empty profile list (`:2201-2211`).
- The seeded "Custom" starter is an **empty profile** (`WorkspaceProfile.swift:152`). It shows "Empty — save a workspace first." (`:116-122`) but Apply stays enabled; applying it produces a modal "Restored 0 windows." (`WorkspaceManager.swift:18-19`, `SettingsWindowController.swift:2140-2144`).

### Missing app / missing display / partial restore
- The report model is `WorkspaceRestoreReport` (`WorkspaceManager.swift:5-37`); it counts applied, unavailable apps, missing windows, unavailable displays, failed windows, launched apps. `isComplete` (`:13-16`) is **never used by the UI** (only by `Tests/NgotakTests/WorkspaceTests.swift:141`).
- Presentation is a single modal `NSAlert` titled generically "Workspace" with the summary as body text and one OK button (`SettingsWindowController.swift:2146-2151`). No inline status, no notification, no persistent history.
- It is **not actionable**: no "Launch missing apps", "Retry", "Open app", or "Copy details" button; no link to Accessibility settings (unlike the General tab, `:446-448`). The user must close the alert, toggle a checkbox, and press Apply again.
- Missing apps are rendered as **raw bundle IDs** (`WorkspaceManager.swift:21`, assigned at `:122`), while launched apps use display names (`:134`, `:227-231`) — inconsistent and technical.
- Missing display text says "used the main display" (`:26-28`), which is only true when the saved profile had a display key; otherwise there is no fallback count (`WorkspaceSnapshot.swift:155-166`).
- Minimized target windows are filtered out of availability (`WorkspaceManager.swift:242`), so they surface as unavailable app / missing window rather than being unminimized. Applying a profile never restores minimized windows.
- Fullscreen windows are counted as `failedWindows` (`WorkspaceManager.swift:145-148`) with no identification of which window/app failed.
- Save failure (`SettingsWindowController.swift:2132-2135`) and import/export failures (`:2196-2198`, `:2208-2210`) use the same informational alert; errors are not styled or separated from success.
- **Persistence failures are console-only** (`WorkspaceManager.swift:213-215`). Save/Rename/Duplicate/Delete can appear successful in the UI while nothing is written; `onChange` is not fired, so the UI keeps stale state.

## PREVIEW OPPORTUNITY

- There is **no visual layout preview** anywhere in the workspace pane. The only representation is the one-line count summary (`SettingsWindowController.swift:743-748`, `WorkspaceProfile.swift:116-122`).
- The data needed is already stored per window: normalized `x, y, width, height` (`WorkspaceProfile.swift:15-18`), plus `displayID`, `displayUUID`, `displayName`, `title`, `appName` (`:10-14`). Normalization is against each display's `visibleFrame` (`WindowManager.swift:1172-1182`), so drawing `x/y/width/height` inside a per-display canvas reproduces the arrangement.
- Denormalization already exists: `WorkspaceWindow.rect(in:)` (`WorkspaceProfile.swift:75-79`), including clamping.
- An existing pattern can be reused almost verbatim: `SnapAreaPreviewView` draws normalized rectangles, labels, selection and a menu-bar hint in a rounded canvas (`SettingsWindowController.swift:162-289`, rect mapping `:237-243`, labels `:206-215`). Group windows by `displayUUID ?? displayID` and draw one canvas per display.
- Preflight is possible with zero side effects: `WorkspaceRestorePlanner.plan` is pure (`WorkspaceSnapshot.swift:105-151`) and `WorkspaceAvailability.live()` reads current screens/windows (`:49-86`). The UI could mark missing apps/windows/displays **before** Apply instead of only reporting after (`WorkspaceManager.swift:117-124`).
- Display names are stored for real captures (`displayName`), but built-in profiles have none (`WorkspaceProfile.swift:136-152`), so preview labels need a "Main display" fallback.
- Window titles are stored (`WorkspaceProfile.swift:11`) but never shown; they could label preview rectangles and the missing-window report.

## IMPORT-EXPORT

### Import
- `NSOpenPanel`, `.json`, single selection, no prompt/message (`SettingsWindowController.swift:2188-2191`).
- **No overwrite confirmation because overwrite is impossible**: colliding IDs are replaced with new UUIDs and every imported name is uniquified (`WorkspaceManager.swift:186-195`). The user gets no choice to replace, and repeated imports silently accumulate copies.
- No pre-merge preview of profile count/names; only a post-hoc "Imported N profiles." alert (`:2195`).
- Bad-JSON handling is weak beyond outright parse failure:
  - Unparseable JSON throws and shows the generic "Import failed: <localizedDescription>" alert (`:2196-2198`).
  - Structurally valid but unrelated JSON silently succeeds: `WorkspaceFile` defaults missing/invalid `profiles` to `[]` (`WorkspacePersistence.swift:20-25`), so `{"foo":1}` yields "Imported 0 profiles." as a success.
  - The legacy bare-array fallback (`WorkspacePersistence.swift:79-85`) plus the lenient profile decoder (`WorkspaceProfile.swift:100-110`) means `[{}]` imports one empty profile named "Workspace".
  - Empty bundle IDs are accepted (`WorkspaceProfile.swift:53`); such entries are skipped at restore time (`WorkspaceSnapshot.swift:112`) and become silent no-ops.
- Import ignores the exported `launchMissingApps` flag (`WorkspaceManager.swift:186` uses only `file.profiles`) and ignores `version` entirely (`WorkspacePersistence.swift:22`). A preference silently disappears on round-trip.
- Selection does not move to the imported profiles; refresh keeps the previous valid selection (`SettingsWindowController.swift:2099-2109`).
- No size limit, schema version check, or duplicate-content detection.

### Export
- `NSSavePanel` with default filename `Ngotak-workspaces.json` and `.json` type (`:2201-2204`). Overwrite prompt is standard NSSavePanel behavior; the app does not customize it (UNVERIFIED by run).
- Pretty-printed, sorted, atomic write (`WorkspacePersistence.swift:72-76`, `WorkspaceManager.swift:200-204`); file permissions 0600 on the store (`WorkspacePersistence.swift:66-70`), not necessarily on the exported file.
- No success confirmation at all (`SettingsWindowController.swift:2206-2210`); only failures alert.
- Exports all profiles, including built-ins, and bundles the `launchMissingApps` preference (`WorkspaceManager.swift:200-203`) — a preference travels with what looks like a profile-only export.

## NOISE VS SIGNAL

Signal worth keeping: the `N windows · M apps · D displays` summary (`WorkspaceProfile.swift:116-122`) and the per-problem counts in the restore report (`WorkspaceManager.swift:18-36`).

Noise / dead metadata:
- `isBuiltIn` is stored and exported but never displayed or acted on (except being reset on duplicate/import: `WorkspaceProfile.swift:88`, `WorkspaceManager.swift:97`, `:191`). Built-ins are not badged or protected.
- `createdAt` / `modifiedAt` are stored (`WorkspaceProfile.swift:86-87`) but never shown; there is no "last modified" or recent-first ordering.
- `appName`, `title`, `displayName` are stored (`:10-14`) but never shown; the summary only counts.
- `previewSummary` counts distinct bundle IDs as "apps" (`:118`) and collapses nil display keys to "1 display" (`:119-120`), which is misleading for built-ins and single-window multi-display captures.
- Export envelope `version` and `launchMissingApps` (`WorkspacePersistence.swift:8-10`) are not surfaced; `version` is not validated and the launch flag is dropped on import.
- Naming drift: tab "Workspace" (`SettingsWindowController.swift:361`) vs header "Workspace Profiles" (`:727`).
- Both success and error use the generic alert title "Workspace" (`:2146-2151`), so an error looks like a normal result.
- Raw bundle IDs in the "Not running" sentence (`WorkspaceManager.swift:21`) are technical noise for a settings UI.

## RECOMMENDED FIXES

Ordered by user impact per unit of code; all reuse existing data, no new model fields needed.

1. **Replace the popup with a visible list** (small `NSTableView` or stack of selectable rows). Each row: name, `previewSummary`, built-in badge if `isBuiltIn`, optional modified date. Keep the current buttons below it. This fixes discoverability and removes the 280 pt truncation. If a popup must stay, put the summary in the item title and add a tooltip.
2. **Add a layout preview** reusing the `SnapAreaPreviewView` drawing approach (`SettingsWindowController.swift:162-289`): one canvas per `displayUUID/displayID`, rectangles from `WorkspaceWindow.x/y/width/height` (`WorkspaceProfile.swift:15-18`), app/window label inside where space allows. Place it beside the list/summary.
3. **Preflight instead of post-mortem**: run `WorkspaceRestorePlanner.plan` with `WorkspaceAvailability.live()` before Apply and mark missing apps/windows/displays in the preview (pure, no side effects, `WorkspaceSnapshot.swift:49-86`, `:105-151`). Show a compact inline status; only alert when the user asks for details.
4. **Make the report actionable**: inline report area or alert with "Launch missing apps & retry" (when `launchMissingApps` is off), "Copy details", and app display names instead of bundle IDs (`WorkspaceManager.swift:21`, `:227-231`). Stop alerting on complete success; use `isComplete` (`:13-16`) to decide.
5. **Surface persistence failures**: show an alert/banner when `WorkspacePersistence.save` fails (`WorkspaceManager.swift:208-216`) so save/rename/delete never look successful when they were not written.
6. **Harden rename/delete**: reject or uniquify duplicate names (`WorkspaceManager.swift:80-87`), keep the rename dialog open on empty input, and in the delete alert make Cancel the default / use destructive styling, plus mention when deleting a starter profile (`SettingsWindowController.swift:2174-2185`).
7. **Fix the empty state**: move the empty message directly under the list/popup with a "Save Current Workspace…" CTA, remove the false "starter profiles appear on first launch" promise (`:796`), add a "Restore starter profiles" action, and disable Apply for empty profiles (`WorkspaceProfile.swift:116-122`).
8. **Validate imports before merging**: reject files that decode to zero profiles or contain empty windows/bundle IDs, show "N profiles will be added (names may change)", optionally offer replace-by-ID, honor or explicitly ignore `launchMissingApps`, and check `version` (`WorkspacePersistence.swift:20-25`, `:79-85`; `WorkspaceProfile.swift:51-68`). Add an export success toast.
9. **Remove or use dead metadata**: drop `isBuiltIn` from exports if unused, or show it; show `modifiedAt`; stop bundling `launchMissingApps` in profile export unless intended (`WorkspaceManager.swift:200-203`). Align tab and header naming.
