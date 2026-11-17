import AppKit
import ApplicationServices

/// Hidden diagnostic entry point (`Ngotak --snap-test`).
/// Verifies Accessibility access and snaps/resizes the frontmost foreign window.
enum Diagnostics {
    /// Focused window, falling back to main window and then the first window.
    static func targetWindow(of axApp: AXUIElement) -> AXUIElement? {
        var ref: CFTypeRef?
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if AXUIElementCopyAttributeValue(axApp, attribute as CFString, &ref) == .success,
               let value = ref {
                return (value as! AXUIElement)
            }
        }
        var listRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &listRef) == .success,
           let windows = listRef as? [AXUIElement], let first = windows.first {
            return first
        }
        return nil
    }

    static func runSnapTest() {
        WindowManager.debug = true
        print("trusted: \(AXIsProcessTrusted())")
        for screen in NSScreen.screens {
            print("screen frame: \(screen.frame) visible: \(screen.visibleFrame)")
        }

        let manager = WindowManager()

        let requestedName = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : nil
        let targetApp: NSRunningApplication?
        if let requestedName {
            targetApp = NSWorkspace.shared.runningApplications.first {
                $0.localizedName?.caseInsensitiveCompare(requestedName) == .orderedSame
            }
            targetApp?.activate(options: [.activateAllWindows])
            usleep(600_000)
        } else {
            targetApp = NSWorkspace.shared.frontmostApplication
        }

        guard let frontmost = targetApp else {
            print("no frontmost application")
            return
        }
        print("frontmost: \(frontmost.localizedName ?? "?") pid=\(frontmost.processIdentifier)")

        let app = AXUIElementCreateApplication(frontmost.processIdentifier)
        guard let window = targetWindow(of: app) else {
            print("no focused window")
            return
        }

        guard let before = manager.frame(of: window) else {
            print("could not read frame")
            return
        }
        print("window key: \(manager.debugWindowKey(window))")
        print("before cocoa: \(manager.cocoaRect(fromAX: before))")

        func sample(_ label: String) {
            usleep(500_000)
            let frame = manager.frame(of: window) ?? .zero
            print("\(label): AX \(frame) cocoa \(manager.cocoaRect(fromAX: frame))")
        }

        manager.perform(.leftHalf, on: window)
        sample("left half")

        manager.perform(.rightHalf, on: window)
        sample("right half")

        usleep(1_000_000)
        manager.perform(.restore, on: window)
        sample("restore")

        // Leave the window at its original size.
        let original = manager.cocoaRect(fromAX: before)
        manager.debugApply(original, to: window)
        sample("final restore")
    }

    /// Prints the target frame for every action on the main display.
    /// Prints any duplicate default keyboard shortcuts (should be none).
    static func runShortcutCollisions() {
        var seen: [String: [String]] = [:]
        for action in WindowAction.allCases {
            guard let shortcut = action.defaultShortcut, shortcut.mouseButton == nil else { continue }
            let key = "\(shortcut.modifiers)-\(shortcut.keyCode)"
            seen[key, default: []].append(action.rawValue)
        }
        var collisions = 0
        for (_, actions) in seen where actions.count > 1 {
            collisions += 1
            print("collision: \(actions.joined(separator: ", "))")
        }
        print("total actions with default keyboard shortcuts: \(seen.values.flatMap { $0 }.count)")
        print("collisions: \(collisions)")
    }

    static func runFrameDump() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("no screen")
            return
        }
        print("visible: \(screen.visibleFrame)")
        let manager = WindowManager()
        for action in WindowAction.allCases {
            let rect = manager.previewFrame(for: action, screen: screen)
            print(String(format: "%-26@ %@", action.rawValue as NSString,
                         NSStringFromRect(rect)))
        }
    }

    /// Performs a single action on a named application's focused window.
    static func runPerform(actionName: String, appName: String?) {
        guard let action = WindowAction(rawValue: actionName) else {
            print("unknown action: \(actionName)")
            print("actions: \(WindowAction.allCases.map { $0.rawValue }.joined(separator: ", "))")
            return
        }
        print("trusted: \(AXIsProcessTrusted())")
        let app: NSRunningApplication?
        if let appName {
            app = NSWorkspace.shared.runningApplications.first {
                $0.localizedName?.caseInsensitiveCompare(appName) == .orderedSame
            }
        } else {
            app = NSWorkspace.shared.frontmostApplication
        }
        guard let app else {
            print("app not running")
            return
        }
        app.activate(options: [.activateAllWindows])
        usleep(500_000)
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = targetWindow(of: axApp) else { print("no focused window"); return }
        let manager = WindowManager()
        if let before = manager.frame(of: window) {
            print("before: \(manager.cocoaRect(fromAX: before))")
        }
        manager.perform(action, on: window)
        usleep(500_000)
        if let after = manager.frame(of: window) {
            print("after:  \(manager.cocoaRect(fromAX: after))")
        }
    }

    /// Snaps a window to the first configured custom snap area.
    static func runAreaTest(appName: String?) {        let app: NSRunningApplication?
        if let appName {
            app = NSWorkspace.shared.runningApplications.first {
                $0.localizedName?.caseInsensitiveCompare(appName) == .orderedSame
            }
        } else {
            app = NSWorkspace.shared.frontmostApplication
        }
        guard let app else {
            print("app not running")
            return
        }
        app.activate(options: [.activateAllWindows])
        usleep(500_000)
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = targetWindow(of: axApp) else { print("no focused window"); return }
        let area = ConfigStore.shared.config.snapAreas.first
            ?? SnapArea(name: "Diagnostic", x: 0, y: 0, width: 0.5, height: 1)
        let manager = WindowManager()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        print("area: \(area.name) target: \(manager.previewFrame(for: area, screen: screen))")
        if let before = manager.frame(of: window) {
            print("before: \(manager.cocoaRect(fromAX: before))")
        }
        manager.perform(area, on: window, screen: screen)
        usleep(500_000)
        if let after = manager.frame(of: window) {
            print("after:  \(manager.cocoaRect(fromAX: after))")
        }
    }

    /// Prints the managed Spaces for each display (read-only).
    static func runSpacesDump() {
        let infos = Spaces.managedDisplaySpaces()
        if infos.isEmpty {
            print("spaces: CGS copy returned nothing (API unavailable?)")
            return
        }
        for info in infos {
            print("display \(info.displayIdentifier): \(info.spaceIDs.count) space(s), current=\(info.currentSpaceID.map(String.init) ?? "-")")
        }
    }

    /// Sets an absolute frame on the focused window of the named app (for recovery/testing).
    static func runSetFrame(_ rect: CGRect, appName: String?) {
        let app: NSRunningApplication?
        if let appName {
            app = NSWorkspace.shared.runningApplications.first {
                $0.localizedName?.caseInsensitiveCompare(appName) == .orderedSame
            }
        } else {
            app = NSWorkspace.shared.frontmostApplication
        }
        guard let app else { print("app not running"); return }
        app.activate(options: [.activateAllWindows])
        usleep(500_000)
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = targetWindow(of: axApp) else { print("no focused window"); return }
        let manager = WindowManager()
        manager.snap(window, to: rect)
        usleep(500_000)
        if let after = manager.frame(of: window) {
            print("set: \(manager.cocoaRect(fromAX: after))")
        }
    }

    /// Prints the windows a layout would capture (no side effects).
    static func runLayoutDump() {
        let manager = WindowManager()
        let windows = manager.captureWindows()
        print("captured \(windows.count) windows")
        for window in windows {
            print(String(format: "%-24@ %-40@ %@ x=%.3f y=%.3f w=%.3f h=%.3f display=%@",
                         (window.bundleID as NSString),
                         (window.title as NSString),
                         window.displayName ?? "-",
                         window.x, window.y, window.width, window.height,
                         window.displayID ?? "-"))
        }
    }
}
