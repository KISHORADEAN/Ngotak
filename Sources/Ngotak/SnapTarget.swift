import CoreGraphics

/// Which line of the dragged window the magnet acts on.
enum SnapLine: Equatable { case min, mid, max }

enum GuideAxis { case x, y }

/// A guide line the dragged window can magnetically snap against.
/// Display guides abut the display edge; window guides are same-side
/// alignment or gap-abut (resolved by which dragged line is nearest).
enum SnapTarget: Equatable, Hashable {
    case displayLeftEdge(displayID: UInt32)
    case displayRightEdge(displayID: UInt32)
    case displayTopEdge(displayID: UInt32)    // Cocoa maxY
    case displayBottomEdge(displayID: UInt32) // Cocoa minY
    case displayVerticalCenter(displayID: UInt32)
    case displayHorizontalCenter(displayID: UInt32)
    case windowLeftEdge(key: String)
    case windowRightEdge(key: String)
    case windowTopEdge(key: String)
    case windowBottomEdge(key: String)
    case windowVerticalCenter(key: String)
    case windowHorizontalCenter(key: String)

    var axis: GuideAxis {
        switch self {
        case .displayLeftEdge, .displayRightEdge, .displayVerticalCenter,
             .windowLeftEdge, .windowRightEdge, .windowVerticalCenter:
            return .x
        default:
            return .y
        }
    }

    var isDisplay: Bool {
        switch self {
        case .displayLeftEdge, .displayRightEdge, .displayTopEdge, .displayBottomEdge,
             .displayVerticalCenter, .displayHorizontalCenter:
            return true
        default:
            return false
        }
    }
}

/// One guide line contributed by a screen or a neighbor window.
struct Guide: Equatable {
    var position: CGFloat
    var target: SnapTarget
    /// Enter threshold for this guide (display vs window distances differ).
    var maxDistance: CGFloat
    /// Pan-out applied on commit (half gap keeps neighbours one gap apart).
    var inset: CGFloat
}

struct SnapCandidate: Equatable {
    /// Which dragged line is nearest to the guide.
    var line: SnapLine
    /// Point distance from the dragged line to the guide.
    var distance: CGFloat
    /// Frame the window would take if the snap committed.
    var adjustedFrame: CGRect
    /// The guide that produced this candidate (hysteresis re-measurement).
    var guide: Guide

    var target: SnapTarget { guide.target }
}
