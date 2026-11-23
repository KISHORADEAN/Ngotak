import AppKit

/// A zone in the reticle grid (built-in or custom snap area).
struct ReticleZone: Equatable {
    let rect: CGRect
    let label: String
    let isCustom: Bool
    let snapArea: SnapArea?
}

/// Translucent reticle overlay showing grid lines and highlighted zone.
final class ReticleOverlay {
    private var window: ReticleWindow?

    func show(frame: CGRect, zones: [ReticleZone], highlightedIndex: Int?, opacity: Double) {
        if window == nil {
            window = ReticleWindow(contentRect: frame)
        }
        window?.update(frame: frame, zones: zones, highlightedIndex: highlightedIndex, opacity: opacity)
        window?.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
    }

    func updateHighlight(highlightedIndex: Int?) {
        window?.updateHighlight(highlightedIndex)
    }
}

private final class ReticleWindow: NSWindow {
    private let content = ReticleContentView()

    init(contentRect: CGRect) {
        super.init(contentRect: contentRect,
                   styleMask: .borderless,
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        contentView = content
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func update(frame: CGRect, zones: [ReticleZone], highlightedIndex: Int?, opacity: Double) {
        setFrame(frame, display: false)
        // Zones are in absolute screen coordinates; the view draws in local
        // coordinates. Subtract the window origin once here (this file), not
        // in the draw loop, so off-origin displays render correctly.
        let localZones = zones.map { zone in
            ReticleZone(rect: zone.rect.offsetBy(dx: -frame.minX, dy: -frame.minY),
                        label: zone.label,
                        isCustom: zone.isCustom,
                        snapArea: zone.snapArea)
        }
        content.update(zones: localZones, highlightedIndex: highlightedIndex, opacity: opacity)
    }

    func updateHighlight(_ highlightedIndex: Int?) {
        content.updateHighlight(highlightedIndex)
    }
}

private final class ReticleContentView: NSView {
    private var zones: [ReticleZone] = []
    private var highlightedIndex: Int?
    private var opacity: Double = 0.3

    override var isOpaque: Bool { false }

    func update(zones: [ReticleZone], highlightedIndex: Int?, opacity: Double) {
        self.zones = zones
        self.highlightedIndex = highlightedIndex
        self.opacity = opacity
        needsDisplay = true
    }

    func updateHighlight(_ highlightedIndex: Int?) {
        self.highlightedIndex = highlightedIndex
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Draw all grid lines and zone boundaries
        let accentColor = NSColor.controlAccentColor
        let gridColor = accentColor.withAlphaComponent(0.4 * opacity)
        let highlightColor = accentColor.withAlphaComponent(0.6 * opacity)
        let fillColor = accentColor.withAlphaComponent(0.15 * opacity)
        let highlightFillColor = accentColor.withAlphaComponent(0.35 * opacity)

        // Draw all zone outlines
        for (index, zone) in zones.enumerated() {
            let path = NSBezierPath(rect: zone.rect)

            if index == highlightedIndex {
                highlightColor.setStroke()
                path.lineWidth = 3
                highlightFillColor.setFill()
                path.fill()
            } else {
                gridColor.setStroke()
                path.lineWidth = 1.5
                if zone.isCustom {
                    fillColor.setFill()
                    path.fill()
                }
            }
            path.stroke()

            // Draw label
            let labelRect = zone.rect.insetBy(dx: 4, dy: 2)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: (index == highlightedIndex ? NSColor.labelColor : NSColor.secondaryLabelColor).withAlphaComponent(min(1.0, opacity * 1.2))
            ]
            let string = NSAttributedString(string: zone.label, attributes: attributes)
            let stringSize = string.size()
            let drawPoint = CGPoint(
                x: zone.rect.midX - stringSize.width / 2,
                y: zone.rect.midY - stringSize.height / 2
            )
            if labelRect.contains(drawPoint) {
                string.draw(at: drawPoint)
            }
        }

        // Draw crosshair at mouse position if highlighted
        if let highlightedIndex, highlightedIndex < zones.count {
            let zone = zones[highlightedIndex]
            let crosshairColor = accentColor.withAlphaComponent(0.9 * opacity)
            crosshairColor.setStroke()
            let crosshairPath = NSBezierPath()
            crosshairPath.lineWidth = 1
            crosshairPath.move(to: CGPoint(x: zone.rect.midX, y: zone.rect.minY))
            crosshairPath.line(to: CGPoint(x: zone.rect.midX, y: zone.rect.maxY))
            crosshairPath.move(to: CGPoint(x: zone.rect.minX, y: zone.rect.midY))
            crosshairPath.line(to: CGPoint(x: zone.rect.maxX, y: zone.rect.midY))
            crosshairPath.stroke()
        }
    }
}