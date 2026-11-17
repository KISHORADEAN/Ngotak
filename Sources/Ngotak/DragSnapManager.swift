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
    private var activeAction: WindowAction?
    private var activeArea: SnapArea?

    private struct Zone {
        var action: WindowAction
        var rect: CGRect
    }

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
        self.throwManager = ThrowManager(windowManager: windowManager)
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
        reticle?.cancel()
        reticleVisible = false
        overlay.hide()
    }

    private func handle(_ event: NSEvent) {
        let config = ConfigStore.shared.config
        guard config.dragToSnapEnabled else {
            hidePreview()
            return
        }

        let required = NSEvent.ModifierFlags(rawValue: config.dragModifiers)
            .intersection([.control, .option, .shift, .command])
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modifierHeld = !required.isEmpty && flags.isSuperset(of: required)

        switch event.type {
        case .leftMouseDown:
            pressedWindow = windowUnderCursorIgnoringRules()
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
            guard let target = pressedWindow ?? windowManager.windowUnderCursor() else {
                hidePreview()
                return
            }
            guard !isIgnored(target) else {
                hidePreview()
                return
            }
            let point = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else {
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
                overlay.show(rect: zone.rect)
            } else if config.dragWithoutModifier {
                // Custom snap areas work with a plain drag.
                guard let area = snapArea(at: point, screen: screen) else {
                    hidePreview()
                    return
                }
                activeAction = nil
                activeArea = area
                overlay.show(rect: windowManager.previewFrame(for: area, screen: screen))
            } else {
                hidePreview()
            }

        case .leftMouseUp:
            let velocity = throwManager.stopTracking()

            if reticleVisible, let reticle {
                let target = pressedWindow ?? windowManager.windowUnderCursor()
                if let zone = reticle.hide(), let target {
                    windowManager.snap(target, to: zone)
                }
                reticleVisible = false
                pressedWindow = nil
                hidePreview()
                return
            }

            if let area = activeArea {
                let target = pressedWindow ?? windowManager.windowUnderCursor()
                if let target {
                    let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                    windowManager.perform(area, on: target, screen: screen)
                }
            } else if let action = activeAction {
                let target = pressedWindow ?? windowManager.windowUnderCursor()
                if let target {
                    windowManager.perform(action, on: target)
                }
            } else if let velocity,
                      let target = pressedWindow ?? windowManager.windowUnderCursor() {
                // Flick the window fast enough and it flies to the next display.
                throwManager.tryThrow(window: target, velocity: velocity,
                                      screens: NSScreen.screens, config: config)
            }
            pressedWindow = nil
            hidePreview()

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
        overlay.hide()
    }

    private func windowUnderCursorIgnoringRules() -> AXUIElement? {
        let window = windowManager.windowUnderCursor()
        if let window, isIgnored(window) { return nil }
        return window
    }

    private func isIgnored(_ element: AXUIElement) -> Bool {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        return ConfigStore.shared.isIgnored(bundleID: bundleID)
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
            return screen == NSScreen.screens.first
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
        let nx = (point.x - area.minX) / max(area.width, 1)
        let ny = (point.y - area.minY) / max(area.height, 1)
        guard nx >= 0, nx <= 1, ny >= 0, ny <= 1 else { return nil }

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
