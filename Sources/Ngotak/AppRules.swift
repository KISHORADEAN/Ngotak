import AppKit
import ApplicationServices

/// Applies per-app "snap on open" rules when an app creates a window.
///
/// Rectangle Pro calls this an app rule: when the configured app opens a new
/// window, Ngotak immediately snaps it to the rule's action or custom area.
/// Observers are attached with the Accessibility API and live on the main
/// run loop; apps launched later are picked up via workspace notifications.
final class AppRuleManager {
    static let shared = AppRuleManager()

    private var observers: [pid_t: (observer: AXObserver, source: CFRunLoopSource)] = [:]
    // One shared instance so saved frames / animation tokens are consistent app-wide.
    private let windowManager = WindowManager.shared

    private init() {}

    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func start() {
        stop()
        // AX observers cannot attach before the app is trusted. Keep the
        // workspace observers live so trust gained later can reattach.
        if AXIsProcessTrusted() {
            for app in NSWorkspace.shared.runningApplications {
                attachObserver(to: app)
            }
        }
        // NSWorkspace posts on its own notification center, not .default.
        // Registering on .default meant launched/terminated apps were never seen.
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil)
    }

    func stop() {
        for (pid, entry) in observers {
            let application = AXUIElementCreateApplication(pid)
            AXObserverRemoveNotification(entry.observer, application,
                                         kAXWindowCreatedNotification as CFString)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), entry.source, .defaultMode)
        }
        observers.removeAll()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func appLaunched(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            attachObserver(to: app)
        }
    }

    @objc private func appTerminated(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            detachObserver(for: app.processIdentifier)
        }
    }

    private func attachObserver(to app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard pid > 0, observers[pid] == nil else { return }

        var axObserver: AXObserver?
        let callback: AXObserverCallback = { _, element, notification, refcon in
            guard let refcon else { return }
            let manager = Unmanaged<AppRuleManager>.fromOpaque(refcon).takeUnretainedValue()
            manager.handleWindowCreated(element, notificationName: notification as String)
        }
        guard AXObserverCreate(pid, callback, &axObserver) == .success, let observer = axObserver else { return }

        let application = AXUIElementCreateApplication(pid)
        let addResult = AXObserverAddNotification(observer,
                                                  application,
                                                  kAXWindowCreatedNotification as CFString,
                                                  Unmanaged.passUnretained(self).toOpaque())
        guard addResult == .success else {
            print("Ngotak: AppRules failed to observe pid \(pid) (AXError \(addResult.rawValue))")
            return
        }

        let source = AXObserverGetRunLoopSource(observer)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        observers[pid] = (observer, source)
    }

    private func detachObserver(for pid: pid_t) {
        guard let entry = observers.removeValue(forKey: pid) else { return }
        let application = AXUIElementCreateApplication(pid)
        AXObserverRemoveNotification(entry.observer, application, kAXWindowCreatedNotification as CFString)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), entry.source, .defaultMode)
    }

    private func handleWindowCreated(_ window: AXUIElement, notificationName: String) {
        guard notificationName == kAXWindowCreatedNotification as String else { return }

        // Give the app a moment to lay the window out, then apply the rule.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.applyRules(to: window)
        }
    }

    private func applyRules(to window: AXUIElement) {
        let config = ConfigStore.shared.config
        guard !config.appRules.isEmpty else { return }

        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success, pid > 0,
              let bundleID = NSWorkspace.shared.runningApplications
                  .first(where: { $0.processIdentifier == pid })?.bundleIdentifier,
              let rule = config.appRules.first(where: { $0.bundleID == bundleID }),
              rule.snapOnOpen else { return }

        // Skip minimized windows (restored minimized state); they are not on screen.
        var minimizedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
           let minimized = minimizedRef as? Bool, minimized {
            return
        }

        if let areaID = rule.snapOnOpenAreaID,
           let area = config.snapAreas.first(where: { $0.id == areaID }) {
            if let screen = screenOf(window) {
                windowManager.perform(area, on: window, screen: screen)
            }
        } else if let action = rule.snapOnOpenAction {
            windowManager.perform(action, on: window)
        }
    }

    private func screenOf(_ window: AXUIElement) -> NSScreen? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              let posValue = posRef,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let sizeValue = sizeRef else { return nil }
        guard CFGetTypeID(posValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posValue as AnyObject, to: AXValue.self), .cgPoint, &point),
              AXValueGetValue(unsafeDowncast(sizeValue as AnyObject, to: AXValue.self), .cgSize, &size) else { return nil }
        // AX position is top-left; convert to Cocoa bottom-left rect.
        let axRect = CGRect(origin: point, size: size)
        return windowManager.screen(for: windowManager.cocoaRect(fromAX: axRect))
    }
}
