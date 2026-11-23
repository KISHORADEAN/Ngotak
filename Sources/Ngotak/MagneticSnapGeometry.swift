import CoreGraphics
import Foundation

/// Pure geometry for Magnetic Snap. No AppKit, no AX — every function is
/// origin-agnostic absolute-rect math, so negative display coordinates
/// (displays left of / below the main screen) and Retina scaling work
/// unmodified. Everything is in points.
enum MagneticSnapGeometry {

    /// Guides contributed by one screen's visible frame (Cocoa coordinates).
    static func displayGuides(visibleFrame f: CGRect,
                              displayID: UInt32,
                              edgeDistance: CGFloat,
                              includeCenters: Bool,
                              insets: (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat)) -> [Guide] {
        func g(_ position: CGFloat, _ target: SnapTarget, _ inset: CGFloat) -> Guide {
            Guide(position: position, target: target, maxDistance: edgeDistance, inset: inset)
        }
        var guides = [
            g(f.minX, .displayLeftEdge(displayID: displayID), insets.left),
            g(f.maxX, .displayRightEdge(displayID: displayID), insets.right),
            g(f.minY, .displayBottomEdge(displayID: displayID), insets.bottom),
            g(f.maxY, .displayTopEdge(displayID: displayID), insets.top),
        ]
        if includeCenters {
            guides.append(g(f.midX, .displayVerticalCenter(displayID: displayID), insets.left))
            guides.append(g(f.midY, .displayHorizontalCenter(displayID: displayID), insets.bottom))
        }
        return guides
    }

    /// Guides contributed by a neighbor window (edges + optional centers).
    static func neighborGuides(key: String,
                               frame f: CGRect,
                               windowDistance: CGFloat,
                               includeCenters: Bool,
                               insets: (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat)) -> [Guide] {
        func g(_ position: CGFloat, _ target: SnapTarget, _ inset: CGFloat) -> Guide {
            Guide(position: position, target: target, maxDistance: windowDistance, inset: inset)
        }
        var guides = [
            g(f.minX, .windowLeftEdge(key: key), insets.left),
            g(f.maxX, .windowRightEdge(key: key), insets.right),
            g(f.minY, .windowBottomEdge(key: key), insets.bottom),
            g(f.maxY, .windowTopEdge(key: key), insets.top),
        ]
        if includeCenters {
            guides.append(g(f.midX, .windowVerticalCenter(key: key), insets.left))
            guides.append(g(f.midY, .windowHorizontalCenter(key: key), insets.bottom))
        }
        return guides
    }

    /// Lines of the dragged window that may attach to a guide.
    /// A display edge only accepts its own side: a window must not magnet to
    /// the left edge with its right side (which parks it off-screen). Window
    /// guides accept both sides so same-side alignment and abut-with-gap both
    /// work.
    static func attachableLines(for target: SnapTarget) -> [SnapLine] {
        switch target {
        case .displayLeftEdge: return [.min]
        case .displayRightEdge: return [.max]
        case .displayBottomEdge: return [.min]
        case .displayTopEdge: return [.max]
        case .displayVerticalCenter, .displayHorizontalCenter,
             .windowVerticalCenter, .windowHorizontalCenter:
            return [.mid]
        default:
            return [.min, .max]
        }
    }

    /// A neighbour's same-side edge aligns without a gap; opposite-side edges
    /// abut with the configured gap. Display edges always use the gap inset.
    static func insetApplies(guide: Guide, line: SnapLine) -> Bool {
        switch guide.target {
        case .displayLeftEdge, .displayRightEdge, .displayTopEdge, .displayBottomEdge:
            return true
        case .windowLeftEdge:
            return line == .max
        case .windowRightEdge:
            return line == .min
        case .windowBottomEdge:
            return line == .max
        case .windowTopEdge:
            return line == .min
        default:
            return false
        }
    }

    /// Distance from one dragged line to a guide position.
    static func lineDistance(dragged: CGRect, line: SnapLine, axis: GuideAxis, position: CGFloat) -> CGFloat {
        let value: CGFloat
        switch (axis, line) {
        case (.x, .min): value = dragged.minX
        case (.x, .mid): value = dragged.midX
        case (.x, .max): value = dragged.maxX
        case (.y, .min): value = dragged.minY
        case (.y, .mid): value = dragged.midY
        case (.y, .max): value = dragged.maxY
        }
        return abs(value - position)
    }

    /// The frame the window would take when snapped to `guide` acting on
    /// `line`. Size is preserved; only the origin moves.
    static func alignedFrame(dragged: CGRect, guide: Guide, line: SnapLine) -> CGRect {
        var rect = dragged
        let inset = insetApplies(guide: guide, line: line) ? guide.inset : 0
        switch (guide.target.axis, line) {
        case (.x, .min):
            rect.origin.x = guide.position + inset
        case (.x, .max):
            rect.origin.x = guide.position - dragged.width - inset
        case (.x, .mid):
            rect.origin.x = guide.position - dragged.width / 2
        case (.y, .min):
            rect.origin.y = guide.position + inset
        case (.y, .max):
            rect.origin.y = guide.position - dragged.height - inset
        case (.y, .mid):
            rect.origin.y = guide.position - dragged.height / 2
        }
        return rect
    }

    /// Maps the user's Snap Strength (0…1) to a multiplier on the configured
    /// enter distances. 0 = half the distance, 1 = full distance.
    static func reachScale(strength: CGFloat) -> CGFloat {
        let clamped = min(max(strength, 0), 1)
        return 0.5 + 0.5 * clamped
    }

    /// Candidate against a single guide (used for hysteresis re-measurement).
    static func candidate(dragged: CGRect, guide: Guide) -> SnapCandidate? {
        var best: SnapCandidate?
        for line in attachableLines(for: guide.target) {
            let distance = lineDistance(dragged: dragged, line: line,
                                        axis: guide.target.axis, position: guide.position)
            guard distance <= guide.maxDistance else { continue }
            if let current = best, current.distance <= distance { continue }
            best = SnapCandidate(line: line, distance: distance,
                                 adjustedFrame: alignedFrame(dragged: dragged, guide: guide, line: line),
                                 guide: guide)
        }
        return best
    }

    /// Best magnetic candidate for the dragged window, or nil when nothing
    /// is in range. Smallest distance wins.
    static func nearestCandidate(dragged: CGRect, guides: [Guide]) -> SnapCandidate? {
        var best: SnapCandidate?
        for guide in guides {
            guard let candidate = candidate(dragged: dragged, guide: guide) else { continue }
            if let current = best, current.distance <= candidate.distance { continue }
            best = candidate
        }
        return best
    }

    /// Hysteresis predicate: true while the dragged window is within the
    /// release radius (enter × multiplier). When this flips to false the
    /// caller suppresses the target for a short cooldown.
    static func keepAttracted(distance: CGFloat,
                              enterRadius: CGFloat,
                              releaseMultiplier: CGFloat = 1.5) -> Bool {
        distance <= enterRadius * releaseMultiplier
    }
}
