# 05 — Ngotak Intelligence

Read-only audit, completed from code plus an offscreen render of the Intelligence pane. No live suggestion was triggered, so panel timing/placement at runtime is **UNVERIFIED**.

---

## PANEL UX

`IntelligenceSuggestionPanel.show` (`IntelligenceSuggestionPanel.swift:12-117`):

- **Window**: `NSPanel`, 360×164, `.borderless, .nonactivatingPanel` — `:20-23`. Clear background, shadow on, `.floating`, joins all Spaces and full-screen auxiliary — `:25-32`.
- **Focus**: `becomesKeyOnlyIfNeeded = true` (`:33`); it does not activate the app. Keyboard handling relies on the panel becoming key when a button is focused.
- **Material**: `NSVisualEffectView`, `.hudWindow`, `.behindWindow`, radius 12 (`:35-41`). This is a dark HUD surface even in Light mode — the only HUD-styled surface in the app.
- **Placement**: top-right of `NSScreen.main` (fallback first screen), 18 pt inset (`:104-108`). It does not follow the screen with the pointer or the active window; on a multi-display setup the card can appear on the wrong display.
- **Dismissal**: 15 s timer calls `dismiss(notify: false)` (`:113-116`); Escape is the key equivalent (`:89`); Return applies (`:92`).
- Apply closes the panel first, then calls `onApply` (`:132-143`).
- There is no animation, so there is nothing to gate on Reduce Motion.

---

## COPY (quoted strings)

- Title: `suggestion.title` — engine-provided (`:57`).
- Explanation: `suggestion.rationale` — engine-provided, wrapping, 12 pt (`:61-64`).
- Confidence: `"Confidence \(suggestion.confidencePercent)%"` (`:69-70`).
- Buttons: `"Dismiss"`, `"Apply"` (`:87-96`).
- Settings intro: *"Local, rule-based workspace suggestions. Nothing leaves this Mac and Ngotak never moves windows without an explicit Apply. Context detection only records bundle identifiers and app activation events."* (`SettingsWindowController.swift:1120-1121`).
- Rules help: *"Rules are stored in config.json. Each rule lists app groups (at least one app per group), a priority and target fractions; user-defined rules use the same format."* (`:1200-1201`). This is implementation documentation, not user-facing help.
- Rule rows: `"\(name) — priority \(n), base confidence \(n)% — \(groups)"` with raw bundle IDs joined by `" / "` (`:2517-2525`), e.g. `com.microsoft.VSCode / com.apple.dt.Xcode / …`. Truncated with `…` but the full string is available as a tooltip.
- History empty state: `"No suggestions yet."` (`:2542`).

The panel never repeats the "never applies automatically" reassurance that the settings intro makes. The Apply button is the default (`keyEquivalent = "\r"`), so a reflexive Return applies a layout change.

---

## ACTIONS & SAFETY

- **Only Apply moves windows.** There is no auto-apply path in the panel; `onApply` is invoked only from `applyTapped` (`:132-143`).
- Dismiss/timeout calls `dismiss(notify:)`; timeout passes `false`, so no history entry and no feedback (`:113-116`).
- Settings actions: `Suggest Now` bypasses cooldown (`:1186-1187`), `Clear Suggestion History` has no confirmation (`:1188-1189`), `Refresh Context` (`:1194-1196`).
- `Enable Intelligence` is off by default, but the two sub-toggles are on and interactive; the render shows all three visible with no dependency gating.
- Copy says context detection records bundle IDs and activation events, matching `PRIVACY.md`, but the UI offers no link to it.

---

## SETTINGS

| Control | Default | Unit | Evidence |
|---|---|---|---|
| Enable Intelligence | off | — | `:1123-1127` |
| Show automatic layout suggestions | on | — | `:1129-1134` |
| Detect application context | on | — | `:1136-1141` |
| Context status | "Starting context detection…" / running / off | — | `:1143-1147`, `:2496` |
| Automatic suggestion cooldown | 300 | seconds | `:1149-1164` |
| Minimum confidence | 35 | % | `:1166-1181` |
| Rules | read-only list | — | `:1198-1207`, `:2504-2532` |
| Suggestion history | read-only list | — | `:1209-1215`, `:2534-2550` |

- Cooldown and confidence are numeric text fields, not steppers/sliders; invalid input is silently ignored.
- The cooldown label is long enough that the field sits far to the right; the settings pane has no explanation of what a cooldown is for.
- Rules cannot be added, edited, toggled, or deleted in the UI. The only way to change them is `config.json`, which the copy admits.
- Rules use priority and "base confidence", two numbers with no explanation of how they combine with the 35% threshold.
- History rows are not actionable: no "Apply again", no "Why not applied", no dismissal.

---

## EMPTY STATES

- No rules: `"No rules configured."` (`:2511-2515`) — technically correct, but dead end because the UI cannot add one.
- No history: `"No suggestions yet."`, centered in the stack (`:2534-2550`).
- Intelligence disabled: the settings still show "Starting context detection…" and every sub-control; the status does not say "Intelligence is off".
- No suggestion available after `Suggest Now`: no visible feedback in the pane (the panel simply does not appear).

---

## VISUAL CONSISTENCY

- Panel: 15/12/11 pt type, radius 12, HUD material, shadow.
- Settings: 13 pt bold headers, 11 pt hints, 13 pt body, flat background, separator lines.
- Overlays: radius 10, accent fill, no material.
- The panel's dark HUD surface in Light mode breaks the otherwise native light appearance; `.popover` or `.menu` material with a semantic background would match the app and adapt.
- The confidence bar is a small system `NSProgressIndicator` (150 pt) — acceptable, but it duplicates the numeric percentage already shown.

---

## A11Y

- No `setAccessibilityLabel` or role on the panel, title, confidence bar, or buttons.
- A `.nonactivatingPanel` that auto-dismisses after 15 s is hostile to VoiceOver and switch control: the user may never reach it before it disappears.
- The timeout is fixed; there is no "keep open" or hover pause.
- Confidence is conveyed by text and bar (not color-only), which is good.
- The panel has no visible focus ring instructions; keyboard users get Return/Escape only if the panel becomes key.
- Reduce Motion is not referenced (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` appears nowhere in the repo), but the panel itself does not animate.

---

## RECOMMENDED FIXES

1. Disable automatic suggestions/context/cooldown/confidence when Intelligence is off, and make the status line say "Intelligence is off".
2. Place the panel on the screen containing the pointer or the key window; remember the last position.
3. Pause or cancel the 15 s timeout while the pointer is over the panel or VoiceOver is running; add a close button.
4. Add an explicit "Ngotak never moves windows unless you click Apply" line to the panel and make **Dismiss** the default button, not Apply.
5. Rewrite the rules help in user language, show app display names instead of bundle IDs, and expose enable/disable per rule.
6. Add an "Add Rule…" path or remove the rules list from Settings until it is editable; link to the config file only as an advanced escape hatch.
7. Give empty history an action ("Suggest now") and explain why nothing appeared.
8. Confirm `Clear Suggestion History`, and show a result after `Suggest Now` even when no suggestion is produced.
9. Use `.popover`/`.menu` material or the design system's card surface instead of `.hudWindow`; align radius/type with the design system.
10. Add accessibility labels, and announce the card's appearance via `NSAccessibility.post`.

Skipped: did not trigger a real suggestion, so panel focus, Return behavior, and multi-display placement are **UNVERIFIED**.
