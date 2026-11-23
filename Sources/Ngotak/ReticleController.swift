import AppKit

/// Manages the interactive reticle overlay during drag operations.
final class ReticleController {
    private let overlay = ReticleOverlay()
    private var currentScreen: NSScreen?
    private var zones: [ReticleZone] = []
    private var highlightedIndex: Int?

    /// Show reticle on the screen containing `point`.
    func show(at point: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else {
            cancel()
            return
        }
        currentScreen = screen
        rebuildZones(for: screen)
        highlightedIndex = zoneIndex(at: point)
        overlay.show(frame: screen.frame, zones: zones, highlightedIndex: highlightedIndex, opacity: ConfigStore.shared.config.reticleOpacity)
    }

    /// Update highlight as mouse moves.
    func update(at point: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else {
            // Pointer in the gap between displays: never keep the previous
            // display's zones (hide() would snap to a zone under nothing).
            cancel()
            return
        }
        guard screen === currentScreen else {
            show(at: point)
            return
        }
        highlightedIndex = zoneIndex(at: point)
        overlay.updateHighlight(highlightedIndex: highlightedIndex)
    }

    /// Hide reticle and return the zone rect to snap to (if any).
    func hide() -> CGRect? {
        defer {
            overlay.hide()
            currentScreen = nil
            zones = []
            highlightedIndex = nil
        }
        guard let index = highlightedIndex, index < zones.count else { return nil }
        return zones[index].rect
    }

    /// Force hide without snap.
    func cancel() {
        overlay.hide()
        currentScreen = nil
        zones = []
        highlightedIndex = nil
    }

    // MARK: - Zone building

    private func rebuildZones(for screen: NSScreen) {
        let config = ConfigStore.shared.config
        let visibleFrame = screen.visibleFrame
        var newZones: [ReticleZone] = []

        // Built-in grids based on reticleGrid setting
        switch config.reticleGrid {
        case .off:
            break
        case .areasOnly:
            break
        case .grid2x2:
            newZones.append(contentsOf: gridZones(rows: 2, cols: 2, in: visibleFrame))
        case .grid3x3:
            newZones.append(contentsOf: gridZones(rows: 3, cols: 3, in: visibleFrame))
        case .quarters:
            // 4 vertical + 4 horizontal strips = quarters
            newZones.append(contentsOf: gridZones(rows: 4, cols: 1, in: visibleFrame))
            newZones.append(contentsOf: gridZones(rows: 1, cols: 4, in: visibleFrame))
        case .all:
            newZones.append(contentsOf: gridZones(rows: 2, cols: 2, in: visibleFrame))
            newZones.append(contentsOf: gridZones(rows: 3, cols: 3, in: visibleFrame))
            newZones.append(contentsOf: gridZones(rows: 4, cols: 1, in: visibleFrame))
            newZones.append(contentsOf: gridZones(rows: 1, cols: 4, in: visibleFrame))
        }

        // Custom snap areas (filtered for this display/orientation)
        if config.reticleGrid != .off {
            let areas = config.snapAreas.filter { area in
                matchesDisplay(area, screen: screen) && matchesOrientation(area, screen: screen)
            }
            for area in areas {
                let rect = area.rect(in: visibleFrame)
                newZones.append(ReticleZone(
                    rect: rect,
                    label: area.name,
                    isCustom: true,
                    snapArea: area
                ))
            }
        }

        zones = newZones
    }

    private func gridZones(rows: Int, cols: Int, in frame: CGRect) -> [ReticleZone] {
        var result: [ReticleZone] = []
        let cellWidth = frame.width / CGFloat(cols)
        let cellHeight = frame.height / CGFloat(rows)

        for row in 0..<rows {
            for col in 0..<cols {
                let rect = CGRect(
                    x: frame.minX + CGFloat(col) * cellWidth,
                    y: frame.minY + CGFloat(row) * cellHeight,
                    width: cellWidth,
                    height: cellHeight
                )
                let label: String
                if rows == 1 && cols == 4 {
                    label = ["Left", "Center-Left", "Center-Right", "Right"][col]
                } else if rows == 4 && cols == 1 {
                    label = ["Bottom", "Lower", "Upper", "Top"][row]
                } else if rows == 2 && cols == 2 {
                    label = ["Bottom-Left", "Bottom-Right", "Top-Left", "Top-Right"][row * 2 + col]
                } else if rows == 3 && cols == 3 {
                    let rowLabels = ["Bottom", "Middle", "Top"]
                    let colLabels = ["Left", "Center", "Right"]
                    label = "\(rowLabels[row])-\(colLabels[col])"
                } else {
                    label = "\(row),\(col)"
                }
                result.append(ReticleZone(rect: rect, label: label, isCustom: false, snapArea: nil))
            }
        }
        return result
    }

    private func zoneIndex(at point: CGPoint) -> Int? {
        // Custom snap areas take precedence: smallest matching custom zone
        // wins; built-in zones are only considered when no custom area
        // contains the point.
        var bestIndex: Int?
        var bestArea: CGFloat = .infinity

        for isCustom in [true, false] {
            for (index, zone) in zones.enumerated() where zone.isCustom == isCustom {
                if zone.rect.contains(point) {
                    let area = zone.rect.width * zone.rect.height
                    if area < bestArea {
                        bestArea = area
                        bestIndex = index
                    }
                }
            }
            if bestIndex != nil { break }
        }
        return bestIndex
    }

    // MARK: - Display matching (mirrors DragSnapManager logic)

    private func matchesDisplay(_ area: SnapArea, screen: NSScreen) -> Bool {
        guard let displayID = area.displayID, !displayID.isEmpty else { return true }
        if displayID == "main" {
            return displayNumber(for: screen) == CGMainDisplayID()
        }
        let key = String(describing: displayNumber(for: screen))
        return displayID == key
    }

    private func matchesOrientation(_ area: SnapArea, screen: NSScreen) -> Bool {
        switch area.orientation {
        case .any: return true
        case .landscape: return screen.frame.width >= screen.frame.height
        case .portrait: return screen.frame.height > screen.frame.width
        }
    }

    private func displayNumber(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }
}