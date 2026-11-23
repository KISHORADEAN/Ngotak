import AppKit
import ApplicationServices
import CoreGraphics

struct WorkspaceRestoreReport: Equatable {
    var applied: Int = 0
    var unavailableApps: [String] = []
    var missingWindows: Int = 0
    var unavailableDisplays: Int = 0
    var failedWindows: Int = 0
    var launchedApps: [String] = []

    var isComplete: Bool {
        unavailableApps.isEmpty && missingWindows == 0
            && unavailableDisplays == 0 && failedWindows == 0
    }

    var summary: String {
        var parts = ["Restored \(applied) window\(applied == 1 ? "" : "s")."]
        if !unavailableApps.isEmpty {
            parts.append("Not running: \(unavailableApps.joined(separator: ", ")).")
        }
        if missingWindows > 0 {
            parts.append("\(missingWindows) saved window\(missingWindows == 1 ? "" : "s") could not be matched.")
        }
        if unavailableDisplays > 0 {
            parts.append("\(unavailableDisplays) saved display\(unavailableDisplays == 1 ? "" : "s") not connected; used the main display.")
        }
        if failedWindows > 0 {
            parts.append("\(failedWindows) window\(failedWindows == 1 ? "" : "s") refused the new frame.")
        }
        if !launchedApps.isEmpty {
            parts.append("Launched \(launchedApps.joined(separator: ", ")); apply again once their windows appear.")
        }
        return parts.joined(separator: " ")
    }
}

/// Persistent workspace profiles. File I/O is isolated in WorkspacePersistence
/// and all Accessibility work is delegated to WindowManager.
final class WorkspaceManager {
    static let shared = WorkspaceManager()

    private(set) var profiles: [WorkspaceProfile] = []
    private(set) var launchMissingApps = false
    var onChange: (() -> Void)?

    private let persistence: WorkspacePersistence
    private let windowManager: WindowManager

    init(persistence: WorkspacePersistence = WorkspacePersistence(),
         windowManager: WindowManager = .shared,
         seedBuiltIns: Bool = true) {
        self.persistence = persistence
        self.windowManager = windowManager
        let file = persistence.load()
        profiles = file.profiles
        launchMissingApps = file.launchMissingApps
        if seedBuiltIns && !persistence.fileExists {
            profiles = WorkspaceProfile.builtInProfiles()
            persist()
        }
    }

    // MARK: Save / manage

    @discardableResult
    func saveCurrentWorkspace(named name: String) -> WorkspaceProfile? {
        let captured = windowManager.captureWindows()
        guard !captured.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = WorkspaceSnapshot.capture(
            name: uniqueName(trimmed.isEmpty ? "Workspace" : trimmed),
            windows: captured)
        profiles.append(profile)
        persist()
        return profile
    }

    func rename(_ profile: WorkspaceProfile, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[index].name = trimmed
        profiles[index].modifiedAt = Date()
        persist()
    }

