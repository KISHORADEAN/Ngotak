import AppKit
import ApplicationServices

/// One window inside a saved layout. Geometry is normalized against the
/// visible frame of the display it was captured on.
struct LayoutWindow: Codable, Equatable {
    var bundleID: String
    var title: String
    var appWindowTitle: String  // Full title for stronger matching
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var displayID: String?
    var displayName: String?
    var windowIndex: Int        // Order among app's windows
    var isMainWindow: Bool      // Whether this is the main/key window
    
    // Backward compatibility init
    init(bundleID: String, title: String, appWindowTitle: String? = nil, x: Double, y: Double, width: Double, height: Double, displayID: String?, displayName: String?, windowIndex: Int = 0, isMainWindow: Bool = false) {
        self.bundleID = bundleID
        self.title = title
        self.appWindowTitle = appWindowTitle ?? title
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.displayID = displayID
        self.displayName = displayName
        self.windowIndex = windowIndex
        self.isMainWindow = isMainWindow
    }
}

/// Per-app layout rules for customizing how an app's windows are restored.
struct AppLayoutRule: Codable, Equatable {
    var bundleID: String
    var size: CGSize?
    var position: CGPoint?
    var displayID: String?
    var shouldLaunch: Bool = false
    
    init(bundleID: String, size: CGSize? = nil, position: CGPoint? = nil, displayID: String? = nil, shouldLaunch: Bool = false) {
        self.bundleID = bundleID
        self.size = size
        self.position = position
        self.displayID = displayID
        self.shouldLaunch = shouldLaunch
    }
}

/// A saved window layout with support for per-display configurations and cycling.
struct WindowLayout: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var windows: [LayoutWindow]                    // Flat list for backward compat
    var perDisplayLayouts: [String: [LayoutWindow]]  // Keyed by display UUID
    var appRules: [String: AppLayoutRule]          // Keyed by bundleID
    var createdAt: Date
    var cycleIndex: Int = 0                        // For layout cycling
    
    // Backward compatibility init
    init(id: UUID, name: String, windows: [LayoutWindow], createdAt: Date) {
        self.id = id
        self.name = name
        self.windows = windows
        self.perDisplayLayouts = [:]
        self.appRules = [:]
        self.createdAt = createdAt
        self.cycleIndex = 0
    }
    
    // Full init
    init(id: UUID = UUID(), name: String, windows: [LayoutWindow], perDisplayLayouts: [String: [LayoutWindow]], appRules: [String: AppLayoutRule], createdAt: Date, cycleIndex: Int = 0) {
        self.id = id
        self.name = name
        self.windows = windows
        self.perDisplayLayouts = perDisplayLayouts
        self.appRules = appRules
        self.createdAt = createdAt
        self.cycleIndex = cycleIndex
    }
}

/// Auto-restore strictness level
enum AutoRestoreStrictness: String, Codable, CaseIterable {
    case exact = "Exact match"
    case superset = "Superset (connected ⊇ layout)"
    case any = "Any overlap"
    
    var displayName: String { rawValue }
}

/// Capture options for selective layout saving
struct CaptureOptions: Equatable {
    var currentAppOnly: Bool = false
    var currentDisplayOnly: Bool = false
    var specificAppBundleIDs: Set<String> = []
    var specificDisplayIDs: Set<String> = []
}

/// Saves the frames of all normal windows and restores them later, matching
/// applications by bundle identifier and windows by title.
final class LayoutStore {
    static let shared = LayoutStore()

    private(set) var layouts: [WindowLayout] = []
    var onChange: (() -> Void)?

    private let fileURL: URL
    private let windowManager: WindowManager
    
    // Auto-restore settings
    var autoRestoreStrictness: AutoRestoreStrictness = .superset
    var autoRestoreDebounceTimer: Timer?
    let autoRestoreDebounceInterval: TimeInterval = 2.0

    private init() {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ngotak", isDirectory: true)
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("layouts.json")
        windowManager = WindowManager()
        load()
        migrateLegacyLayouts()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([WindowLayout].self, from: data) else { return }
        layouts = decoded
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(layouts) {
            try? data.write(to: fileURL, options: .atomic)
        }
        onChange?()
    }
    
    private func migrateLegacyLayouts() {
        var needsPersist = false
        for i in layouts.indices {
            // Ensure perDisplayLayouts is populated from flat windows list
            if layouts[i].perDisplayLayouts.isEmpty && !layouts[i].windows.isEmpty {
                var perDisplay: [String: [LayoutWindow]] = [:]
                for window in layouts[i].windows {
                    let key = window.displayID ?? "unknown"
                    perDisplay[key, default: []].append(window)
                }
                layouts[i].perDisplayLayouts = perDisplay
                needsPersist = true
            }
            // Ensure windowIndex is set
            for appWindows in Dictionary(grouping: layouts[i].windows, by: { $0.bundleID }).values {
                let sorted = appWindows.sorted { $0.title < $1.title }
                for (index, window) in sorted.enumerated() {
                    if let idx = layouts[i].windows.firstIndex(where: {
                        $0.bundleID == window.bundleID && $0.title == window.title
                            && $0.displayID == window.displayID && $0.windowIndex != index
                    }) {
                        layouts[i].windows[idx].windowIndex = index
                        layouts[i].windows[idx].isMainWindow = (index == 0)
                        needsPersist = true
                    }
                }
            }
        }
        if needsPersist { persist() }
    }

