import AppKit
import CoreGraphics

/// Converts a live window capture into a profile and provides the pure
/// matching/geometry step used before touching Accessibility.
enum WorkspaceSnapshot {

    static func capture(name: String, windows: [LayoutWindow],
                        now: Date = Date()) -> WorkspaceProfile {
        let converted = windows.map { window in
            WorkspaceWindow(layoutWindow: window,
                            displayUUID: displayUUID(for: window.displayID))
        }
        return WorkspaceProfile(name: name, windows: converted,
                                createdAt: now, modifiedAt: now)
    }

    static func displayUUID(for displayID: String?) -> String? {
        guard let displayID, let number = UInt32(displayID) else { return nil }
        return displayUUID(for: CGDirectDisplayID(number))
    }

    static func displayUUID(for display: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else {
            return nil
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// Pure inputs for restore planning: available windows (by bundle ID, in
/// Accessibility order) and the current display frames keyed both ways.
struct WorkspaceAvailability: Equatable {
    var windowTitles: [String: [String]]
    var displaysByUUID: [String: CGRect]
    var displaysByID: [String: CGRect]
    var mainDisplay: CGRect?

    init(windowTitles: [String: [String]] = [:],
         displaysByUUID: [String: CGRect] = [:],
         displaysByID: [String: CGRect] = [:],
         mainDisplay: CGRect? = nil) {
        self.windowTitles = windowTitles
        self.displaysByUUID = displaysByUUID
        self.displaysByID = displaysByID
        self.mainDisplay = mainDisplay
    }

    static func live() -> WorkspaceAvailability {
        var titles: [String: [String]] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isTerminated {
            guard let bundleID = app.bundleIdentifier else { continue }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &ref) == .success,
                  let windows = ref as? [AXUIElement] else { continue }
            titles[bundleID] = windows.map { window in
                var titleRef: CFTypeRef?
                AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef)
                return (titleRef as? String) ?? ""
            }
        }

        var byUUID: [String: CGRect] = [:]
        var byID: [String: CGRect] = [:]
        var main: CGRect?
        for screen in NSScreen.screens {
            let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
                as? CGDirectDisplayID) ?? 0
            byID[String(describing: number)] = screen.visibleFrame
            if let uuid = WorkspaceSnapshot.displayUUID(for: number) {
                byUUID[uuid] = screen.visibleFrame
            }
            if number == CGMainDisplayID() {
                main = screen.visibleFrame
            }
        }
        if main == nil {
            main = NSScreen.screens.first?.visibleFrame
        }
        return WorkspaceAvailability(windowTitles: titles,
                                     displaysByUUID: byUUID,
                                     displaysByID: byID,
                                     mainDisplay: main)
    }
}

/// Deterministic result of matching saved windows to currently available
/// windows. The manager only needs to apply the entries and report the rest.
struct WorkspaceRestorePlan: Equatable {
    struct Entry: Equatable {
        var saved: WorkspaceWindow
        var windowIndex: Int
        var target: CGRect
        var displayFrame: CGRect
    }

    var entries: [Entry] = []
    var unavailableApps: [String] = []
    var missingWindows: Int = 0
    var unavailableDisplays: Int = 0
}

enum WorkspaceRestorePlanner {

    static func plan(profile: WorkspaceProfile,
                     availability: WorkspaceAvailability) -> WorkspaceRestorePlan {
        var result = WorkspaceRestorePlan()
        var usedIndices: [String: Set<Int>] = [:]

        for saved in profile.windows where !saved.bundleID.isEmpty {
            guard let titles = availability.windowTitles[saved.bundleID], !titles.isEmpty else {
                if !result.unavailableApps.contains(saved.bundleID) {
                    result.unavailableApps.append(saved.bundleID)
                }
                continue
            }

            var used = usedIndices[saved.bundleID, default: []]
            let unused = titles.indices.filter { !used.contains($0) }
            let index: Int?
            if let title = saved.title, !title.isEmpty,
               let exact = unused.first(where: { titles[$0] == title }) {
                index = exact
            } else if unused.contains(saved.windowIndex) {
                index = saved.windowIndex
            } else {
                index = unused.first
            }
            guard let index else {
                result.missingWindows += 1
                continue
            }
            used.insert(index)
            usedIndices[saved.bundleID] = used

            guard let resolved = resolveDisplay(for: saved, availability: availability) else {
                result.missingWindows += 1
                continue
            }
            if resolved.fallback { result.unavailableDisplays += 1 }
            let display = resolved.frame
            result.entries.append(WorkspaceRestorePlan.Entry(
                saved: saved,
                windowIndex: index,
                target: saved.rect(in: display),
                displayFrame: display))
        }
        return result
    }

    /// Returns the display frame to use and whether the saved display was
    /// missing (so the caller can report a fallback instead of hiding it).
    private static func resolveDisplay(for saved: WorkspaceWindow,
                                       availability: WorkspaceAvailability)
        -> (frame: CGRect, fallback: Bool)? {
        if let uuid = saved.displayUUID, let frame = availability.displaysByUUID[uuid] {
            return (frame, false)
        }
        if let id = saved.displayID, let frame = availability.displaysByID[id] {
            return (frame, false)
        }
        let hadSavedDisplay = saved.displayUUID != nil || saved.displayID != nil
        guard let main = availability.mainDisplay else { return nil }
        return (main, hadSavedDisplay)
    }
}
