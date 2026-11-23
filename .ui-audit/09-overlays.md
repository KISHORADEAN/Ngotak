# 09 — Overlays and Floating Surfaces

Read-only audit from source. No live drag or multi-display test, so placement/contrast/perf are **UNVERIFIED**.

---

## OVERLAY INVENTORY

| Surface | Class / file | Window | Level / behaviour | Input |
|---|---|---|---|---|
| Snap preview (also Magnetic Snap preview) | `SnapOverlay` / `SnapOverlay.swift:4-52` | borderless `NSWindow` | `.floating`, `ignoresMouseEvents`, all Spaces, full-screen auxiliary, stationary | none |
| Reticle grid | `ReticleOverlay` / `ReticleOverlay.swift:12-150` | borderless `NSWindow` | `.floating`, `ignoresMouseEvents`, all Spaces, full-screen auxiliary, stationary | none |
| Intelligence suggestion card | `IntelligenceSuggestionPanel` / `IntelligenceSuggestionPanel.swift:5-148` | borderless `NSPanel` | `.floating`, non-activating, all Spaces, full-screen auxiliary | Dismiss / Apply |
| Todo panel | `TodoWindowController` / `Todo.swift:81-211` | titled utility `NSPanel` | `.floating`, all Spaces, full-screen auxiliary | full list UI |

All four are long-lived controllers that reuse one window; none creates a window per frame. `DragSnapManager` owns one `SnapOverlay` (`DragSnapManager.swift:8`) and reuses it for custom area, reticle, and magnetic candidates (`:131-177`).

---

## VISUAL VALUES (quoted)

**Snap preview** (`SnapOverlay.swift:42-50`):

```swift
let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1),
                        xRadius: 10, yRadius: 10)
NSColor.controlAccentColor.withAlphaComponent(0.22).setFill()
NSColor.controlAccentColor.withAlphaComponent(0.9).setStroke()
path.lineWidth = 2
```

No animation, no shadow, no label.

**Reticle** (`ReticleOverlay.swift:94-148`):

```swift
let gridColor = accentColor.withAlphaComponent(0.4 * opacity)
let highlightColor = accentColor.withAlphaComponent(0.6 * opacity)
let fillColor = accentColor.withAlphaComponent(0.15 * opacity)
let highlightFillColor = accentColor.withAlphaComponent(0.35 * opacity)
```

Zone stroke 1.5 pt (3 pt highlighted), label `.systemFont(ofSize: 10, weight: .medium)`, crosshair 1 pt through the highlighted zone (`:100-148`). No corner radius, no shadow.

**Intelligence card** (`IntelligenceSuggestionPanel.swift:20-41`):

- 360×164, material `.hudWindow`, `.behindWindow`, radius 12, `hasShadow = true`.
- Type: 15 pt semibold title, 12 pt rationale, 11 pt confidence.
- 15 s auto-dismiss, no animation.

**Todo panel** (`Todo.swift:87-116`): 320×420, standard titled utility window, `.bezelBorder` scroll view, 24 pt rows, no custom visual tokens.

---

## CONSISTENCY

| Property | Snap | Reticle | Intelligence | Todo |
|---|---|---|---|---|
| Corner radius | 10 | 0 | 12 | system |
| Stroke | 2 pt | 1.5 / 3 pt | — | — |
| Material | flat | flat | `.hudWindow` | system |
| Type scale | — | 10 | 15 / 12 / 11 | 12 / 13 |
| Shadow | none | none | yes | system |
| Animation | none | none | none | — |

- Two accent-overlay radii (10) and one panel radius (12) — close enough to look accidental rather than systematic.
- The HUD material is the only dark surface in an otherwise native light/dark app; in Light mode the card is a dark floating box.
- Reticle labels use `labelColor`/`secondaryLabelColor` multiplied by opacity, while snap areas use a fixed 10 pt label. Same job, different treatment.
- Todo uses a legacy bezel border that matches nothing else.

---

## MULTI-DISPLAY

- Snap preview sets an absolute screen-space frame (`SnapOverlay.swift:11`); works with negative origins because no conversion is done.
- Reticle uses the full `screen.frame` and offsets zones by `-frame.minX/minY` once (`ReticleOverlay.swift:52-63`), explicitly to support off-origin displays. Good.
- Reticle covers the full screen including the menu bar and Dock, not `visibleFrame`; grid zones may draw under the menu bar. Intentional for drop targets? **UNVERIFIED**.
- Intelligence card and Todo docking both use `NSScreen.main` (`IntelligenceSuggestionPanel.swift:104`, `Todo.swift:161`). On a multi-display setup they can appear on the wrong display; neither remembers the last display.
- No per-display scale handling is needed (AppKit points), and no conversion bugs are visible in the overlay code.

---

## PERF / FLICKER

- Windows are created once and reused; `orderFrontRegardless`/`orderOut` per show. No flicker from window churn.
- Reticle `updateHighlight` sets `needsDisplay = true` on the whole full-screen view for every pointer move (`ReticleOverlay.swift:85-88`), redrawing every zone and label. On a 5K display with many zones this is the most expensive path in the app; actual frame cost is **UNVERIFIED**.
- Snap preview redraws only its small rect; cheap.
- No alpha animations on overlays, so the main thread is not animating them.
- Window move animations are separate (`WindowManager.snap(..., animated:)`) and not gated by Reduce Motion.

---

## REDUCE MOTION

`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` is not referenced anywhere in `Sources/Ngotak`. The overlays themselves do not animate, so they are safe, but:

- Magnetic Snap "Animate the snap" and the global move animation still run for users who asked for reduced motion.
- The Intelligence card appears/disappears instantly (fine), but no other motion is adapted.
- No Increase Contrast or Differentiate Without Color handling exists.

---

## DARK / LIGHT

- Snap and reticle use `controlAccentColor` — semantic, adapts.
- Reticle labels use label colors at `min(1, opacity * 1.2)`; at the 5% minimum opacity the grid and labels are effectively invisible. That is user choice, but the settings pane gives no preview of the result.
- Intelligence card uses `.hudWindow`, which is dark in both appearances; rationale/secondary text is designed for a dark surface, so contrast is probably acceptable but **UNVERIFIED**.
- Todo and Settings use semantic system colors.

---

## RECOMMENDED FIXES

1. Add `Theme.Motion.isReduced` (already in `UI/NgotakDesignSystem.swift`) to window move and magnetic snap animations; skip the tween when Reduce Motion is on.
2. Use one overlay radius token (10) and one panel radius token (12) everywhere; replace the HUD material with a design-system surface that adapts to Light/Dark.
3. Target the screen with the pointer/key window for the Intelligence card and Todo docking; persist the last screen.
4. Invalidate only the previously and newly highlighted reticle zones instead of the whole screen.
5. Raise the reticle label contrast floor (do not multiply label color by opacity below ~0.6) and show a live preview in Settings when adjusting opacity.
6. Give the snap preview an optional short fade that respects Reduce Motion; keep the current instant path as the reduced variant.
7. Unify the reticle and snap-area label treatment (same font, same color rules, same placement).
8. Add an accessibility announcement when the Intelligence card appears, and keep it open while VoiceOver is running.

Skipped: no live multi-display or performance measurement; all timing/contrast claims are **UNVERIFIED**.
