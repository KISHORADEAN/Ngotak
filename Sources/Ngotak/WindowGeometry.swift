import CoreGraphics

/// Pure screen geometry shared by the window manager, Magnetic Snap and
/// Workspace Profiles. All rects are in points and in the same coordinate
/// space as the caller; nothing here assumes a particular display origin.
enum WindowGeometry {

    /// Keeps `rect` inside `bounds`, shrinking it first when it does not fit.
    /// Non-finite input falls back to the bounds instead of producing NaN
    /// values that Accessibility calls cannot use.
    static func clamp(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        guard rect.isFinite else { return bounds }
        guard bounds.width > 0, bounds.height > 0 else { return bounds }
        var result = rect
        result.size.width = min(max(0, result.width), bounds.width)
        result.size.height = min(max(0, result.height), bounds.height)
        if result.minX < bounds.minX { result.origin.x = bounds.minX }
        if result.maxX > bounds.maxX { result.origin.x = bounds.maxX - result.width }
        if result.minY < bounds.minY { result.origin.y = bounds.minY }
        if result.maxY > bounds.maxY { result.origin.y = bounds.maxY - result.height }
        return result
    }

    /// True when the rect has a non-empty overlap with at least one frame.
    static func intersects(_ rect: CGRect, anyOf frames: [CGRect]) -> Bool {
        guard rect.isFinite else { return false }
        return frames.contains { frame in
            let hit = rect.intersection(frame)
            return !hit.isNull && hit.width > 0 && hit.height > 0
        }
    }

    /// Converts an absolute rect into 0…1 fractions of a display's visible frame.
    static func normalized(_ rect: CGRect, in visible: CGRect) -> CGRect? {
        guard visible.width > 0, visible.height > 0, rect.isFinite else { return nil }
        return CGRect(x: (rect.minX - visible.minX) / visible.width,
                      y: (rect.minY - visible.minY) / visible.height,
                      width: rect.width / visible.width,
                      height: rect.height / visible.height)
    }

    /// Converts fractions back to an absolute rect in the given visible frame.
    static func denormalized(_ normalized: CGRect, in visible: CGRect) -> CGRect {
        CGRect(x: visible.minX + normalized.minX * visible.width,
               y: visible.minY + normalized.minY * visible.height,
               width: normalized.width * visible.width,
               height: normalized.height * visible.height)
    }
}

extension CGRect {
    /// `CGRect` exposes `isNull`/`isInfinite` but not a combined finite check.
    var isFinite: Bool {
        origin.x.isFinite && origin.y.isFinite && width.isFinite && height.isFinite
    }

    var area: CGFloat {
        max(0, width) * max(0, height)
    }
}