    /// Capture windows with optional filtering
    @discardableResult
    func saveLayout(named name: String, options: CaptureOptions = CaptureOptions()) -> WindowLayout? {
        let windows = windowManager.captureWindows(options: options)
        guard !windows.isEmpty else { return nil }
        
        // Group by display
        var perDisplay: [String: [LayoutWindow]] = [:]
        for window in windows {
            let key = window.displayID ?? "unknown"
            perDisplay[key, default: []].append(window)
        }
        
        // Assign windowIndex per app
        var indexedWindows = windows
        for appWindows in Dictionary(grouping: windows, by: { $0.bundleID }).values {
            let sorted = appWindows.sorted { $0.title < $1.title }
            for (index, window) in sorted.enumerated() {
                if let idx = indexedWindows.firstIndex(where: {
                    $0.bundleID == window.bundleID && $0.title == window.title
                        && $0.displayID == window.displayID && $0.windowIndex != index
                }) {
                    indexedWindows[idx].windowIndex = index
                    indexedWindows[idx].isMainWindow = (index == 0)
                }
            }
        }
        
        let layout = WindowLayout(
            id: UUID(),
            name: name.isEmpty ? "Layout \(layouts.count + 1)" : name,
            windows: indexedWindows,
            perDisplayLayouts: perDisplay,
            appRules: [:],
            createdAt: Date()
        )
        layouts.append(layout)
        persist()
        return layout
    }

    func delete(_ layout: WindowLayout) {
        layouts.removeAll { $0.id == layout.id }
        persist()
    }

    func apply(_ layout: WindowLayout) {
        windowManager.apply(layout)
    }
    
    /// Apply layout for current display configuration only
    func applyForCurrentDisplays(_ layout: WindowLayout) {
        let connectedIDs = Set(windowManager.connectedDisplayIdentifiers())
        windowManager.apply(layout, forDisplays: connectedIDs)
    }

    /// Re-applies layouts whose displays match the connected set. Used after
    /// display reconfiguration; only layouts explicitly marked auto-restore.
    func restoreLayouts(forConnectedDisplays ids: Set<String>) {
        // Debounce rapid display changes
        autoRestoreDebounceTimer?.invalidate()
        autoRestoreDebounceTimer = Timer.scheduledTimer(withTimeInterval: autoRestoreDebounceInterval, repeats: false) { [weak self] _ in
            self?.performAutoRestore(for: ids)
        }
    }
    
    private func performAutoRestore(for ids: Set<String>) {
        for layout in layouts where layout.name.hasPrefix("[Auto] ") {
            let layoutDisplayIDs = Set(layout.windows.compactMap { $0.displayID })
            
            let shouldRestore: Bool
            switch autoRestoreStrictness {
            case .exact:
                shouldRestore = layoutDisplayIDs == ids
            case .superset:
                shouldRestore = layoutDisplayIDs.isSubset(of: ids)
            case .any:
                shouldRestore = !layoutDisplayIDs.isDisjoint(with: ids)
            }
            
            if shouldRestore {
                windowManager.apply(layout, forDisplays: ids)
            }
        }
    }
    
    /// Get layouts that match current display configuration for cycling
    func layoutsMatchingCurrentDisplays() -> [WindowLayout] {
        let connectedIDs = Set(windowManager.connectedDisplayIdentifiers())
        return layouts.filter { layout in
            let layoutDisplayIDs = Set(layout.windows.compactMap { $0.displayID })
            switch autoRestoreStrictness {
            case .exact:
                return layoutDisplayIDs == connectedIDs
            case .superset:
                return layoutDisplayIDs.isSubset(of: connectedIDs)
            case .any:
                return !layoutDisplayIDs.isDisjoint(with: connectedIDs)
            }
        }.sorted { $0.createdAt < $1.createdAt }
    }
    
    /// Cycle to next layout matching current displays
    func cycleLayoutNext() -> WindowLayout? {
        let matching = layoutsMatchingCurrentDisplays()
        guard !matching.isEmpty else { return nil }
        
        // Find current cycle index or start from 0
        var nextIndex = 0
        if let lastApplied = layouts.first(where: { $0.cycleIndex > 0 }),
           let currentIndex = matching.firstIndex(where: { $0.id == lastApplied.id }) {
            nextIndex = (currentIndex + 1) % matching.count
        }
        
        let nextLayout = matching[nextIndex]
        
        // Update cycle indices
        for i in layouts.indices {
            layouts[i].cycleIndex = (layouts[i].id == nextLayout.id) ? 1 : 0
        }
        persist()
        
        applyForCurrentDisplays(nextLayout)
        return nextLayout
    }
    
    /// Cycle to previous layout matching current displays
    func cycleLayoutPrevious() -> WindowLayout? {
        let matching = layoutsMatchingCurrentDisplays()
        guard !matching.isEmpty else { return nil }
        
        var prevIndex = matching.count - 1
        if let lastApplied = layouts.first(where: { $0.cycleIndex > 0 }),
           let currentIndex = matching.firstIndex(where: { $0.id == lastApplied.id }) {
            prevIndex = (currentIndex - 1 + matching.count) % matching.count
        }
        
        let prevLayout = matching[prevIndex]
        
        for i in layouts.indices {
            layouts[i].cycleIndex = (layouts[i].id == prevLayout.id) ? 1 : 0
        }
        persist()
        
        applyForCurrentDisplays(prevLayout)
        return prevLayout
    }
}
