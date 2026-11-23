import AppKit

/// Snapshot of the app context used by the recommendation engine. Only
/// bundle identifiers, activation counts and display counts are collected:
/// no window contents, keystrokes or screenshots.
struct ApplicationContext: Equatable {
    var frontmostBundleID: String?
    var runningBundleIDs: [String]
    var activationCounts: [String: Int]
    var displayCount: Int
    var capturedAt: Date

    init(frontmostBundleID: String? = nil,
         runningBundleIDs: [String] = [],
         activationCounts: [String: Int] = [:],
         displayCount: Int = 1,
         capturedAt: Date = Date()) {
        self.frontmostBundleID = frontmostBundleID
        self.runningBundleIDs = runningBundleIDs
        self.activationCounts = activationCounts
        self.displayCount = displayCount
        self.capturedAt = capturedAt
    }

    var runningSet: Set<String> { Set(runningBundleIDs) }

    func isRunning(_ bundleID: String) -> Bool {
        runningBundleIDs.contains(bundleID)
    }

    func activationCount(for bundleID: String) -> Int {
        activationCounts[bundleID] ?? 0
    }

    /// Most-used running bundle from `candidates`, falling back to the first
    /// running candidate (the group's declared order).
    func preferredBundle(in candidates: [String]) -> String? {
        let running = candidates.filter(isRunning)
        guard !running.isEmpty else { return nil }
        return running.max {
            let left = activationCount(for: $0)
            let right = activationCount(for: $1)
            return left == right ? $0 > $1 : left < right
        }
    }

    /// Frontmost app first, then the most-used apps, without duplicates.
    var orderedBundleIDs: [String] {
        var result: [String] = []
        if let frontmostBundleID, isRunning(frontmostBundleID) {
            result.append(frontmostBundleID)
        }
        let rest = runningBundleIDs
            .filter { !result.contains($0) }
            .sorted {
                let left = activationCount(for: $0)
                let right = activationCount(for: $1)
                return left == right ? $0 < $1 : left > right
            }
        result.append(contentsOf: rest)
        return result
    }

    /// One-shot snapshot for manual suggestions when monitoring is disabled.
    static func live() -> ApplicationContext {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let bundles = apps.compactMap(\.bundleIdentifier).sorted()
        return ApplicationContext(
            frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
            runningBundleIDs: bundles,
            activationCounts: [:],
            displayCount: NSScreen.screens.count)
    }
}

/// Event-driven application context monitor. It never polls: updates arrive
/// from NSWorkspace activation/launch/terminate notifications and display
/// reconfiguration. All callbacks and state are main-thread only.
final class ApplicationContextMonitor {
    static let shared = ApplicationContextMonitor()

    private(set) var context = ApplicationContext()
    var onChange: ((ApplicationContext) -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var activationCounts: [String: Int] = [:]
    private var started = false

    private init() {}

    var isRunning: Bool { started }

    func start() {
        guard !started else { return }
        started = true
        seedRunningApps()

        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleID = app.bundleIdentifier else { return }
                self?.activationCounts[bundleID, default: 0] += 1
                self?.publish()
            })
        for name in [NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.publish()
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
                self?.publish()
            })
        publish()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        activationCounts.removeAll()
        started = false
        context = ApplicationContext()
    }

    private func seedRunningApps() {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
        for app in apps {
            guard let bundleID = app.bundleIdentifier else { continue }
            activationCounts[bundleID] = max(activationCounts[bundleID] ?? 0, 1)
        }
    }

    private func publish() {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let bundles = apps.compactMap(\.bundleIdentifier).sorted()
        let running = Set(bundles)
        // Keep counts bounded and drop apps that are no longer running so the
        // signal reflects current work rather than months of history.
        activationCounts = activationCounts
            .filter { running.contains($0.key) }
            .mapValues { min($0, 999) }
        context = ApplicationContext(
            frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
            runningBundleIDs: bundles,
            activationCounts: activationCounts,
            displayCount: NSScreen.screens.count)
        onChange?(context)
    }
}
