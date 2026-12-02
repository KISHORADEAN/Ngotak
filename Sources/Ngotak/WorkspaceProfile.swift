import AppKit
import Foundation

/// One saved window inside a workspace profile. Geometry is normalized
/// against the visible frame of the display it was captured on, so profiles
/// survive resolution changes. Titles are only a matching hint; bundle ID,
/// display and window order are the primary keys.
struct WorkspaceWindow: Codable, Equatable {
    var bundleID: String
    var appName: String?
    var title: String?
    var displayID: String?
    var displayUUID: String?
    var displayName: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var windowIndex: Int

    init(bundleID: String, appName: String? = nil, title: String? = nil,
         displayID: String? = nil, displayUUID: String? = nil, displayName: String? = nil,
         x: Double, y: Double, width: Double, height: Double, windowIndex: Int = 0) {
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.displayID = displayID
        self.displayUUID = displayUUID
        self.displayName = displayName
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.windowIndex = windowIndex
    }

    init(layoutWindow: LayoutWindow, displayUUID: String?) {
        self.init(bundleID: layoutWindow.bundleID,
                  appName: NSWorkspace.shared.runningApplications
                      .first { $0.bundleIdentifier == layoutWindow.bundleID }?
                      .localizedName,
                  title: layoutWindow.title,
                  displayID: layoutWindow.displayID,
                  displayUUID: displayUUID,
                  displayName: layoutWindow.displayName,
                  x: layoutWindow.x, y: layoutWindow.y,
                  width: layoutWindow.width, height: layoutWindow.height,
                  windowIndex: layoutWindow.windowIndex)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        guard !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .bundleID, in: c,
                debugDescription: "Workspace window bundleID must not be empty")
        }
        appName = try? c.decodeIfPresent(String.self, forKey: .appName)
        title = try? c.decodeIfPresent(String.self, forKey: .title)
        displayID = try? c.decodeIfPresent(String.self, forKey: .displayID)
        displayUUID = try? c.decodeIfPresent(String.self, forKey: .displayUUID)
        displayName = try? c.decodeIfPresent(String.self, forKey: .displayName)
        let decodedX = (try? c.decode(Double.self, forKey: .x)) ?? 0
        let decodedY = (try? c.decode(Double.self, forKey: .y)) ?? 0
        let decodedWidth = (try? c.decode(Double.self, forKey: .width)) ?? 0.5
        let decodedHeight = (try? c.decode(Double.self, forKey: .height)) ?? 0.5
        x = decodedX.isFinite ? decodedX : 0
        y = decodedY.isFinite ? decodedY : 0
        width = decodedWidth.isFinite ? min(max(decodedWidth, 0.02), 1) : 0.5
        height = decodedHeight.isFinite ? min(max(decodedHeight, 0.02), 1) : 0.5
        windowIndex = max(0, (try? c.decodeIfPresent(Int.self, forKey: .windowIndex)) ?? 0)
    }

    private enum CodingKeys: String, CodingKey {
        case bundleID, appName, title, displayID, displayUUID, displayName
        case x, y, width, height, windowIndex
    }

    func rect(in visibleFrame: CGRect) -> CGRect {
        WindowGeometry.clamp(WindowGeometry.denormalized(
            CGRect(x: x, y: y, width: width, height: height), in: visibleFrame),
            to: visibleFrame)
    }
}

struct WorkspaceProfile: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var windows: [WorkspaceWindow]
    var createdAt: Date
    var modifiedAt: Date
    var isBuiltIn: Bool

    init(id: UUID = UUID(), name: String, windows: [WorkspaceWindow] = [],
         createdAt: Date = Date(), modifiedAt: Date = Date(), isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.windows = windows
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.isBuiltIn = isBuiltIn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = ((try? c.decode(String.self, forKey: .name)) ?? "Workspace")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Workspace" }
        // Present-but-invalid window data must fail the load (and be
        // quarantined) rather than silently truncating on the next save.
        windows = try c.decode([WorkspaceWindow].self, forKey: .windows)
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        modifiedAt = (try? c.decode(Date.self, forKey: .modifiedAt)) ?? createdAt
        isBuiltIn = (try? c.decode(Bool.self, forKey: .isBuiltIn)) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, windows, createdAt, modifiedAt, isBuiltIn
    }

    var previewSummary: String {
        guard !windows.isEmpty else { return "Empty — save a workspace first." }
        let apps = Set(windows.map(\.bundleID)).count
        let displays = Set(windows.compactMap { $0.displayUUID ?? $0.displayID }).count
        let displayText = displays <= 1 ? "1 display" : "\(displays) displays"
        return "\(windows.count) window\(windows.count == 1 ? "" : "s") · \(apps) app\(apps == 1 ? "" : "s") · \(displayText)"
    }

    /// Starter profiles. They are seeded only on first launch; deleting or
    /// renaming them is respected and never re-seeded.
    static func builtInProfiles() -> [WorkspaceProfile] {
        func window(_ bundleID: String, _ name: String,
                    _ x: Double, _ y: Double,
                    _ width: Double, _ height: Double,
                    _ index: Int) -> WorkspaceWindow {
            WorkspaceWindow(bundleID: bundleID, appName: name,
                            x: x, y: y, width: width, height: height,
                            windowIndex: index)
        }
        return [
            WorkspaceProfile(name: "Coding", windows: [
                window("com.microsoft.VSCode", "VS Code", 0, 0, 0.65, 1, 0),
                window("com.apple.Terminal", "Terminal", 0.65, 0, 0.35, 1, 0)
            ], isBuiltIn: true),
            WorkspaceProfile(name: "Research", windows: [
                window("com.apple.Safari", "Safari", 0, 0, 0.70, 1, 0),
                window("com.apple.Notes", "Notes", 0.70, 0, 0.30, 1, 0)
            ], isBuiltIn: true),
            WorkspaceProfile(name: "Productivity", windows: [
                window("com.apple.mail", "Mail", 0, 0, 0.60, 1, 0),
                window("com.apple.iCal", "Calendar", 0.60, 0, 0.40, 1, 0)
            ], isBuiltIn: true),
            WorkspaceProfile(name: "Meeting", windows: [
                window("us.zoom.xos", "Zoom", 0, 0, 0.70, 1, 0),
                window("com.apple.Notes", "Notes", 0.70, 0, 0.30, 1, 0)
            ], isBuiltIn: true),
            WorkspaceProfile(name: "Custom", windows: [], isBuiltIn: true)
        ]
    }
}
