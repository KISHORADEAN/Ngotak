import AppKit

/// Manages window throwing between displays based on drag velocity.
final class ThrowManager {
    private let windowManager: WindowManager

    /// Stores recent pointer positions with timestamps for velocity calculation.
    private struct Sample {
        let point: CGPoint
        let time: TimeInterval
    }

    private var samples: [Sample] = []
    private let sampleWindow: TimeInterval = 0.1 // 100ms
    private var isTracking = false

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
    }

    /// Starts tracking pointer movement for velocity calculation.
    func startTracking() {
        samples.removeAll()
        isTracking = true
    }

    /// Records a pointer position sample.
    func recordSample(_ point: CGPoint) {
        guard isTracking else { return }
        let now = CACurrentMediaTime()
        samples.append(Sample(point: point, time: now))
        // Remove samples older than the window
        let cutoff = now - sampleWindow
        samples.removeAll { $0.time < cutoff }
    }

    /// Stops tracking and returns the calculated velocity in points per second.
    /// Returns nil if tracking wasn't active or insufficient samples.
    func stopTracking() -> CGVector? {
        guard isTracking, samples.count >= 2 else {
            isTracking = false
            samples.removeAll()
            return nil
        }

        guard let first = samples.first, let last = samples.last else {
            isTracking = false
            samples.removeAll()
            return nil
        }
        let dt = last.time - first.time
        guard dt > 0 else {
            isTracking = false
            samples.removeAll()
            return nil
        }

        let dx = last.point.x - first.point.x
        let dy = last.point.y - first.point.y
        let velocity = CGVector(dx: dx / dt, dy: dy / dt)

        isTracking = false
        samples.removeAll()
        return velocity
    }

    /// Attempts to throw the window to an adjacent display based on velocity.
    /// - Parameters:
    ///   - window: The window to throw
    ///   - velocity: The drag velocity in points/sec (Cocoa coordinates)
    ///   - screens: Available screens
    ///   - config: Current configuration
    /// - Returns: true if a throw was performed
    @discardableResult
    func tryThrow(window: AXUIElement,
                  velocity: CGVector,
                  screens: [NSScreen],
                  config: Config,
                  modifiers: NSEvent.ModifierFlags) -> Bool {
        guard config.throwEnabled else { return false }

        let speed = sqrt(velocity.dx * velocity.dx + velocity.dy * velocity.dy)
        guard speed > config.throwVelocityThreshold else { return false }

        // Get current window frame to determine source screen
        guard let axFrame = windowManager.frame(of: window) else { return false }
        let currentFrame = windowManager.cocoaRect(fromAX: axFrame)
        let sourceScreen = windowManager.screen(for: currentFrame)

        // Find the destination screen based on velocity direction
        guard let destScreen = destinationScreen(from: sourceScreen,
                                                  velocity: velocity,
                                                  screens: screens) else {
            return false
        }

        // Determine if long throw (keep size/position, like moveToDisplay) or regular throw (fill).
        // Flags come from the event, not live global state: the user may have
        // released ⌘ before mouse-up and silently flip the mode.
        let isLongThrow = config.longThrowModifier &&
                          modifiers.contains(.command)

        guard windowManager.moveToDisplay(window, to: destScreen, resize: !isLongThrow) else {
            return false
        }

        // Haptic feedback on landing
        if config.throwHaptic {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }

        return true
    }

    /// Determines which screen the window is thrown to based on velocity direction.
    private func destinationScreen(from source: NSScreen,
                                    velocity: CGVector,
                                    screens: [NSScreen]) -> NSScreen? {
        guard let sourceIndex = screens.firstIndex(where: { $0 === source }) else { return nil }
        guard let index = Self.destinationIndex(
            sourceFrame: source.frame,
            velocity: velocity,
            screenFrames: screens.map(\.frame)) else { return nil }
        guard index != sourceIndex, screens.indices.contains(index) else { return nil }
        return screens[index]
    }

    /// Index of the nearest screen strictly in the flick direction. Pure so a
    /// vertical display arrangement cannot send a horizontal flick sideways.
    static func destinationIndex(sourceFrame: CGRect,
                                 velocity: CGVector,
                                 screenFrames: [CGRect]) -> Int? {
        guard screenFrames.count > 1 else { return nil }
        let horizontal = abs(velocity.dx) >= abs(velocity.dy)
        let direction = horizontal ? velocity.dx : velocity.dy
        guard direction != 0 else { return nil }
        var best: (index: Int, distance: CGFloat)?
        for (index, frame) in screenFrames.enumerated() {
            let delta = horizontal ? frame.midX - sourceFrame.midX
                                   : frame.midY - sourceFrame.midY
            guard delta * direction > 0 else { continue }
            let distance = abs(delta)
            if best == nil || distance < best!.distance {
                best = (index, distance)
            }
        }
        return best?.index
    }
}