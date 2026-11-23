import AppKit
import ApplicationServices

/// Moves and resizes windows through the macOS Accessibility API.
final class WindowManager {

    static let shared = WindowManager()

    private struct SavedFrame {
        var rect: CGRect
        var date: Date
    }

    private struct RepeatState {
        var action: WindowAction
        var stage: Int
        var date: Date
    }

    private enum StashSide {
        case left, right, top, bottom
    }

    private struct StashEntry {
        var element: AXUIElement
        var rect: CGRect
        var side: StashSide
    }

    private var savedFrames: [String: SavedFrame] = [:]
    private var repeats: [String: RepeatState] = [:]
    private var stashed: [String: StashEntry] = [:]
    private var pinned: Set<String> = []
    private var lastKnownScreen: NSScreen?
    private var lastStagedAction: WindowAction?
    /// Per-window animation token: a global counter cancelled sibling
    /// windows' in-flight animations mid-chain (unstashAll, cascade, layouts),
    /// freezing them at intermediate sizes.
    private var animationTokens: [String: Int] = [:]

    static var debug = false

    // MARK: Coordinates

    /// AX uses a top-left origin on the main display; AppKit uses bottom-left.
    private var mainScreenHeight: CGFloat {
        let primary = NSScreen.screens.first { displayNumber(for: $0) == CGMainDisplayID() }
        return (primary ?? NSScreen.screens.first)?.frame.height ?? 0
    }