    @discardableResult
    func duplicate(_ profile: WorkspaceProfile) -> WorkspaceProfile? {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return nil }
        var copy = profiles[index]
        copy.id = UUID()
        copy.name = uniqueName("\(profile.name) Copy")
        copy.createdAt = Date()
        copy.modifiedAt = copy.createdAt
        copy.isBuiltIn = false
        profiles.append(copy)
        persist()
        return copy
    }

    func delete(_ profile: WorkspaceProfile) {
        profiles.removeAll { $0.id == profile.id }
        persist()
    }

    func setLaunchMissingApps(_ enabled: Bool) {
        guard launchMissingApps != enabled else { return }
        launchMissingApps = enabled
        persist()
    }

    // MARK: Restore

    func apply(_ profile: WorkspaceProfile) -> WorkspaceRestoreReport {
        let windowsByBundle = accessibleWindows()
        let availability = makeAvailability(windowsByBundle: windowsByBundle)
        let plan = WorkspaceRestorePlanner.plan(profile: profile, availability: availability)

        var report = WorkspaceRestoreReport()
        report.unavailableApps = plan.unavailableApps
        report.missingWindows = plan.missingWindows
        report.unavailableDisplays = plan.unavailableDisplays

        if launchMissingApps {
            for bundleID in plan.unavailableApps {
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                    continue
                }
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = false
                NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in }
                report.launchedApps.append(appDisplayName(bundleID))
            }
        }

        for entry in plan.entries {
            guard let windows = windowsByBundle[entry.saved.bundleID],
                  entry.windowIndex < windows.count else {
                report.missingWindows += 1
                continue
            }
            let window = windows[entry.windowIndex]
            if windowManager.isFullScreenWindow(window) {
                report.failedWindows += 1
                continue
            }
            windowManager.apply(entry.target, to: window, animated: false)
            if let applied = windowManager.frame(of: window) {
                let cocoa = windowManager.cocoaRect(fromAX: applied)
                let matches = abs(cocoa.minX - entry.target.minX) < 3
                    && abs(cocoa.minY - entry.target.minY) < 3
                    && abs(cocoa.width - entry.target.width) < 3
                    && abs(cocoa.height - entry.target.height) < 3
                if matches {
                    report.applied += 1
                } else {
                    report.failedWindows += 1
                }
            } else {
                report.failedWindows += 1
            }
        }
        return report
    }

    func apply(_ suggestion: LayoutSuggestion) -> WorkspaceRestoreReport {
        let windows = suggestion.windows.map { window in
            WorkspaceWindow(bundleID: window.bundleID,
                            appName: window.appName,
                            x: window.x, y: window.y,
                            width: window.width, height: window.height,
                            windowIndex: 0)
        }
        return apply(WorkspaceProfile(name: suggestion.title, windows: windows))
    }

    // MARK: Import / export

    @discardableResult
    func importProfiles(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let file = try persistence.decode(data)
        var added = 0
        for var profile in file.profiles {
            if profiles.contains(where: { $0.id == profile.id }) {
                profile.id = UUID()
            }
            profile.name = uniqueName(profile.name)
            profile.isBuiltIn = false
            profile.modifiedAt = Date()
            profiles.append(profile)
            added += 1
        }
        if added > 0 { persist() }
        return added
    }

    func exportProfiles(to url: URL) throws {
        let data = try persistence.encode(
            WorkspaceFile(profiles: profiles, launchMissingApps: launchMissingApps))
        try data.write(to: url, options: .atomic)
    }

    // MARK: Helpers

    private func persist() {
        do {
            try persistence.save(WorkspaceFile(profiles: profiles,
                                               launchMissingApps: launchMissingApps))
            onChange?()
        } catch {
            print("Ngotak: workspaces save failed: \(error)")
        }
    }

    private func uniqueName(_ base: String) -> String {
        guard profiles.contains(where: { $0.name == base }) else { return base }
        var suffix = 2
        while profiles.contains(where: { $0.name == "\(base) \(suffix)" }) {
            suffix += 1
        }
        return "\(base) \(suffix)"
    }

    private func appDisplayName(_ bundleID: String) -> String {
        NSWorkspace.shared.runningApplications
            .first { $0.bundleIdentifier == bundleID }?
            .localizedName ?? bundleID
    }

    private func accessibleWindows() -> [String: [AXUIElement]] {
        var result: [String: [AXUIElement]] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isTerminated {
            guard let bundleID = app.bundleIdentifier, app.processIdentifier > 0 else { continue }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var ref: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &ref) == .success,
                  let windows = ref as? [AXUIElement] else { continue }
            result[bundleID] = windows.filter { !isMinimized($0) }
        }
        return result
    }

    private func isMinimized(_ window: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &ref) == .success,
              let minimized = ref as? Bool else { return false }
        return minimized
    }

    private func makeAvailability(windowsByBundle: [String: [AXUIElement]])
        -> WorkspaceAvailability {
        var titles: [String: [String]] = [:]
        for (bundleID, windows) in windowsByBundle {
            titles[bundleID] = windows.map { window in
                var ref: CFTypeRef?
                AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &ref)
                return (ref as? String) ?? ""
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
        if main == nil { main = NSScreen.screens.first?.visibleFrame }
        return WorkspaceAvailability(windowTitles: titles,
                                     displaysByUUID: byUUID,
                                     displaysByID: byID,
                                     mainDisplay: main)
    }
}
