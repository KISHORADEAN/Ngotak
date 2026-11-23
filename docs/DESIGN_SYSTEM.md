# Design System

Ngotak uses stock AppKit controls and native macOS semantics. There are no third-party UI dependencies, custom fonts, gradients, or glass effects.

The tokens and shared views live in `Sources/Ngotak/UI/NgotakDesignSystem.swift`.

## Tokens

| Group | Members | Notes |
|---|---|---|
| `Theme.Color` | `background`, `sidebar`, `card`, `selection`, `separator`, `border`, `textPrimary`, `textSecondary`, `textTertiary`, `accent`, `success`, `warning`, `danger` | Semantic system colours. `card` adapts Light/Dark through the view's effective appearance. |
| `Theme.Font` | `title`, `sectionTitle`, `groupLabel`, `body`, `bodyEmphasised`, `secondary`, `caption`, `shortcut`, `sidebar`, `sidebarSelected` | System fonts only. `shortcut` is monospaced for key glyphs. |
| `Theme.Spacing` | 4 pt scale `xxs`–`xxxl`, plus `contentInset`, `rowInset`, `rowHeight`, `compactRowHeight`, `sidebarWidth` | Use tokens instead of literal gaps. |
| `Theme.Radius` | `small` 6, `medium` 8, `large` 10 | Continuous corner curve. |
| `Theme.Motion` | `isReduced`, `duration(_:)`, `run(_:completion:)` | Returns zero duration when the user enables Reduce Motion. |

## Components

- `GroupLabel` — all-caps 10 pt section label above a group.
- `SettingsCard` — rounded, hairline-bordered surface for related rows.
- `SettingsRow` — title, optional subtitle, trailing accessory, optional separator.
- `EmptyStateView` — centred title and one sentence for an empty list.
- `ShortcutBadge` — monospaced key badge.

## Usage rules

1. Read colours, fonts, spacing, and radii from `Theme`; do not hardcode hex values in views.
2. Prefer semantic colours (`labelColor`, `controlAccentColor`, `separatorColor`) so Light, Dark, and the user's accent colour work automatically.
3. Do not animate when `Theme.Motion.isReduced` is true. `Theme.Motion.run` already handles this.
4. Keep text measures around 600 pt; long hints should wrap rather than run the full pane width.
5. Controls that depend on a feature stay disabled while that feature is off.
6. Native controls, standard key equivalents, and full keyboard reachability take priority over custom drawing.

## Current adoption

The Settings sidebar shell, pane section labels, hint text, and footer typography use the tokens. All settings panes except Keyboard Shortcuts use `SettingsCard`/`SettingsRow` with native switches, popups, and sliders; Keyboard Shortcuts keeps a searchable recorder list because each row edits a key binding rather than a preference. See `UI_AUDIT.md`.
