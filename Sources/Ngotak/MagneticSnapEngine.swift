import AppKit
import ApplicationServices
import CoreGraphics

/// Magnetic Snap detection. Never writes AX — detection only; committing
/// happens at drag end via WindowManager. Throttle ~60Hz; neighbor AX frames
/// are cached at ~5Hz and only refreshed while a drag is active.
final class MagneticSnapEngine {

    private let windowManager: WindowManager

    private var lastEval: Date = .distantPast
    private var lastResult: SnapCandidate?
    private var lastPointer: CGPoint = .zero

    private var attracted: SnapCandidate?
    private var suppressedUntil: [SnapTarget: Date] = [:]
    private var switchTicks: Int = 0
    private var switchTarget: SnapTarget?

    private var neighborCache: [(key: String, frame: CGRect)] = []
    private var neighborCacheDate: Date = .distantPast
    private var cachedDraggedFrame: (frame: CGRect, date: Date)?

    private let switchMargin: CGFloat = 8
    private let switchTickThreshold = 2
    private let neighborCacheTTL: TimeInterval = 0.2
    private let draggedFrameTTL: TimeInterval = 0.2

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
    }

    /// Current magnetic candidate for a drag in progress, or nil.
    func update(dragged: AXUIElement, pointer: CGPoint) -> SnapCandidate? {
        defer { lastPointer = pointer }
        let now = Date()
        // 60Hz cap; re-using the previous result keeps ticks cheap.
        if now.timeIntervalSince(lastEval) < 1.0 / 60.0 {
            return lastResult
        }
        lastEval = now

        let config = ConfigStore.shared.config.magneticSnap
        guard config.enabled else {
            lastResult = nil
            return nil
        }
        if let bundleID = bundleIdentifier(of: dragged),
           config.excludedApps.contains(bundleID) {
            lastResult = nil
            return nil
        }

        // The dragged window's frame moves every tick but reading AX every
        // tick is too expensive; a 5Hz cache is invisible to a human.
        let draggedFrame: CGRect
        if let cached = cachedDraggedFrame, now.timeIntervalSince(cached.date) < draggedFrameTTL {
            draggedFrame = cached.frame
        } else if let axFrame = windowManager.frame(of: dragged) {
            let frame = windowManager.cocoaRect(fromAX: axFrame)
            cachedDraggedFrame = (frame, now)
            draggedFrame = frame
        } else {
            lastResult = nil
            return nil
        }

        // Display guides (cheap, no AX).
        let inset = max(0, ConfigStore.shared.config.effectiveInsets.left)
        let includeCenters = config.includeCenters
        let reachScale = MagneticSnapGeometry.reachScale(strength: CGFloat(config.strength))
        let edgeDistance = CGFloat(config.displayEdgeDistance) * reachScale
        let windowDistance = CGFloat(config.windowDistance) * reachScale
        var guides: [Guide] = []
        for screen in NSScreen.screens {
            let id = displayID(for: screen)
            let frame = screen.frame
            let reach = max(windowDistance, edgeDistance)
            let near = frame.insetBy(dx: -reach, dy: -reach).contains(draggedFrame.center)
                || frame.contains(pointer)
                || draggedFrame.intersects(frame.insetBy(dx: -reach, dy: -reach))
            guard near else { continue }
            guides += MagneticSnapGeometry.displayGuides(
                visibleFrame: screen.visibleFrame,
                displayID: id,
                edgeDistance: edgeDistance,
                includeCenters: includeCenters,
                inset: inset)
        }

        // Neighbor guides (AX, cached 5Hz).
        refreshNeighborCacheIfNeeded(excluding: dragged,
                                     excludeFixedSize: config.excludeFixedSizeWindows,
                                     excludedApps: config.excludedApps)
        for neighbor in neighborCache {
            guides += MagneticSnapGeometry.neighborGuides(key: neighbor.key,
                                                          frame: neighbor.frame,
                                                          windowDistance: windowDistance,
                                                          includeCenters: includeCenters,
                                                          inset: inset)
        }

        // --- Hysteresis FSM ---
        if let current = attracted {
            // Re-measure the attracted guide; if it vanished (display unplugged,
            // neighbor closed), drop the attraction.
            if let re = MagneticSnapGeometry.candidate(dragged: draggedFrame, guide: current.guide),
               MagneticSnapGeometry.keepAttracted(
                   distance: re.distance,
                   enterRadius: re.guide.maxDistance) {
                // Switch to a different target only when it wins by a margin for 2 ticks.
                if let best = MagneticSnapGeometry.nearestCandidate(dragged: draggedFrame, guides: guides),
                   best.target != current.target,
                   best.distance + switchMargin < re.distance {
                    if switchTarget == best.target {
                        switchTicks += 1
                    } else {
                        switchTarget = best.target
                        switchTicks = 1
                    }
                    if switchTicks >= switchTickThreshold {
                        attracted = best
                        switchTicks = 0
                        switchTarget = nil
                        lastResult = best
                        return best
                    }
                } else {
                    switchTicks = 0
                    switchTarget = nil
                }
                let updated = SnapCandidate(line: re.line, distance: re.distance,
                                            adjustedFrame: re.adjustedFrame, guide: re.guide)
                attracted = updated
                lastResult = updated
                return updated
            }
            // Released: suppress the guide briefly so it does not re-grab.
            suppress(current.target, for: 0.25)
            attracted = nil
            switchTicks = 0
            switchTarget = nil
        }

        guard let best = MagneticSnapGeometry.nearestCandidate(dragged: draggedFrame, guides: guides),
              !isSuppressed(best.target) else {
            lastResult = nil
            return nil
        }
        attracted = best
        lastResult = best
        return best
    }

    /// Call when the mouse is released (commit or cancel) so the next frames
    /// of a synthetic event flurry cannot re-grab the target.
    func suppressDrop() {
        attracted = nil
        switchTicks = 0
        switchTarget = nil
        lastResult = nil
        lastEval = .distantPast
        cachedDraggedFrame = nil
        neighborCacheDate = .distantPast // neighbors may have moved since
    }

    /// Call when the drag is abandoned (config off, app resign, watchdog).
    func cancelDrag() {
        suppressDrop()
    }

    func suppress(_ target: SnapTarget, for duration: TimeInterval) {
        suppressedUntil[target] = Date().addingTimeInterval(duration)
    }

    private func isSuppressed(_ target: SnapTarget) -> Bool {
        guard let until = suppressedUntil[target] else { return false }
        if until <= Date() {
            suppressedUntil.removeValue(forKey: target)
            return false
        }
        return true
    }

    // MARK: Neighbor AX cache

    private func refreshNeighborCacheIfNeeded(excluding dragged: AXUIElement,
                                              excludeFixedSize: Bool,
                                              excludedApps: [String]) {
        let now = Date()
        guard now.timeIntervalSince(neighborCacheDate) >= neighborCacheTTL else { return }
        neighborCacheDate = now

        var result: [(key: String, frame: CGRect)] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let bundleID = app.bundleIdentifier, excludedApps.contains(bundleID) { continue }
            let pid = app.processIdentifier
            guard pid > 0 else { continue }
            let element = AXUIElementCreateApplication(pid)
            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let windows = windowsRef as? [AXUIElement] else { continue }
            for window in windows {
                if CFEqual(window, dragged) { continue }
                guard let frame = windowFrame(window, minSize: 80) else { continue }
                if excludeFixedSize, isFixedSize(window) { continue }
                let key = "n\(pid):\(CFHash(window))"
                result.append((key, frame))
            }
        }
        neighborCache = result
    }

    private func windowFrame(_ window: AXUIElement, minSize: CGFloat) -> CGRect? {
        var roleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &roleRef) == .success,
              roleRef as? String == "AXWindow" else { return nil }

        var minimizedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
           let minimized = minimizedRef as? Bool, minimized {
            return nil
        }
        if windowManager.isFullScreenWindow(window) { return nil }
        guard let axFrame = windowManager.frame(of: window) else { return nil }
        let frame = windowManager.cocoaRect(fromAX: axFrame)
        guard frame.width >= minSize, frame.height >= minSize else { return nil }
        return frame
    }

    private func isFixedSize(_ window: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        // Only trust a definitive "not settable" answer; failures stay included.
        return AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &settable) == .success
            && !settable.boolValue
    }

    private func displayID(for screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }

    private func bundleIdentifier(of element: AXUIElement) -> String? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