    func cocoaRect(fromAX rect: CGRect) -> CGRect {
        CGRect(x: rect.minX,
               y: mainScreenHeight - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    func axRect(fromCocoa rect: CGRect) -> CGRect {
        CGRect(x: rect.minX,
               y: mainScreenHeight - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    func cocoaPoint(fromAX point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: mainScreenHeight - point.y)
    }

    func axPoint(fromCocoa point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: mainScreenHeight - point.y)
    }

    // MARK: Accessibility elements

    func focusedWindow() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var appRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &appRef) == .success,
              let appRef = appRef,
              CFGetTypeID(appRef) == AXUIElementGetTypeID() else { return nil }
        // CF types are not Swift classes, so a conditional cast can never fail
        // and Swift 6 rejects it. The CFGetTypeID guard above is the real check.
        let app = unsafeDowncast(appRef as AnyObject, to: AXUIElement.self)
        let attributes = [kAXFocusedWindowAttribute, kAXMainWindowAttribute]
        for attribute in attributes {
            var windowRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, attribute as CFString, &windowRef) == .success,
                  let windowRef = windowRef,
                  CFGetTypeID(windowRef) == AXUIElementGetTypeID() else { continue }
            let window = unsafeDowncast(windowRef as AnyObject, to: AXUIElement.self)
            return window
        }
        return nil
    }

    func windowUnderCursor() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        let point = axPoint(fromCocoa: NSEvent.mouseLocation)
        var elementRef: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &elementRef) == .success,
              var element = elementRef else {
            return nil
        }
        for _ in 0..<24 {
            var roleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
               let roleRef, CFGetTypeID(roleRef) == CFStringGetTypeID(),
               let role = roleRef as? String, role == "AXWindow" {
                return element
            }
            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success,
                  let parentRef = parentRef,
                  CFGetTypeID(parentRef) == AXUIElementGetTypeID() else {
                return nil
            }
            element = unsafeDowncast(parentRef as AnyObject, to: AXUIElement.self)
        }
        return nil
    }

    // MARK: Frames

    func frame(of element: AXUIElement) -> CGRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionRef, let sizeRef,
              CFGetTypeID(positionRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }
        let positionValue = unsafeDowncast(positionRef as AnyObject, to: AXValue.self)
        let sizeValue = unsafeDowncast(sizeRef as AnyObject, to: AXValue.self)
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &point),
              AXValueGetValue(sizeValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }

    /// macOS has no public AX attribute for fullscreen state (`AXFullScreen`
    /// does not exist). Derive it geometrically: a window whose frame covers
    /// a whole screen (allowing for the small inset some apps leave) is
    /// effectively fullscreen.
    /// Internal bridge for engines that enumerate windows (Magnetic Snap).
    func isFullScreenWindow(_ element: AXUIElement) -> Bool {
        isFullScreen(element)
    }

    private func isFullScreen(_ element: AXUIElement) -> Bool {
        // kAXFullScreenAttribute is the real signal for a window in Full Screen.
        // The geometric heuristic false-positives on maximized windows (~96%
        // screen coverage), which made every snap hotkey silently refuse.
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &ref) == .success,
           let flag = ref as? Bool {
            return flag
        }
        guard let axFrame = frame(of: element) else { return false }
        let rect = cocoaRect(fromAX: axFrame)
        let screen = screen(for: rect)
        // Only trust geometry when AX can't tell us, and only on a display
        // where the menu bar/Dock reserve space. Without that inset a
        // maximized window equals `screen.frame` and would be refused forever.
        let visible = screen.visibleFrame
        guard visible.width < screen.frame.width - 4
                || visible.height < screen.frame.height - 4 else { return false }
        return rect.width >= screen.frame.width - 4
            && rect.height >= screen.frame.height - 4
            && abs(rect.minX - screen.frame.minX) < 2
            && abs(rect.minY - screen.frame.minY) < 2
    }

    private func setFullScreen(_ element: AXUIElement) {
        // AXFullScreen is not a real attribute; the public toggle is the
        // app's native fullscreen button, best effort via AX press.
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFullScreenButton" as CFString, &ref) == .success,
              let buttonRef = ref,
              CFGetTypeID(buttonRef) == AXUIElementGetTypeID() else { return }
        let button = unsafeDowncast(buttonRef as AnyObject, to: AXUIElement.self)
        AXUIElementPerformAction(button, kAXPressAction as CFString)
    }

    private func pid(of element: AXUIElement) -> pid_t {
        var value: pid_t = 0
        AXUIElementGetPid(element, &value)
        return value
    }

    private func runningApp(for element: AXUIElement) -> NSRunningApplication? {
        NSRunningApplication(processIdentifier: pid(of: element))
    }

    private func windows(of element: AXUIElement) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid(of: element))
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement] else { return [] }
        return windows
    }

    private func windowKey(_ element: AXUIElement) -> String {
        if let function = Self.windowIDFunction {
            var windowID: CGWindowID = 0
            if function(element, &windowID) == .success, windowID != 0 {
                return "w\(windowID)"
            }
        }
        // CFHash disambiguates same-app, same-title windows sharing a token/saved-frame slot.
        return "p\(pid(of: element)):\(title(of: element) ?? ""):\(CFHash(element))"
    }

    private func title(of element: AXUIElement) -> String? {
        var titleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleRef) == .success,
              let titleRef, CFGetTypeID(titleRef) == CFStringGetTypeID(),
              let title = titleRef as? String else { return nil }
        return title
    }

    func debugWindowKey(_ element: AXUIElement) -> String {
        windowKey(element)
    }

    func windowID(of element: AXUIElement) -> CGWindowID? {
        guard let function = Self.windowIDFunction else { return nil }
        var windowID: CGWindowID = 0
        if function(element, &windowID) == .success, windowID != 0 {
            return windowID
        }
        return nil
    }

    /// Remembers the pre-move frame for Restore, keeping the earliest one
    /// inside a 2-minute window (matches the perform() chain semantics).
    private func rememberFirstFrame(_ rect: CGRect, key: String) {
        if let saved = savedFrames[key], Date().timeIntervalSince(saved.date) < 120 { return }
        if savedFrames.count > 500 {
            savedFrames = savedFrames.filter { Date().timeIntervalSince($0.value.date) < 120 }
        }
        savedFrames[key] = SavedFrame(rect: rect, date: Date())
    }

    func debugApply(_ cocoa: CGRect, to element: AXUIElement) {
        apply(cocoa, to: element)
    }

    func debugSavedFrame(_ element: AXUIElement) -> CGRect? {
        savedFrames[windowKey(element)]?.rect
    }

    var hasStashedWindows: Bool { !stashed.isEmpty }
    var stashedCount: Int { stashed.count }

    // MARK: Performing actions

    func perform(_ action: WindowAction) {
        guard AXIsProcessTrusted() else {
            print("Ngotak: action failed — accessibility not trusted")
            NSSound.beep()
            return
        }
        guard let window = focusedWindow() else {
            print("Ngotak: action failed — no focused window")
            NSSound.beep()
            return
        }
        perform(action, on: window)
    }

    func perform(_ action: WindowAction, on element: AXUIElement?) {
        guard let element else { return }
        guard AXIsProcessTrusted() else { return }

        // Actions that do not depend on a readable geometry.
        switch action {
        case .minimize:
            if AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanTrue) != .success {
                print("Ngotak: minimize failed")
                NSSound.beep()
            }
            return
        case .minimizeOthers:
            minimizeOthers(than: element)
            return
        case .hideApp:
            runningApp(for: element)?.hide()
            return
        case .unminimizeAll:
            unminimizeAll(of: element)
            return
        case .cascade:
            cascadeWindows(of: element)
            return
        case .unstashAll:
            unstashAll()
            return
        case .pinWindow:
            togglePin(element)
            return
        case .toggleFullScreen:
            setFullScreen(element)
            return
        case .nextSpace:
            Spaces.switchSpace(step: 1)
            return
        case .previousSpace:
            Spaces.switchSpace(step: -1)
            return
        case .moveWindowToNextSpace:
            moveWindowToAdjacentSpace(element, step: 1)
            return
        case .moveWindowToPreviousSpace:
            moveWindowToAdjacentSpace(element, step: -1)
            return
        case .moveWindowToSpace1, .moveWindowToSpace2, .moveWindowToSpace3,
             .moveWindowToSpace4, .moveWindowToSpace5, .moveWindowToSpace6,
             .moveWindowToSpace7, .moveWindowToSpace8, .moveWindowToSpace9,
             .moveWindowToSpace10:
            if let index = Self.spaceIndex(for: action) {
                moveWindowToSpace(element, index: index)
            }
            return
        case .chainNext:
            if let staged = lastStagedAction {
                perform(staged, on: element)
            } else {
                NSSound.beep()
            }
            return
        case .stashLeftTab1: toggleStashTab(element, side: .left, tab: 1); return
        case .stashLeftTab2: toggleStashTab(element, side: .left, tab: 2); return
        case .stashLeftTab3: toggleStashTab(element, side: .left, tab: 3); return
        case .stashRightTab1: toggleStashTab(element, side: .right, tab: 1); return
        case .stashRightTab2: toggleStashTab(element, side: .right, tab: 2); return
        case .stashRightTab3: toggleStashTab(element, side: .right, tab: 3); return
        case .stashTopTab1: toggleStashTab(element, side: .top, tab: 1); return
        case .stashTopTab2: toggleStashTab(element, side: .top, tab: 2); return
        case .stashTopTab3: toggleStashTab(element, side: .top, tab: 3); return
        case .stashBottomTab1: toggleStashTab(element, side: .bottom, tab: 1); return
        case .stashBottomTab2: toggleStashTab(element, side: .bottom, tab: 2); return
        case .stashBottomTab3: toggleStashTab(element, side: .bottom, tab: 3); return
        case .unstashLeftTab1: unstashTab(side: .left, tab: 1); return
        case .unstashLeftTab2: unstashTab(side: .left, tab: 2); return
        case .unstashLeftTab3: unstashTab(side: .left, tab: 3); return
        case .unstashRightTab1: unstashTab(side: .right, tab: 1); return
        case .unstashRightTab2: unstashTab(side: .right, tab: 2); return
        case .unstashRightTab3: unstashTab(side: .right, tab: 3); return
        case .unstashTopTab1: unstashTab(side: .top, tab: 1); return
        case .unstashTopTab2: unstashTab(side: .top, tab: 2); return
        case .unstashTopTab3: unstashTab(side: .top, tab: 3); return
        case .unstashBottomTab1: unstashTab(side: .bottom, tab: 1); return
        case .unstashBottomTab2: unstashTab(side: .bottom, tab: 2); return
        case .unstashBottomTab3: unstashTab(side: .bottom, tab: 3); return
        default:
            break
        }

        guard let axFrame = frame(of: element) else {
            print("Ngotak: action failed — cannot read window frame")
            NSSound.beep()
            return
        }
        if isFullScreen(element) {
            NSSound.beep()
            return
        }

        let current = cocoaRect(fromAX: axFrame)
        let screen = screen(for: current)
        let key = windowKey(element)

        if action == .restore {
            if let stashedEntry = stashed.removeValue(forKey: key) {
                if isAlive(stashedEntry.element) {
                    apply(restorable(stashedEntry.rect), to: stashedEntry.element)
                } else {
                    NSSound.beep()
                }
                savedFrames[key] = nil // the stash rect supersedes any older restore point
            } else if let saved = savedFrames[key], Date().timeIntervalSince(saved.date) < 120 {
                if Self.debug { print("restore: key=\(key) savedCocoa=\(saved.rect)") }
                apply(restorable(saved.rect), to: element)
                savedFrames[key] = nil
            } else {
                if Self.debug { print("restore: no saved frame for key=\(key)") }
                NSSound.beep()
            }
            repeats[key] = nil
            return
        }
        if let side = stashSide(for: action) {
            stash(element, current: current, screen: screen, side: side, key: key)
            return
        }

        // A display move on a single-screen setup is a no-op; don't consume a restore point.
        switch action {
        case .nextDisplay, .previousDisplay, .moveToNextDisplay, .moveToPreviousDisplay:
            if NSScreen.screens.count <= 1 {
                NSSound.beep()
                return
            }
        default: break
        }

        let target: CGRect
        switch action {
        case .nextDisplay, .previousDisplay:
            target = movedToDisplay(action, current: current, from: screen, resize: false)
        case .moveToNextDisplay, .moveToPreviousDisplay:
            target = movedToDisplay(action, current: current, from: screen, resize: true)
        default:
            target = effectiveFrame(action, screen: screen, current: current, key: key)
        }

        // treatAllDisplaysAsOne zones are fractions of the union, which can
        // land a window in the dead gap between staggered screens; keep it
        // inside a real screen's visible frame.
        let safeTarget = clamped(target, to: self.screen(for: target).visibleFrame)

        if let saved = savedFrames[key], Date().timeIntervalSince(saved.date) < 120 {
            // Keep the earliest frame in a chain of actions.
        } else {
            savedFrames[key] = SavedFrame(rect: current, date: Date())
        }
        apply(safeTarget, to: element)

        if ConfigStore.shared.config.moveCursorWithWindow,
           [.nextDisplay, .previousDisplay, .moveToNextDisplay, .moveToPreviousDisplay].contains(action) {
            moveCursor(to: target)
        }
    }

    /// Rect (Cocoa coordinates) used for the drag preview.
    /// shortcut: preview always shows stage 0 when cycleHalfSizes or custom
    /// repetition stages are on; matching the cycled frame would require the
    /// element here and would advance repeat state. Upgrade when previews disagree.
    func previewFrame(for action: WindowAction, screen: NSScreen) -> CGRect {
        targetFrame(action, screen: screen, current: screen.visibleFrame)
    }

    func previewFrame(for area: SnapArea, screen: NSScreen) -> CGRect {
        padded(area.rect(in: screen.visibleFrame))
    }

    /// Snaps a window to a custom area, remembering the previous frame.
    func perform(_ area: SnapArea, on element: AXUIElement?, screen: NSScreen?) {
        guard let element, AXIsProcessTrusted() else {
            NSSound.beep()
            return
        }
        guard let axFrame = frame(of: element) else {
            print("Ngotak: snap area failed — cannot read window frame")
            NSSound.beep()
            return
        }
        let current = cocoaRect(fromAX: axFrame)
        let targetScreen = screen ?? self.screen(for: current)
        let key = windowKey(element)
        rememberFirstFrame(current, key: key)
        apply(previewFrame(for: area, screen: targetScreen), to: element)
    }

    /// Moves a window to a specific display, preserving relative placement and
    /// size (resize:false) or filling the destination's visible frame (resize:true).
    @discardableResult
    func moveToDisplay(_ element: AXUIElement, to screen: NSScreen, resize: Bool) -> Bool {
        guard let axFrame = frame(of: element) else { return false }
        let current = cocoaRect(fromAX: axFrame)
        let key = windowKey(element)
        rememberFirstFrame(current, key: key)
        let sourceArea = self.screen(for: current).visibleFrame
        let destinationArea = screen.visibleFrame
        let target: CGRect
        if resize {
            target = padded(destinationArea)
        } else {
            let relativeX = (current.midX - sourceArea.minX) / max(sourceArea.width, 1)
            let relativeY = (current.midY - sourceArea.minY) / max(sourceArea.height, 1)
            let w = min(current.width, destinationArea.width)
            let h = min(current.height, destinationArea.height)
            target = clamped(CGRect(x: destinationArea.minX + relativeX * destinationArea.width - w / 2,
                                    y: destinationArea.minY + relativeY * destinationArea.height - h / 2,
                                    width: w, height: h),
                             to: destinationArea)
        }
        apply(target, to: element)
        if ConfigStore.shared.config.moveCursorWithWindow {
            moveCursor(to: target)
        }
        return true
    }

    /// Applies an arbitrary target frame (used by the reticle grid and other
    /// features that compute their own frames). Remembers the previous frame
    /// for Restore.
    func snap(_ element: AXUIElement, to target: CGRect, animated: Bool = true) {
        let key = windowKey(element)
        if let axFrame = frame(of: element) {
            rememberFirstFrame(cocoaRect(fromAX: axFrame), key: key)
        }
        apply(target, to: element, animated: animated)
    }

    /// Predicts the frame a custom area would produce (used by the settings editor).
    func snapAreaTarget(_ area: SnapArea, screen: NSScreen) -> CGRect {
        previewFrame(for: area, screen: screen)
    }

    /// Applies a frame, optionally animating from the current frame.
    /// Rapid successive applies cancel the in-flight animation.
    /// `animated: false` forces the immediate verified path (magnetic-snap per-feature toggle).
    func apply(_ cocoa: CGRect, to element: AXUIElement, animated: Bool = true) {
        let config = ConfigStore.shared.config
        // AXUIElement wrappers are recreated per call, so tokens keyed by
        // object identity would never cancel a prior animation on the same window.
        let animationKey = windowKey(element)
        // Bump before the immediate-path guard too: a non-animated apply must
        // cancel a snap animation that is still in flight.
        animationTokens[animationKey, default: 0] += 1
        let token = animationTokens[animationKey] ?? 0

        guard animated,
              !Theme.Motion.isReduced,
              config.moveAnimationsEnabled,
              config.moveAnimationDuration > 0.02,
              let axFrame = frame(of: element) else {
            applyImmediately(cocoa, to: element, animationKey: animationKey, token: token)
            return
        }
        let from = cocoaRect(fromAX: axFrame)
        guard from.width > 0, from.height > 0 else {
            applyImmediately(cocoa, to: element, animationKey: animationKey, token: token)
            return
        }
        let steps = 8
        let duration = config.moveAnimationDuration
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let rect = CGRect(x: from.minX + (cocoa.minX - from.minX) * t,
                              y: from.minY + (cocoa.minY - from.minY) * t,
                              width: from.width + (cocoa.width - from.width) * t,
                              height: from.height + (cocoa.height - from.height) * t)
            let last = i == steps
            DispatchQueue.main.asyncAfter(deadline: .now() + duration * Double(i) / Double(steps)) {
                guard token == (self.animationTokens[animationKey] ?? 0) else { return }
                if last {
                    _ = self.applyImmediately(rect, to: element,
                                              animationKey: animationKey, token: token)
                } else {
                    // Single write per frame; the final step does the verified apply.
                    self.setAX(rect, on: element)
                }
            }
        }
    }

    /// Fire-and-forget single AX write (used for animation frames).
    private func setAX(_ cocoa: CGRect, on element: AXUIElement) {
        let ax = axRect(fromCocoa: cocoa)
        var origin = ax.origin
        var size = ax.size
        guard let positionValue = AXValueCreate(.cgPoint, &origin),
              let sizeValue = AXValueCreate(.cgSize, &size) else {
            return
        }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, positionValue)
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
    }

    @discardableResult
    private func applyImmediately(_ cocoa: CGRect, to element: AXUIElement,
                                  animationKey: String? = nil, token: Int? = nil) -> Bool {
        let ax = axRect(fromCocoa: cocoa)
        var origin = ax.origin
        var size = ax.size
        if Self.debug { print("apply: cocoa=\(cocoa) ax=\(ax)") }
        guard let positionValue = AXValueCreate(.cgPoint, &origin),
              let sizeValue = AXValueCreate(.cgSize, &size) else {
            return false
        }
        // Grow/shrink first (some apps clamp a resize against the current screen
        // edge), then reposition, then apply the final size. One short retry
        // for apps that drop the first geometry request.
        setGeometry(position: positionValue, size: sizeValue, on: element)
        if frameMatches(cocoa, element: element) {
            finishApply(animationKey: animationKey, token: token)
            return true
        }
        // Retry once off the current run loop. The old `usleep(80_000)` here
        // froze the main thread for every window of a layout/workspace restore.
        let retryKey = animationKey ?? windowKey(element)
        let retryToken = token ?? (animationTokens[retryKey] ?? 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.animationTokens[retryKey] == retryToken else { return }
            self.setGeometry(position: positionValue, size: sizeValue, on: element)
            if self.frameMatches(cocoa, element: element) {
                self.finishApply(animationKey: retryKey, token: retryToken)
            } else {
                // Some windows clamp their own size or reject AX writes. Never
                // let that look like success; the caller/beep path can surface it.
                print("Ngotak: AX geometry not applied — target \(cocoa)")
                self.animationTokens.removeValue(forKey: retryKey)
            }
        }
        return false
    }

    private func setGeometry(position: AXValue, size: AXValue, on element: AXUIElement) {
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, size)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, size)
    }

    private func frameMatches(_ cocoa: CGRect, element: AXUIElement) -> Bool {
        guard let applied = frame(of: element) else { return false }
        let current = cocoaRect(fromAX: applied)
        let matches = abs(current.minX - cocoa.minX) < 2
            && abs(current.minY - cocoa.minY) < 2
            && abs(current.width - cocoa.width) < 2
            && abs(current.height - cocoa.height) < 2
        if Self.debug {
            print("apply attempt ->", current, "target", cocoa, "match", matches)
        }
        return matches
    }

    private func finishApply(animationKey: String?, token: Int?) {
        if let animationKey, let token, animationTokens[animationKey] == token {
            animationTokens.removeValue(forKey: animationKey)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    // MARK: Frames per action

    private func effectiveFrame(_ action: WindowAction,
                                screen: NSScreen,
                                current: CGRect,
                                key: String) -> CGRect {
        let visible = screen.visibleFrame

        // User-configured repetition stages (chain stages) take precedence
        // over the built-in half-size cycling.
        let config = ConfigStore.shared.config
        if let stages = config.repetitionStages[action.rawValue], !stages.isEmpty {
            let now = Date()
            if var state = repeats[key],
               state.action == action,
               now.timeIntervalSince(state.date) < 1.5 {
                state.stage = (state.stage + 1) % stages.count
                state.date = now
                repeats[key] = state
            } else {
                repeats[key] = RepeatState(action: action, stage: 0, date: now)
            }
            lastStagedAction = action
            let stage = repeats[key]?.stage ?? 0
            return padded(stages[stage].rect(in: visible))
        }

        guard config.cycleHalfSizes,
              [.leftHalf, .rightHalf, .topHalf, .bottomHalf].contains(action) else {
            repeats[key] = nil
            return targetFrame(action, screen: screen, current: current)
        }

        let now = Date()
        if var state = repeats[key],
           state.action == action,
           now.timeIntervalSince(state.date) < 1.5 {
            state.stage = (state.stage + 1) % 3
            state.date = now
            repeats[key] = state
        } else {
            repeats[key] = RepeatState(action: action, stage: 0, date: now)
        }

        let stage = repeats[key]?.stage ?? 0
        lastStagedAction = action
        let fraction: CGFloat
        switch stage % 3 { // belt-and-braces: never index out of bounds even if repeats corrupt
        case 1: fraction = 2.0 / 3.0
        case 2: fraction = 1.0 / 3.0
        default: fraction = 0.5
        }
        let rect: CGRect
        switch action {
        case .leftHalf:
            rect = CGRect(x: visible.minX, y: visible.minY,
                          width: visible.width * fraction, height: visible.height)
        case .rightHalf:
            let width = visible.width * fraction
            rect = CGRect(x: visible.maxX - width, y: visible.minY,
                          width: width, height: visible.height)
        case .topHalf:
            let height = visible.height * fraction
            rect = CGRect(x: visible.minX, y: visible.maxY - height,
                          width: visible.width, height: height)
        default: // bottomHalf
            rect = CGRect(x: visible.minX, y: visible.minY,
                          width: visible.width, height: visible.height * fraction)
        }
        return padded(rect)
    }

    private func targetFrame(_ action: WindowAction,
                             screen: NSScreen,
                             current: CGRect) -> CGRect {
        // "Treat all displays as one" makes zones span the union of every
        // screen's visible frame (like a single large desktop).
        let spanning = ConfigStore.shared.config.treatAllDisplaysAsOne && NSScreen.screens.count > 1
        let visible: CGRect = spanning
            ? NSScreen.screens.dropFirst().reduce(NSScreen.screens[0].visibleFrame) { $0.union($1.visibleFrame) }
            : screen.visibleFrame
        let width = visible.width
        let height = visible.height

        func zone(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: visible.minX + width * x,
                   y: visible.minY + height * y,
                   width: width * w,
                   height: height * h)
        }

        let rect: CGRect
        switch action {
        // Halves
        case .leftHalf: rect = zone(0, 0, 0.5, 1)
        case .rightHalf: rect = zone(0.5, 0, 0.5, 1)
        case .topHalf: rect = zone(0, 0.5, 1, 0.5)
        case .bottomHalf: rect = zone(0, 0, 1, 0.5)

        // Corners
        case .topLeft: rect = zone(0, 0.5, 0.5, 0.5)
        case .topRight: rect = zone(0.5, 0.5, 0.5, 0.5)
        case .bottomLeft: rect = zone(0, 0, 0.5, 0.5)
        case .bottomRight: rect = zone(0.5, 0, 0.5, 0.5)

        // Size & position
        case .maximize:
            return ConfigStore.shared.config.gapsApplyToMaximize ? padded(visible) : visible
        case .almostMaximize:
            let w = width * 0.9, h = height * 0.9
            rect = CGRect(x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)
        case .maximizeHeight:
            let w = min(current.width, width)
            return padded(CGRect(x: visible.midX - w / 2, y: visible.minY, width: w, height: height))
        case .maximizeWidth:
            let h = min(current.height, height)
            return padded(CGRect(x: visible.minX, y: visible.midY - h / 2, width: width, height: h))
        case .center, .moveToCenter:
            return centered(current, in: visible)
        case .centerHalf:
            rect = zone(0.25, 0, 0.5, 1)
        case .centerProminently:
            let w = width * 0.6, h = height * 0.6
            return CGRect(x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)
        case .centerThreeFourths:
            let w = width * 0.75, h = height * 0.75
            return CGRect(x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)
        case .reasonableSize:
            let w = min(width * 0.8, 1000)
            let h = min(height * 0.8, 700)
            return CGRect(x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)

        // Thirds
        case .firstThird: rect = zone(0, 0, 1.0 / 3.0, 1)
        case .centerThird: rect = zone(1.0 / 3.0, 0, 1.0 / 3.0, 1)
        case .lastThird: rect = zone(2.0 / 3.0, 0, 1.0 / 3.0, 1)
        case .firstTwoThirds: rect = zone(0, 0, 2.0 / 3.0, 1)
        case .lastTwoThirds: rect = zone(1.0 / 3.0, 0, 2.0 / 3.0, 1)
        case .topThird: rect = zone(0, 2.0 / 3.0, 1, 1.0 / 3.0)
        case .middleThird: rect = zone(0, 1.0 / 3.0, 1, 1.0 / 3.0)
        case .bottomThird: rect = zone(0, 0, 1, 1.0 / 3.0)
        case .topTwoThirds: rect = zone(0, 1.0 / 3.0, 1, 2.0 / 3.0)
        case .bottomTwoThirds: rect = zone(0, 0, 1, 2.0 / 3.0)
        case .topLeftTwoThirds: rect = zone(0, 1.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0)
        case .topRightTwoThirds: rect = zone(1.0 / 3.0, 1.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0)
        case .bottomLeftTwoThirds: rect = zone(0, 0, 2.0 / 3.0, 2.0 / 3.0)
        case .bottomRightTwoThirds: rect = zone(1.0 / 3.0, 0, 2.0 / 3.0, 2.0 / 3.0)

        // Fourths
        case .firstFourth: rect = zone(0, 0, 0.25, 1)
        case .secondFourth: rect = zone(0.25, 0, 0.25, 1)
        case .thirdFourth: rect = zone(0.5, 0, 0.25, 1)
        case .lastFourth: rect = zone(0.75, 0, 0.25, 1)

        // Sixths
        case .topLeftSixth: rect = zone(0, 0.5, 1.0 / 3.0, 0.5)
        case .topCenterSixth: rect = zone(1.0 / 3.0, 0.5, 1.0 / 3.0, 0.5)
        case .topRightSixth: rect = zone(2.0 / 3.0, 0.5, 1.0 / 3.0, 0.5)
        case .bottomLeftSixth: rect = zone(0, 0, 1.0 / 3.0, 0.5)
        case .bottomCenterSixth: rect = zone(1.0 / 3.0, 0, 1.0 / 3.0, 0.5)
        case .bottomRightSixth: rect = zone(2.0 / 3.0, 0, 1.0 / 3.0, 0.5)

        // Eighths
        case .firstEighth: rect = zone(0, 0, 0.125, 1)
        case .secondEighth: rect = zone(0.125, 0, 0.125, 1)
        case .thirdEighth: rect = zone(0.25, 0, 0.125, 1)
        case .fourthEighth: rect = zone(0.375, 0, 0.125, 1)
        case .fifthEighth: rect = zone(0.5, 0, 0.125, 1)
        case .sixthEighth: rect = zone(0.625, 0, 0.125, 1)
        case .seventhEighth: rect = zone(0.75, 0, 0.125, 1)
        case .lastEighth: rect = zone(0.875, 0, 0.125, 1)

        // Ninths
        case .topLeftNinth: rect = zone(0, 2.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .topNinth: rect = zone(1.0 / 3.0, 2.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .topRightNinth: rect = zone(2.0 / 3.0, 2.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .leftNinth: rect = zone(0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .centerNinth: rect = zone(1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .rightNinth: rect = zone(2.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        case .bottomLeftNinth: rect = zone(0, 0, 1.0 / 3.0, 1.0 / 3.0)
        case .bottomNinth: rect = zone(1.0 / 3.0, 0, 1.0 / 3.0, 1.0 / 3.0)
        case .bottomRightNinth: rect = zone(2.0 / 3.0, 0, 1.0 / 3.0, 1.0 / 3.0)

        // Fifths
        case .firstFifth: rect = zone(0, 0, 0.2, 1)
        case .secondFifth: rect = zone(0.2, 0, 0.2, 1)
        case .thirdFifth: rect = zone(0.4, 0, 0.2, 1)
        case .fourthFifth: rect = zone(0.6, 0, 0.2, 1)
        case .lastFifth: rect = zone(0.8, 0, 0.2, 1)

        // Adjust
        case .larger:
            return scaled(current, by: 1.1, in: visible)
        case .smaller:
            return scaled(current, by: 0.9, in: visible)
        case .moveLeft:
            return offset(current, dx: -48, dy: 0, in: visible)
        case .moveRight:
            return offset(current, dx: 48, dy: 0, in: visible)
        case .moveUp:
            return offset(current, dx: 0, dy: 48, in: visible)
        case .moveDown:
            return offset(current, dx: 0, dy: -48, in: visible)

        // Not geometry actions (handled earlier).
        case .restore, .nextDisplay, .previousDisplay, .moveToNextDisplay,
             .moveToPreviousDisplay, .toggleFullScreen,
             .minimize, .minimizeOthers, .hideApp, .unminimizeAll, .cascade,
             .pinWindow, .stashLeft, .stashRight, .stashTop, .stashBottom, .unstashAll,
             .nextSpace, .previousSpace, .moveWindowToNextSpace, .moveWindowToPreviousSpace,
             .moveWindowToSpace1, .moveWindowToSpace2, .moveWindowToSpace3, .moveWindowToSpace4,
             .moveWindowToSpace5, .moveWindowToSpace6, .moveWindowToSpace7, .moveWindowToSpace8,
             .moveWindowToSpace9, .moveWindowToSpace10,
             .stashLeftTab1, .stashLeftTab2, .stashLeftTab3,
             .stashRightTab1, .stashRightTab2, .stashRightTab3,
             .stashTopTab1, .stashTopTab2, .stashTopTab3,
             .stashBottomTab1, .stashBottomTab2, .stashBottomTab3,
             .unstashLeftTab1, .unstashLeftTab2, .unstashLeftTab3,
             .unstashRightTab1, .unstashRightTab2, .unstashRightTab3,
             .unstashTopTab1, .unstashTopTab2, .unstashTopTab3,
             .unstashBottomTab1, .unstashBottomTab2, .unstashBottomTab3,
             .chainNext:
            return current
        }
        return padded(rect)
    }

    private func centered(_ current: CGRect, in visible: CGRect) -> CGRect {
        let w = min(current.width, visible.width)
        let h = min(current.height, visible.height)
        return CGRect(x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)
    }

    private func padded(_ rect: CGRect) -> CGRect {
        let insets = ConfigStore.shared.config.effectiveInsets
        var left = insets.left
        var right = insets.right
        var top = insets.top
        var bottom = insets.bottom
        let notch = CGFloat(ConfigStore.shared.config.gapNotch)
        if notch > 0, rect.maxY >= (screen(for: rect).visibleFrame.maxY - 1) {
            top += notch
        }
        let maxHorizontal = max((rect.width - 40) / 2, 0)
        let maxVertical = max((rect.height - 40) / 2, 0)
        left = min(left, maxHorizontal); right = min(right, maxHorizontal)
        top = min(top, maxVertical); bottom = min(bottom, maxVertical)
        return CGRect(x: rect.minX + left,
                      y: rect.minY + bottom,
                      width: rect.width - left - right,
                      height: rect.height - top - bottom)
    }

    private func scaled(_ rect: CGRect, by factor: CGFloat, in bounds: CGRect) -> CGRect {
        let w = rect.width * factor
        let h = rect.height * factor
        let scaled = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
        return clamped(scaled, to: bounds)
    }

    private func offset(_ rect: CGRect, dx: CGFloat, dy: CGFloat, in bounds: CGRect) -> CGRect {
        clamped(rect.offsetBy(dx: dx, dy: dy), to: bounds)
    }

    private func clamped(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        WindowGeometry.clamp(rect, to: bounds)
    }

    func screen(for cocoaRect: CGRect) -> NSScreen {
        let center = CGPoint(x: cocoaRect.midX, y: cocoaRect.midY)
        if let containing = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return containing
        }
        // Center in the dead gap between staggered displays: pick the display
        // the rect overlaps most, not the main display.
        if let best = NSScreen.screens.max(by: { lhs, rhs in
            lhs.frame.intersection(cocoaRect).area < rhs.frame.intersection(cocoaRect).area
        }), best.frame.intersection(cocoaRect).area > 0 {
            return best
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }

    /// A saved/stashed frame can reference a display that is gone. Restore it
    /// on a connected display instead of parking the window off-screen.
    private func restorable(_ rect: CGRect) -> CGRect {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return rect }
        guard !WindowGeometry.intersects(rect, anyOf: screens.map(\.frame)) else { return rect }
        return clamped(rect, to: screen(for: rect).visibleFrame)
    }

    private func movedToDisplay(_ action: WindowAction,
                                current: CGRect,
                                from screen: NSScreen,
                                resize: Bool) -> CGRect {
        let screens = NSScreen.screens.sorted {
            ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY)
        }
        guard screens.count > 1,
              let index = screens.firstIndex(where: { $0 === screen }) else {
            return current
        }
        let forward = action == .nextDisplay || action == .moveToNextDisplay
        let step = forward ? 1 : screens.count - 1
        let destination = screens[(index + step) % screens.count]
        let destinationArea = destination.visibleFrame
        if resize {
            return padded(destinationArea)
        }
        let sourceArea = screen.visibleFrame
        let relativeX = (current.midX - sourceArea.minX) / max(sourceArea.width, 1)
        let relativeY = (current.midY - sourceArea.minY) / max(sourceArea.height, 1)
        let w = min(current.width, destinationArea.width)
        let h = min(current.height, destinationArea.height)
        let rect = CGRect(x: destinationArea.minX + relativeX * destinationArea.width - w / 2,
                          y: destinationArea.minY + relativeY * destinationArea.height - h / 2,
                          width: w,
                          height: h)
        return clamped(rect, to: destinationArea)
    }

    private func moveCursor(to rect: CGRect) {
        let point = axPoint(fromCocoa: CGPoint(x: rect.midX, y: rect.midY))
        CGWarpMouseCursorPosition(point)
    }

    // MARK: Spaces

    private static func spaceIndex(for action: WindowAction) -> Int? {
        switch action {
        case .moveWindowToSpace1: return 0
        case .moveWindowToSpace2: return 1
        case .moveWindowToSpace3: return 2
        case .moveWindowToSpace4: return 3
        case .moveWindowToSpace5: return 4
        case .moveWindowToSpace6: return 5
        case .moveWindowToSpace7: return 6
        case .moveWindowToSpace8: return 7
        case .moveWindowToSpace9: return 8
        case .moveWindowToSpace10: return 9
        default: return nil
        }
    }

    private func screenFor(_ element: AXUIElement) -> NSScreen {
        if let axFrame = frame(of: element) {
            return screen(for: cocoaRect(fromAX: axFrame))
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }

    private func moveWindowToAdjacentSpace(_ element: AXUIElement, step: Int) {
        guard let windowID = windowID(of: element) else {
            NSSound.beep()
            return
        }
        if !Spaces.moveWindowToAdjacentSpace(windowID: windowID, step: step,
                                             screen: screenFor(element)) {
            NSSound.beep()
        }
    }

    private func moveWindowToSpace(_ element: AXUIElement, index: Int) {
        guard let windowID = windowID(of: element) else {
            NSSound.beep()
            return
        }
        if !Spaces.moveWindow(windowID: windowID, toSpaceIndex: index,
                              screen: screenFor(element)) {
            NSSound.beep()
        }
    }

    // MARK: Stash tabs

    private func stashSlotName(_ side: StashSide) -> String {
        switch side {
        case .left: return "left"
        case .right: return "right"
        case .top: return "top"
        case .bottom: return "bottom"
        }
    }



    private func toggleStashTab(_ element: AXUIElement, side: StashSide, tab: Int) {
        let key = windowKey(element)
        let slot = "\(key)#tab#\(stashSlotName(side))#\(tab)"

        // Pressing the same stash shortcut again unstashes the window.
        if let entry = stashed.removeValue(forKey: slot) {
            apply(restorable(entry.rect), to: element)
            return
        }

        guard let axFrame = frame(of: element) else { return }
        let current = cocoaRect(fromAX: axFrame)
        let screen = screen(for: current)
        let visible = screen.visibleFrame
        let reveal = CGFloat(4 + 4 * tab) // stagger tabs so hidden windows can be told apart
        var frame = current
        switch side {
        case .left: frame.origin.x = visible.minX - current.width + reveal
        case .right: frame.origin.x = visible.maxX - reveal
        case .top: frame.origin.y = visible.maxY - reveal
        case .bottom: frame.origin.y = visible.minY - current.height + reveal
        }
        if savedFrames[key] == nil {
            savedFrames[key] = SavedFrame(rect: current, date: Date())
        }
        stashed[slot] = StashEntry(element: element, rect: current, side: side)
        noteStashInTodo(element, side: stashSlotName(side))
        apply(frame, to: element)
    }

    private func unstashTab(side: StashSide, tab: Int) {
        let suffix = "#tab#\(stashSlotName(side))#\(tab)"
        if let (slot, entry) = stashed.first(where: { $0.key.hasSuffix(suffix) }) {
            stashed.removeValue(forKey: slot)
            apply(restorable(entry.rect), to: entry.element)
        } else {
            NSSound.beep()
        }
    }

    // MARK: Stash

    private func stashSide(for action: WindowAction) -> StashSide? {
        switch action {
        case .stashLeft: return .left
        case .stashRight: return .right
        case .stashTop: return .top
        case .stashBottom: return .bottom
        default: return nil
        }
    }

    private func stash(_ element: AXUIElement, current: CGRect,
                       screen: NSScreen, side: StashSide, key: String) {
        let visible = screen.visibleFrame
        let original: CGRect
        if let existing = stashed[key] {
            original = existing.rect
        } else {
            original = current
        }
        let reveal: CGFloat = 8
        var frame = current
        switch side {
        case .left:
            frame.origin.x = visible.minX - current.width + reveal
        case .right:
            frame.origin.x = visible.maxX - reveal
        case .top:
            frame.origin.y = visible.maxY - reveal
        case .bottom:
            frame.origin.y = visible.minY - current.height + reveal
        }
        stashed[key] = StashEntry(element: element, rect: original, side: side)
        noteStashInTodo(element, side: stashSlotName(side))
        apply(frame, to: element)
    }

    /// In Todo mode, parking a window also files it in the todo list so it can
    /// be tracked as a task. ASCII-visible note, one way only.
    private func noteStashInTodo(_ element: AXUIElement, side: String) {
        let config = ConfigStore.shared.config
        guard config.todoModeEnabled && config.todoAutoHideStashed else { return }
        let title = title(of: element)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = (title?.isEmpty == false ? title! : "Window")
        TodoStore.shared.add("Parked (\(side)): \(item)")
    }

    /// True when the window's owning process still exists. Stash/restore
    /// state must not keep dead AX elements alive or write to them.
    private func isAlive(_ element: AXUIElement) -> Bool {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid > 0 else { return false }
        return NSRunningApplication(processIdentifier: pid) != nil
    }

    func unstashAll() {
        for (_, entry) in stashed where isAlive(entry.element) {
            apply(restorable(entry.rect), to: entry.element)
        }
        stashed.removeAll()
    }

    // MARK: Other windows / apps

    private func minimizeOthers(than element: AXUIElement) {
        let key = windowKey(element)
        for window in windows(of: element) where windowKey(window) != key {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        }
    }

    private func unminimizeAll(of element: AXUIElement) {
        for window in windows(of: element) {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    private func cascadeWindows(of element: AXUIElement) {
        let visible = screen(for: frame(of: element).map(cocoaRect(fromAX:)) ?? .zero).visibleFrame
        let all = windows(of: element).sorted { (title(of: $0) ?? "") < (title(of: $1) ?? "") }
        var offset: CGFloat = 0
        for window in all {
            guard let axFrame = frame(of: window) else { continue }
            let current = cocoaRect(fromAX: axFrame)
            let w = min(current.width, visible.width * 0.8)
            let h = min(current.height, visible.height * 0.8)
            let origin = CGPoint(x: visible.minX + offset, y: visible.maxY - h - offset)
            apply(CGRect(origin: origin, size: CGSize(width: w, height: h)), to: window)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            offset = min(offset + 28, max(visible.width - w, 0))
        }
    }

    private func togglePin(_ element: AXUIElement) {
        let key = windowKey(element)
        if pinned.contains(key) {
            pinned.remove(key)
            NSSound(named: "Pop")?.play()
        } else {
            pinned.insert(key)
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            NSSound(named: "Tink")?.play()
        }
    }

    func isPinned(_ element: AXUIElement) -> Bool {
        pinned.contains(windowKey(element))
    }

    /// True when the point is inside the top strip of the window (title bar).
    func isPointInTitleBar(_ point: CGPoint, of element: AXUIElement) -> Bool {
        guard let axFrame = frame(of: element) else { return false }
        let cocoa = cocoaRect(fromAX: axFrame)
        return cocoa.contains(point) && point.y > cocoa.maxY - 34
    }

    func toggleMaximize(_ element: AXUIElement) {
        let key = windowKey(element)
        if savedFrames[key] != nil {
            perform(.restore, on: element)
        } else {
            perform(.maximize, on: element)
        }
    }

    // MARK: Layouts

    func captureWindows() -> [LayoutWindow] {
        var result: [LayoutWindow] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier, !app.isTerminated else { continue }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &ref) == .success,
                  let windows = ref as? [AXUIElement] else { continue }
            for window in windows {
                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
                   let minimized = minimizedRef as? Bool, minimized {
                    continue
                }
                guard !isFullScreen(window), let axFrame = frame(of: window) else { continue }
                let cocoa = cocoaRect(fromAX: axFrame)
                guard cocoa.width > 80, cocoa.height > 80 else { continue }
                let screen = screen(for: cocoa)
                let visible = screen.visibleFrame
                guard visible.width > 0, visible.height > 0 else { continue }
                result.append(LayoutWindow(bundleID: bundleID,
                                           title: title(of: window) ?? "",
                                           x: Double((cocoa.minX - visible.minX) / visible.width),
                                           y: Double((cocoa.minY - visible.minY) / visible.height),
                                           width: Double(cocoa.width / visible.width),
                                           height: Double(cocoa.height / visible.height),
                                           displayID: displayIdentifier(for: screen),
                                           displayName: screen.localizedName))
            }
        }
        return result
    }

    func captureWindows(options: CaptureOptions) -> [LayoutWindow] {
        var result = captureWindows()
        if options.currentAppOnly,
           let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier {
            result = result.filter { $0.bundleID == frontmost }
        }
        if options.currentDisplayOnly {
            let mainID = NSScreen.main.map(displayIdentifier(for:))
            result = result.filter { ($0.displayID ?? "unknown") == mainID }
        }
        if !options.specificAppBundleIDs.isEmpty {
            result = result.filter { options.specificAppBundleIDs.contains($0.bundleID) }
        }
        if !options.specificDisplayIDs.isEmpty {
            result = result.filter { options.specificDisplayIDs.contains($0.displayID ?? "unknown") }
        }
        return result
    }

    func apply(_ layout: WindowLayout, forDisplays ids: Set<String>) {
        let filtered = WindowLayout(id: layout.id,
                                    name: layout.name,
                                    windows: layout.windows.filter { $0.displayID.map(ids.contains) ?? true },
                                    perDisplayLayouts: layout.perDisplayLayouts,
                                    appRules: layout.appRules,
                                    createdAt: layout.createdAt,
                                    cycleIndex: layout.cycleIndex)
        apply(filtered)
    }

    /// Regex fallback for layout window matching (Rectangle Pro-style title
    /// matching). Invalid patterns never match, so plain titles are safe.
    private func regexMatches(_ window: AXUIElement, pattern: String) -> Bool {
        guard !pattern.isEmpty,
              let regex = try? NSRegularExpression(pattern: pattern,
                                                   options: [.caseInsensitive]),
              let windowTitle = title(of: window) else { return false }
        let range = NSRange(windowTitle.startIndex..., in: windowTitle)
        return regex.firstMatch(in: windowTitle, options: [], range: range) != nil
    }

    func apply(_ layout: WindowLayout) {
        let apps = NSWorkspace.shared.runningApplications
        var usedWindowIndices: [String: Set<Int>] = [:]
        for item in layout.windows {
            guard let app = apps.first(where: { $0.bundleIdentifier == item.bundleID && !$0.isTerminated }) else {
                continue
            }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &ref) == .success,
                  let windows = ref as? [AXUIElement], !windows.isEmpty else { continue }
            // Never reuse one window for several saved rows: the old `windows[0]`
            // fallback silently retargeted every unmatched window of an app.
            let used = usedWindowIndices[item.bundleID, default: []]
            let unused = windows.indices.filter { !used.contains($0) }
            guard let index = unused.first(where: { title(of: windows[$0]) == item.title })
                    ?? unused.first(where: { regexMatches(windows[$0], pattern: item.title) })
                    ?? unused.first else { continue }
            usedWindowIndices[item.bundleID, default: []].insert(index)
            let window = windows[index]

            if isFullScreen(window) {
                print("Ngotak: layout apply skipped fullscreen window of", item.bundleID)
                continue
            }

            let screen: NSScreen
            if let id = item.displayID, let number = UInt32(id),
               let match = NSScreen.screens.first(where: { displayNumber(for: $0) == number }) {
                screen = match
            } else if let main = NSScreen.main ?? NSScreen.screens.first {
                screen = main
            } else {
                print("Ngotak: layout apply skipped — no displays available")
                continue
            }
            let visible = screen.visibleFrame
            let rect = CGRect(x: visible.minX + CGFloat(item.x) * visible.width,
                              y: visible.minY + CGFloat(item.y) * visible.height,
                              width: CGFloat(item.width) * visible.width,
                              height: CGFloat(item.height) * visible.height)
            apply(clamped(rect, to: visible), to: window)
        }
    }

    func connectedDisplayIdentifiers() -> Set<String> {
        Set(NSScreen.screens.compactMap { displayIdentifier(for: $0) })
    }

    func displayIdentifier(for screen: NSScreen) -> String {
        String(describing: displayNumber(for: screen))
    }

    private func displayNumber(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }

    // MARK: Private Accessibility helper

    private typealias WindowIDFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    private static let windowIDFunction: WindowIDFunction? = {
        guard let handle = dlopen(nil, RTLD_NOW),
              let symbol = dlsym(handle, "_AXUIElementGetWindow") else {
            return nil
        }
        return unsafeBitCast(symbol, to: WindowIDFunction.self)
    }()
}
