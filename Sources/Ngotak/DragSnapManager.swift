import AppKit

/// Drag-to-snap. Custom snap areas are active while dragging with no modifier;
/// screen edges and corners are active while holding the configured modifier.
/// A translucent preview shows the target before the mouse is released.
final class DragSnapManager {
    private let windowManager: WindowManager
    private let overlay = SnapOverlay()
    private let throwManager: ThrowManager
    private var reticle: ReticleController?
    private var reticleVisible = false

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var pressedWindow: AXUIElement?
    private var dragTargetCache: AXUIElement?
    private var activeAction: WindowAction?
    private var activeArea: SnapArea?
    private var activeMagnetic: SnapCandidate?
    private var dragWatchdog: Timer?
    private let magneticSnap: MagneticSnapEngine

    private struct Zone {
        var action: WindowAction
        var rect: CGRect
    }

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
        self.throwManager = ThrowManager(windowManager: windowManager)
        self.magneticSnap = MagneticSnapEngine(windowManager: windowManager)
    }

    func start() {
        stop()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard event.window == nil else { return event }
            self?.handle(event)
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        resetDragState()
    }

    /// One reset path for every way a drag can end or be abandoned (config
    /// toggled off mid-drag, reticle disabled, window died): overlay down,
    /// reticle cancelled, trackers cleared.
    private func resetDragState() {
        pressedWindow = nil
        dragTargetCache = nil
        activeAction = nil
        activeArea = nil
        activeMagnetic = nil
        dragWatchdog?.invalidate()
        dragWatchdog = nil
        magneticSnap.suppressDrop()
        reticle?.cancel()
        reticleVisible = false
        _ = throwManager.stopTracking()
        overlay.hide()
    }

    /// A drag with no events for 5s means the mouseUp was lost (modal grab,
    /// screen saver, space switch) — never leave the preview overlay stuck
    /// on screen or drag state latched.
    private func armWatchdog() {
        dragWatchdog?.invalidate()
        dragWatchdog = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
            self?.resetDragState()
        }
    }

    private func handle(_ event: NSEvent) {
        let config = ConfigStore.shared.config
        guard config.dragToSnapEnabled else {
            resetDragState()
            return
        }
        if pressedWindow != nil { armWatchdog() }

        let required = NSEvent.ModifierFlags(rawValue: config.dragModifiers)
            .intersection([.control, .option, .shift, .command])
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modifierHeld = !required.isEmpty && flags.isSuperset(of: required)

        switch event.type {
        case .leftMouseDown:
            pressedWindow = windowUnderCursorIgnoringRules()
            dragTargetCache = nil
            throwManager.startTracking()
            reticleVisible = false
            if event.clickCount == 2,
               config.doubleClickTitleBar,
               let window = pressedWindow,
               windowManager.isPointInTitleBar(NSEvent.mouseLocation, of: window) {
                windowManager.toggleMaximize(window)
                pressedWindow = nil
            }

        case .leftMouseDragged:
            throwManager.recordSample(NSEvent.mouseLocation)
            // Resolve the dragged window once per drag; the AX parent-walk is
            // far too costly per tick, and the window never changes mid-drag.
            guard let target = pressedWindow ?? cachedDragTarget() else {
                hidePreview()
                return
            }
            guard !isIgnored(target) else {
                hidePreview()
                return
            }
            let point = NSEvent.mouseLocation
            guard let screen = screenForPointer(point) else {
                hidePreview()
                return
            }

            if config.reticleEnabled && (!config.reticleRequiresModifier || modifierHeld) {
                // Reticle mode: a full-screen zone grid follows the pointer and
                // dropping snaps to the highlighted zone.
                if reticle == nil { reticle = ReticleController() }
                if reticleVisible {
                    reticle?.update(at: point)
                } else {
                    reticle?.show(at: point)
                    reticleVisible = true
                }
                activeAction = nil
                activeArea = nil
                activeMagnetic = nil
                overlay.hide()
                return
            } else if reticleVisible {
                reticle?.cancel()
                reticleVisible = false
            }

            if modifierHeld {
                // Edge/corner zones only while the modifier is held.
                guard let zone = edgeZone(at: point, screen: screen) else {
                    hidePreview()
                    return
                }
                activeAction = zone.action
                activeArea = nil
                activeMagnetic = nil
                overlay.show(rect: zone.rect)
            } else if config.dragWithoutModifier, let area = snapArea(at: point, screen: screen) {
                // Custom snap areas work with a plain drag.
                activeAction = nil
                activeArea = area
                activeMagnetic = nil
                overlay.show(rect: windowManager.previewFrame(for: area, screen: screen))
            } else if config.magneticSnap.enabled {
                // Magnetic Snap: plain-drag fallback when no custom area matched.
                if let dragged = pressedWindow ?? dragTargetCache,
                   let candidate = magneticSnap.update(dragged: dragged, pointer: point) {
                    activeAction = nil
                    activeArea = nil
                    activeMagnetic = candidate
                    if config.magneticSnap.showIndicator {
                        overlay.show(rect: candidate.adjustedFrame)
                    } else {
                        overlay.hide()
                    }
                } else {
                    activeMagnetic = nil
                    hidePreview()
                }
            } else {
                hidePreview()
            }

        case .leftMouseUp:
            let velocity = throwManager.stopTracking()

            if reticleVisible, let reticle {
                let target = pressedWindow
                if let zone = reticle.hide(), let target {
                    windowManager.snap(target, to: zone)
                }
                reticleVisible = false
                resetDragState()
                return
            }

            // Only the window actually pressed on this drag may snap; the
            // release-time fallback grabbed whatever was under the cursor
            // (including windows the user never touched).
            guard let target = pressedWindow else {
                resetDragState()
                return
            }

            if let area = activeArea {
                let screen = screenForPointer(NSEvent.mouseLocation)
                windowManager.perform(area, on: target, screen: screen)
            } else if let action = activeAction {
                windowManager.perform(action, on: target)
            } else if let magnetic = activeMagnetic {
                if windowManager.isFullScreenWindow(target) {
                    NSSound.beep()
                } else {
                    windowManager.snap(target, to: magnetic.adjustedFrame,
                                       animated: config.magneticSnap.animate)
                }
            } else if let velocity {
                // Flick the window fast enough and it flies to the next display.
                throwManager.tryThrow(window: target, velocity: velocity,
                                      screens: NSScreen.screens, config: config,
                                      modifiers: event.modifierFlags)
            }
            resetDragState()

        case .flagsChanged:
            if !modifierHeld {
                // Keep custom-area previews visible; only edge previews need the modifier.
                if activeAction != nil {
                    hidePreview()
                }
            }
            if reticleVisible, config.reticleRequiresModifier, !modifierHeld {
                reticle?.cancel()
                reticleVisible = false
            }

        default:
            break
        }
    }

    private func hidePreview() {
        activeAction = nil
        activeArea = nil
        activeMagnetic = nil
        overlay.hide()
    }

    private func windowUnderCursorIgnoringRules() -> AXUIElement? {
        let window = windowManager.windowUnderCursor()
        if let window, isIgnored(window) { return nil }
        return window
    }

    private func isIgnored(_ element: AXUIElement) -> Bool {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else {
            // Could not resolve a pid — treat as not ignored (can't verify).
            return false
        }
        let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        return ConfigStore.shared.isIgnored(bundleID: bundleID)
    }

    private func cachedDragTarget() -> AXUIElement? {
        if dragTargetCache == nil {
            dragTargetCache = windowManager.windowUnderCursor()
        }
        return dragTargetCache
    }

    /// Screen containing `point`, or the nearest one when the pointer sits in
    /// the dead gap between non-rectangularly arranged displays.
    private func screenForPointer(_ point: CGPoint) -> NSScreen? {
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return screen
        }
        return NSScreen.screens.min {
            distanceSquared($0.frame, point) < distanceSquared($1.frame, point)
        }
    }

    private func distanceSquared(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(0, max(rect.minX - point.x, point.x - rect.maxX))
        let dy = max(0, max(rect.minY - point.y, point.y - rect.maxY))
        return dx * dx + dy * dy
    }

    // MARK: Snap areas

    private func snapArea(at point: CGPoint, screen: NSScreen) -> SnapArea? {
        // Later areas take precedence, and larger areas win when overlapping.
        let areas = ConfigStore.shared.config.snapAreas.filter { area in
            matchesDisplay(area, screen: screen) && matchesOrientation(area, screen: screen)
        }
        return areas
            .filter { $0.contains(point, in: screen.visibleFrame) }
            .sorted { ($0.width * $0.height) < ($1.width * $1.height) }
            .first
    }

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

    // MARK: Edge zones

    private func edgeZone(at point: CGPoint, screen: NSScreen) -> Zone? {
        let area = screen.visibleFrame
        guard screen.frame.contains(point) else { return nil }
        // Menu-bar and Dock strips sit outside visibleFrame; clamp so a drop
        // there still triggers the adjacent top/bottom edge instead of nothing.
        let nx = min(max((point.x - area.minX) / max(area.width, 1), 0), 1)
        let ny = min(max((point.y - area.minY) / max(area.height, 1), 0), 1)

        let band: CGFloat = 0.08
        let left = nx < band
        let right = nx > 1 - band
        let bottom = ny < band
        let top = ny > 1 - band

        let action: WindowAction?
        switch (left, right, top, bottom) {
        case (true, _, true, _): action = .topLeft
        case (true, _, _, true): action = .bottomLeft
        case (_, true, true, _): action = .topRight
        case (_, true, _, true): action = .bottomRight
        case (true, _, _, _): action = .leftHalf
        case (_, true, _, _): action = .rightHalf
        case (_, _, true, _): action = .topHalf
        case (_, _, _, true): action = .bottomHalf
        default: action = nil
        }

        guard let action else { return nil }
        return Zone(action: action,
                    rect: windowManager.previewFrame(for: action, screen: screen))
    }
}
