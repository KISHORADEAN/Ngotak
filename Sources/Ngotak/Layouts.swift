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

    /// Fields added after the first release must not make older layout files
    /// undecodable — synthesized Decodable would throw and `load()` would
    /// silently drop every saved layout.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        title = try c.decode(String.self, forKey: .title)
        appWindowTitle = try c.decodeIfPresent(String.self, forKey: .appWindowTitle) ?? title
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        width = try c.decode(Double.self, forKey: .width)
        height = try c.decode(Double.self, forKey: .height)
        // Hand-edited/corrupt files must not carry NaN into AX or the UI.
        if !x.isFinite { x = 0 }
        if !y.isFinite { y = 0 }
        width = width.isFinite ? max(min(width, 2), 0.05) : 0.5
        height = height.isFinite ? max(min(height, 2), 0.05) : 0.5
        displayID = try c.decodeIfPresent(String.self, forKey: .displayID)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        windowIndex = try c.decodeIfPresent(Int.self, forKey: .windowIndex) ?? 0
        isMainWindow = try c.decodeIfPresent(Bool.self, forKey: .isMainWindow) ?? false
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

    /// Same backward-compatibility rule as `LayoutWindow`: older files lack
    /// the per-display and cycle fields; decode must not throw.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        windows = try c.decode([LayoutWindow].self, forKey: .windows)
        perDisplayLayouts = try c.decodeIfPresent([String: [LayoutWindow]].self, forKey: .perDisplayLayouts) ?? [:]
        appRules = try c.decodeIfPresent([String: AppLayoutRule].self, forKey: .appRules) ?? [:]
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        cycleIndex = try c.decodeIfPresent(Int.self, forKey: .cycleIndex) ?? 0
    }
}

/// Auto-restore strictness level
enum AutoRestoreStrictness: String, Codable, CaseIterable {
    case exact = "Exact match"
    case superset = "Superset (connected ⊇ layout)"
    case any = "Any overlap"
    
    var displayName: String { rawValue }
}

/// Pure display-set match used by both auto-restore and layout cycling.
enum AutoRestoreRule {
    static func matches(layoutDisplayIDs: Set<String>,
                        connectedDisplayIDs: Set<String>,
                        strictness: AutoRestoreStrictness) -> Bool {
        switch strictness {
        case .exact:
            return layoutDisplayIDs == connectedDisplayIDs
        case .superset:
            return layoutDisplayIDs.isSubset(of: connectedDisplayIDs)
        case .any:
            return !layoutDisplayIDs.isDisjoint(with: connectedDisplayIDs)
        }
    }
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
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true,
                                         attributes: [.posixPermissions: 0o700])
        fileURL = base.appendingPathComponent("layouts.json")
        windowManager = WindowManager.shared
        load()
        migrateLegacyLayouts()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            layouts = try JSONDecoder().decode([WindowLayout].self, from: data)
        } catch {
            // Keep the unreadable file for recovery instead of overwriting it.
            let bak = fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.moveItem(at: fileURL, to: bak)
            print("Ngotak: layouts.json was unreadable; moved to \(bak.lastPathComponent)")
            layouts = []
        }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(layouts)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                                   ofItemAtPath: fileURL.path)
            onChange?()
        } catch {
            print("Ngotak: layouts save failed: \(error)")
        }
    }
    
    private func migrateLegacyLayouts() {
        var needsPersist = false
        for i in layouts.indices {
            var windows = layouts[i].windows
            for indices in Dictionary(grouping: windows.indices,
                                      by: { windows[$0].bundleID }).values {
                let sorted = indices.sorted { windows[$0].title < windows[$1].title }
                for (index, j) in sorted.enumerated()
                where windows[j].windowIndex != index || windows[j].isMainWindow != (index == 0) {
                    windows[j].windowIndex = index
                    windows[j].isMainWindow = (index == 0)
                }
            }
            let perDisplay = Dictionary(grouping: windows,
                                        by: { $0.displayID ?? "unknown" })
            if windows != layouts[i].windows || layouts[i].perDisplayLayouts != perDisplay {
                layouts[i].windows = windows
                layouts[i].perDisplayLayouts = perDisplay
                needsPersist = true
            }
        }
        if needsPersist { persist() }
    }

    /// Capture windows with optional filtering
    @discardableResult
    func saveLayout(named name: String, options: CaptureOptions = CaptureOptions()) -> WindowLayout? {
        let windows = windowManager.captureWindows(options: options)
        guard !windows.isEmpty else { return nil }

        // Assign windowIndex per app via direct index assignment (no title
        // search): the old firstIndex(where:) predicate could not match
        // index 0 and hit the wrong window on duplicate titles.
        var indexedWindows = windows
        for indices in Dictionary(grouping: windows.indices,
                                  by: { windows[$0].bundleID }).values {
            let sorted = indices.sorted { windows[$0].title < windows[$1].title }
            for (index, i) in sorted.enumerated() {
                indexedWindows[i].windowIndex = index
                indexedWindows[i].isMainWindow = (index == 0)
            }
        }

        let baseName = name.isEmpty ? "Layout \(layouts.count + 1)" : name
        var candidate: String
        if layouts.contains(where: { $0.name == baseName }) {
            var suffix = 2
            repeat { candidate = "\(baseName) \(suffix)"; suffix += 1 }
            while layouts.contains(where: { $0.name == candidate })
        } else {
            candidate = baseName
        }

        // Group by display, after index assignment so the two storages agree.
        var perDisplay: [String: [LayoutWindow]] = [:]
        for window in indexedWindows {
            let key = window.displayID ?? "unknown"
            perDisplay[key, default: []].append(window)
        }

        let layout = WindowLayout(
            id: UUID(),
            name: candidate,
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
            if AutoRestoreRule.matches(layoutDisplayIDs: layoutDisplayIDs,
                                       connectedDisplayIDs: ids,
                                       strictness: autoRestoreStrictness) {
                windowManager.apply(layout, forDisplays: ids)
            }
        }
    }
    
    /// Get layouts that match current display configuration for cycling
    func layoutsMatchingCurrentDisplays() -> [WindowLayout] {
        let connectedIDs = Set(windowManager.connectedDisplayIdentifiers())
        return layouts.filter { layout in
            let layoutDisplayIDs = Set(layout.windows.compactMap { $0.displayID })
            return AutoRestoreRule.matches(layoutDisplayIDs: layoutDisplayIDs,
                                           connectedDisplayIDs: connectedIDs,
                                           strictness: autoRestoreStrictness)
        }.sorted { $0.createdAt < $1.createdAt }
    }
    
    /// Cycle to next layout matching current displays
    func cycleLayoutNext() -> WindowLayout? {
        let matching = layoutsMatchingCurrentDisplays()
        guard !matching.isEmpty else { return nil }
        
        // Find current cycle index or start from 0
        var nextIndex = 0
        if let lastApplied = matching.first(where: { $0.cycleIndex > 0 }),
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
        if let lastApplied = matching.first(where: { $0.cycleIndex > 0 }),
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
