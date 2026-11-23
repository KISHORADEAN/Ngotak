import AppKit
import Carbon.HIToolbox

// MARK: - Chain State

struct ChainStage: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    
    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
    
    func rect(in visibleFrame: CGRect) -> CGRect {
        CGRect(x: visibleFrame.minX + visibleFrame.width * CGFloat(x),
               y: visibleFrame.minY + visibleFrame.height * CGFloat(y),
               width: visibleFrame.width * CGFloat(width),
               height: visibleFrame.height * CGFloat(height))
    }
    
    static func from(rect: CGRect, in visibleFrame: CGRect) -> ChainStage {
        ChainStage(x: Double((rect.minX - visibleFrame.minX) / visibleFrame.width),
                   y: Double((rect.minY - visibleFrame.minY) / visibleFrame.height),
                   width: Double(rect.width / visibleFrame.width),
                   height: Double(rect.height / visibleFrame.height))
    }
}

struct ChainState: Codable, Equatable {
    var action: String
    var stage: Int
    var stages: [ChainStage]
    var date: Date
    
    init(action: String, stage: Int = 0, stages: [ChainStage] = [], date: Date = Date()) {
        self.action = action
        self.stage = stage
        self.stages = stages
        self.date = date
    }
}

// MARK: - App Rules

struct AppRule: Codable, Equatable, Identifiable {
    var id: UUID
    var bundleID: String
    var appName: String
    var snapOnOpen: Bool
    var snapOnOpenAction: WindowAction?
    var snapOnOpenAreaID: UUID?
    var ignoreDragSnap: Bool
    var defaultSize: CGSize?  // normalized 0-1 or points
    var defaultPosition: CGPoint? // normalized 0-1
    var pinned: Bool

    init(id: UUID = UUID(),
         bundleID: String,
         appName: String,
         snapOnOpen: Bool = false,
         snapOnOpenAction: WindowAction? = nil,
         snapOnOpenAreaID: UUID? = nil,
         ignoreDragSnap: Bool = false,
         defaultSize: CGSize? = nil,
         defaultPosition: CGPoint? = nil,
         pinned: Bool = false) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.snapOnOpen = snapOnOpen
        self.snapOnOpenAction = snapOnOpenAction
        self.snapOnOpenAreaID = snapOnOpenAreaID
        self.ignoreDragSnap = ignoreDragSnap
        self.defaultSize = defaultSize
        self.defaultPosition = defaultPosition
        self.pinned = pinned
    }
}

// MARK: - Window actions

enum WindowAction: String, CaseIterable, Codable {
    // Halves & corners
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight

    // Size & position
    case maximize, almostMaximize, maximizeHeight, maximizeWidth
    case center, centerHalf, centerProminently, centerThreeFourths
    case reasonableSize, moveToCenter

    // Thirds
    case firstThird, centerThird, lastThird
    case firstTwoThirds, lastTwoThirds
    case topThird, middleThird, bottomThird
    case topTwoThirds, bottomTwoThirds
    case topLeftTwoThirds, topRightTwoThirds, bottomLeftTwoThirds, bottomRightTwoThirds

    // Fourths
    case firstFourth, secondFourth, thirdFourth, lastFourth

    // Sixths
    case topLeftSixth, topCenterSixth, topRightSixth
    case bottomLeftSixth, bottomCenterSixth, bottomRightSixth

    // Eighths
    case firstEighth, secondEighth, thirdEighth, fourthEighth
    case fifthEighth, sixthEighth, seventhEighth, lastEighth

    // Ninths
    case topLeftNinth, topNinth, topRightNinth
    case leftNinth, centerNinth, rightNinth
    case bottomLeftNinth, bottomNinth, bottomRightNinth

    // Fifths
    case firstFifth, secondFifth, thirdFifth, fourthFifth, lastFifth

    // Displays
    case nextDisplay, previousDisplay
    case moveToNextDisplay, moveToPreviousDisplay

    // Adjust
    case larger, smaller
    case moveLeft, moveRight, moveUp, moveDown
    case restore, toggleFullScreen

    // Window / app management
    case minimize, minimizeOthers, hideApp, unminimizeAll, cascade
    case pinWindow
    case stashLeft, stashRight, stashTop, stashBottom, unstashAll

    // Spaces (Mission Control)
    case nextSpace, previousSpace
    case moveWindowToNextSpace, moveWindowToPreviousSpace
    case moveWindowToSpace1, moveWindowToSpace2, moveWindowToSpace3, moveWindowToSpace4
    case moveWindowToSpace5, moveWindowToSpace6, moveWindowToSpace7, moveWindowToSpace8
    case moveWindowToSpace9, moveWindowToSpace10
    
    // Stash tabs (dynamic, generated per config)
    case stashLeftTab1, stashLeftTab2, stashLeftTab3
    case stashRightTab1, stashRightTab2, stashRightTab3
    case stashTopTab1, stashTopTab2, stashTopTab3
    case stashBottomTab1, stashBottomTab2, stashBottomTab3
    
    // Unstash specific tabs
    case unstashLeftTab1, unstashLeftTab2, unstashLeftTab3
    case unstashRightTab1, unstashRightTab2, unstashRightTab3
    case unstashTopTab1, unstashTopTab2, unstashTopTab3
    case unstashBottomTab1, unstashBottomTab2, unstashBottomTab3
    
    // Chain stages (dynamic, generated per config)
    case chainNext

    var title: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .maximize: return "Maximize"
        case .almostMaximize: return "Almost Maximize"
        case .maximizeHeight: return "Maximize Height"
        case .maximizeWidth: return "Maximize Width"
        case .center: return "Center"
        case .centerHalf: return "Center Half"
        case .centerProminently: return "Center Prominently"
        case .centerThreeFourths: return "Center Three Fourths"
        case .reasonableSize: return "Reasonable Size"
        case .moveToCenter: return "Move to Center"
        case .firstThird: return "First Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Last Third"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .topThird: return "Top Third"
        case .middleThird: return "Middle Third"
        case .bottomThird: return "Bottom Third"
        case .topTwoThirds: return "Top Two Thirds"
        case .bottomTwoThirds: return "Bottom Two Thirds"
        case .topLeftTwoThirds: return "Top Left Two Thirds"
        case .topRightTwoThirds: return "Top Right Two Thirds"
        case .bottomLeftTwoThirds: return "Bottom Left Two Thirds"
        case .bottomRightTwoThirds: return "Bottom Right Two Thirds"
        case .firstFourth: return "First Fourth"
        case .secondFourth: return "Second Fourth"
        case .thirdFourth: return "Third Fourth"
        case .lastFourth: return "Last Fourth"
        case .topLeftSixth: return "Top Left Sixth"
        case .topCenterSixth: return "Top Center Sixth"
        case .topRightSixth: return "Top Right Sixth"
        case .bottomLeftSixth: return "Bottom Left Sixth"
        case .bottomCenterSixth: return "Bottom Center Sixth"
        case .bottomRightSixth: return "Bottom Right Sixth"
        case .firstEighth: return "First Eighth"
        case .secondEighth: return "Second Eighth"
        case .thirdEighth: return "Third Eighth"
        case .fourthEighth: return "Fourth Eighth"
        case .fifthEighth: return "Fifth Eighth"
        case .sixthEighth: return "Sixth Eighth"
        case .seventhEighth: return "Seventh Eighth"
        case .lastEighth: return "Last Eighth"
        case .topLeftNinth: return "Top Left Ninth"
        case .topNinth: return "Top Ninth"
        case .topRightNinth: return "Top Right Ninth"
        case .leftNinth: return "Left Ninth"
        case .centerNinth: return "Center Ninth"
        case .rightNinth: return "Right Ninth"
        case .bottomLeftNinth: return "Bottom Left Ninth"
        case .bottomNinth: return "Bottom Ninth"
        case .bottomRightNinth: return "Bottom Right Ninth"
        case .firstFifth: return "First Fifth"
        case .secondFifth: return "Second Fifth"
        case .thirdFifth: return "Third Fifth"
        case .fourthFifth: return "Fourth Fifth"
        case .lastFifth: return "Last Fifth"
        case .nextDisplay: return "Next Display"
        case .previousDisplay: return "Previous Display"
        case .moveToNextDisplay: return "Move to Next Display"
        case .moveToPreviousDisplay: return "Move to Previous Display"
        case .larger: return "Larger"
        case .smaller: return "Smaller"
        case .moveLeft: return "Move Left"
        case .moveRight: return "Move Right"
        case .moveUp: return "Move Up"
        case .moveDown: return "Move Down"
        case .restore: return "Restore"
        case .toggleFullScreen: return "Toggle Full Screen"
        case .minimize: return "Minimize"
        case .minimizeOthers: return "Minimize Others"
        case .hideApp: return "Hide App"
        case .unminimizeAll: return "Unminimize All"
        case .cascade: return "Cascade Windows"
        case .pinWindow: return "Pin Window"
        case .stashLeft: return "Stash Left"
        case .stashRight: return "Stash Right"
        case .stashTop: return "Stash Top"
        case .stashBottom: return "Stash Bottom"
        case .unstashAll: return "Unstash All"
        case .stashLeftTab1: return "Stash Left → Tab 1"
        case .stashLeftTab2: return "Stash Left → Tab 2"
        case .stashLeftTab3: return "Stash Left → Tab 3"
        case .stashRightTab1: return "Stash Right → Tab 1"
        case .stashRightTab2: return "Stash Right → Tab 2"
        case .stashRightTab3: return "Stash Right → Tab 3"
        case .stashTopTab1: return "Stash Top → Tab 1"
        case .stashTopTab2: return "Stash Top → Tab 2"
        case .stashTopTab3: return "Stash Top → Tab 3"
        case .stashBottomTab1: return "Stash Bottom → Tab 1"
        case .stashBottomTab2: return "Stash Bottom → Tab 2"
        case .stashBottomTab3: return "Stash Bottom → Tab 3"
        case .unstashLeftTab1: return "Unstash Left → Tab 1"
        case .unstashLeftTab2: return "Unstash Left → Tab 2"
        case .unstashLeftTab3: return "Unstash Left → Tab 3"
        case .unstashRightTab1: return "Unstash Right → Tab 1"
        case .unstashRightTab2: return "Unstash Right → Tab 2"
        case .unstashRightTab3: return "Unstash Right → Tab 3"
        case .unstashTopTab1: return "Unstash Top → Tab 1"
        case .unstashTopTab2: return "Unstash Top → Tab 2"
        case .unstashTopTab3: return "Unstash Top → Tab 3"
        case .unstashBottomTab1: return "Unstash Bottom → Tab 1"
        case .unstashBottomTab2: return "Unstash Bottom → Tab 2"
        case .unstashBottomTab3: return "Unstash Bottom → Tab 3"
        case .chainNext: return "Next Chain Stage"
        case .nextSpace: return "Next Space"
        case .previousSpace: return "Previous Space"
        case .moveWindowToNextSpace: return "Move Window to Next Space"
        case .moveWindowToPreviousSpace: return "Move Window to Previous Space"
        case .moveWindowToSpace1: return "Move Window to Space 1"
        case .moveWindowToSpace2: return "Move Window to Space 2"
        case .moveWindowToSpace3: return "Move Window to Space 3"
        case .moveWindowToSpace4: return "Move Window to Space 4"
        case .moveWindowToSpace5: return "Move Window to Space 5"
        case .moveWindowToSpace6: return "Move Window to Space 6"
        case .moveWindowToSpace7: return "Move Window to Space 7"
        case .moveWindowToSpace8: return "Move Window to Space 8"
        case .moveWindowToSpace9: return "Move Window to Space 9"
        case .moveWindowToSpace10: return "Move Window to Space 10"
        }
    }

    var category: ActionCategory {
        switch self {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf: return .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .corners
        case .maximize, .almostMaximize, .maximizeHeight, .maximizeWidth,
             .center, .centerHalf, .centerProminently, .centerThreeFourths,
             .reasonableSize, .moveToCenter: return .sizePosition
        case .firstThird, .centerThird, .lastThird,
             .firstTwoThirds, .lastTwoThirds,
             .topThird, .middleThird, .bottomThird,
             .topTwoThirds, .bottomTwoThirds,
             .topLeftTwoThirds, .topRightTwoThirds, .bottomLeftTwoThirds, .bottomRightTwoThirds:
            return .thirds
        case .firstFourth, .secondFourth, .thirdFourth, .lastFourth: return .fourths
        case .topLeftSixth, .topCenterSixth, .topRightSixth,
             .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth: return .sixths
        case .firstEighth, .secondEighth, .thirdEighth, .fourthEighth,
             .fifthEighth, .sixthEighth, .seventhEighth, .lastEighth: return .eighths
        case .topLeftNinth, .topNinth, .topRightNinth,
             .leftNinth, .centerNinth, .rightNinth,
             .bottomLeftNinth, .bottomNinth, .bottomRightNinth: return .ninths
        case .firstFifth, .secondFifth, .thirdFifth, .fourthFifth, .lastFifth: return .fifths
        case .nextDisplay, .previousDisplay, .moveToNextDisplay, .moveToPreviousDisplay: return .displays
        case .nextSpace, .previousSpace,
             .moveWindowToNextSpace, .moveWindowToPreviousSpace,
             .moveWindowToSpace1, .moveWindowToSpace2, .moveWindowToSpace3, .moveWindowToSpace4,
             .moveWindowToSpace5, .moveWindowToSpace6, .moveWindowToSpace7, .moveWindowToSpace8,
             .moveWindowToSpace9, .moveWindowToSpace10: return .spaces
        case .restore, .larger, .smaller, .moveLeft, .moveRight, .moveUp, .moveDown,
             .toggleFullScreen: return .adjust
        case .minimize, .minimizeOthers, .hideApp, .unminimizeAll, .cascade, .pinWindow,
             .stashLeft, .stashRight, .stashTop, .stashBottom, .unstashAll,
             .stashLeftTab1, .stashLeftTab2, .stashLeftTab3,
             .stashRightTab1, .stashRightTab2, .stashRightTab3,
             .stashTopTab1, .stashTopTab2, .stashTopTab3,
             .stashBottomTab1, .stashBottomTab2, .stashBottomTab3,
             .unstashLeftTab1, .unstashLeftTab2, .unstashLeftTab3,
             .unstashRightTab1, .unstashRightTab2, .unstashRightTab3,
             .unstashTopTab1, .unstashTopTab2, .unstashTopTab3,
             .unstashBottomTab1, .unstashBottomTab2, .unstashBottomTab3,
             .chainNext: return .window
        }
    }

    static let controlOption: NSEvent.ModifierFlags = [.control, .option]

    private static func make(_ keyCode: UInt16, _ label: String,
                             _ extra: NSEvent.ModifierFlags = []) -> Shortcut {
        Shortcut(keyCode: keyCode,
                 flags: WindowAction.controlOption.union(extra),
                 keyLabel: label)
    }

    /// Default shortcut set, modelled after the familiar Rectangle layout.
    var defaultShortcut: Shortcut? {
        switch self {
        case .leftHalf: return Self.make(123, "←")
        case .rightHalf: return Self.make(124, "→")
        case .topHalf: return Self.make(126, "↑")
        case .bottomHalf: return Self.make(125, "↓")
        case .topLeft: return Self.make(32, "U")
        case .topRight: return Self.make(34, "I")
        case .bottomLeft: return Self.make(38, "J")
        case .bottomRight: return Self.make(40, "K")
        case .maximize: return Self.make(36, "↩")
        case .almostMaximize: return Self.make(46, "M")
        case .maximizeHeight, .maximizeWidth: return nil
        case .center: return Self.make(8, "C")
        case .centerHalf: return Self.make(2, "D")
        case .centerProminently: return Self.make(35, "P")
        case .firstThird: return Self.make(18, "1")
        case .centerThird: return Self.make(19, "2")
        case .lastThird: return Self.make(20, "3")
        case .firstTwoThirds: return Self.make(4, "H")
        case .lastTwoThirds: return Self.make(5, "G")
        case .firstFourth: return Self.make(21, "4")
        case .secondFourth: return Self.make(23, "5")
        case .thirdFourth: return Self.make(22, "6")
        case .lastFourth: return Self.make(26, "7")
        case .restore: return Self.make(51, "⌫")
        case .nextDisplay: return Self.make(124, "→", [.command])
        case .previousDisplay: return Self.make(123, "←", [.command])
        case .larger: return Self.make(24, "=")
        case .smaller: return Self.make(27, "-")
        case .moveLeft: return Self.make(123, "←", [.shift])
        case .moveRight: return Self.make(124, "→", [.shift])
        case .moveUp: return Self.make(126, "↑", [.shift])
        case .moveDown: return Self.make(125, "↓", [.shift])
        case .toggleFullScreen: return nil
        case .stashLeft: return Self.make(0, "A") // A
        case .stashRight: return Self.make(1, "S") // S
        case .stashTop: return Self.make(17, "T") // T
        case .stashBottom: return Self.make(11, "B") // B
        case .stashLeftTab1: return Self.make(0, "A", [.shift])
        case .stashLeftTab2: return Self.make(1, "S", [.shift])
        case .stashLeftTab3: return Self.make(2, "D", [.shift])
        case .stashRightTab1: return Self.make(0, "A", [.command])
        case .stashRightTab2: return Self.make(1, "S", [.command])
        case .stashRightTab3: return Self.make(2, "D", [.command])
        case .stashTopTab1: return Self.make(12, "Q", [.shift])
        case .stashTopTab2: return Self.make(13, "W", [.shift])
        case .stashTopTab3: return Self.make(14, "E", [.shift])
        case .stashBottomTab1: return Self.make(12, "Q", [.command])
        case .stashBottomTab2: return Self.make(13, "W", [.command])
        case .stashBottomTab3: return Self.make(14, "E", [.command])
        case .unstashAll: return Self.make(4, "H", [.shift])
        case .chainNext: return Self.make(36, "↩", [.shift])
        default: return nil
        }
    }
}

enum ActionCategory: String, CaseIterable {
    case halves = "Halves"
    case corners = "Corners"
    case sizePosition = "Size & Position"
    case thirds = "Thirds"
    case fourths = "Fourths"
    case sixths = "Sixths"
    case eighths = "Eighths"
    case ninths = "Ninths"
    case fifths = "Fifths"
    case displays = "Displays"
    case spaces = "Spaces"
    case adjust = "Adjust"
    case window = "Window"

    var actions: [WindowAction] {
        WindowAction.allCases.filter { $0.category == self }
    }
}

// MARK: - Shortcut

struct Shortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt
    var keyLabel: String
    var mouseButton: Int? // nil = keyboard, 1=left, 2=right, 3=middle, 4=button4, 5=button5...

    /// Only these modifiers participate in matching. Caps Lock and the Fn bit
    /// are device flags; keeping them meant a ⌘-click binding stopped matching
    /// the moment Caps Lock was on.
    static let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    init(keyCode: UInt16, flags: NSEvent.ModifierFlags, keyLabel: String, mouseButton: Int? = nil) {
        self.keyCode = keyCode
        self.modifiers = flags.intersection(Self.relevantModifiers).rawValue
        self.keyLabel = keyLabel
        self.mouseButton = mouseButton
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try container.decode(UInt16.self, forKey: .keyCode)
        modifiers = (try container.decodeIfPresent(UInt.self, forKey: .modifiers) ?? 0)
            & Self.relevantModifiers.rawValue
        keyLabel = try container.decodeIfPresent(String.self, forKey: .keyLabel) ?? ""
        mouseButton = try container.decodeIfPresent(Int.self, forKey: .mouseButton)
    }

    private enum CodingKeys: String, CodingKey {
        case keyCode, modifiers, keyLabel, mouseButton
    }

    var flags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiers)
    }

    var hasRequiredModifier: Bool {
        // Mouse button shortcuts don't need keyboard modifiers
        if mouseButton != nil { return true }
        return !flags.intersection([.control, .option, .command, .shift]).isEmpty
    }

    var isFunctionKey: Bool {
        let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109,
                                         103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
        return functionKeys.contains(keyCode)
    }

    var carbonModifiers: UInt32 {
        var value: UInt32 = 0
        if flags.contains(.command) { value |= UInt32(cmdKey) }
        if flags.contains(.option) { value |= UInt32(optionKey) }
        if flags.contains(.control) { value |= UInt32(controlKey) }
        if flags.contains(.shift) { value |= UInt32(shiftKey) }
        return value
    }

    var displayString: String {
        if let mouseButton = mouseButton {
            var text = ""
            if flags.contains(.control) { text += "⌃" }
            if flags.contains(.option) { text += "⌥" }
            if flags.contains(.shift) { text += "⇧" }
            if flags.contains(.command) { text += "⌘" }
            let buttonName: String
            switch mouseButton {
            case 1: buttonName = "Mouse 1"
            case 2: buttonName = "Mouse 2"
            case 3: buttonName = "Mouse 3"
            case 4: buttonName = "Mouse 4"
            case 5: buttonName = "Mouse 5"
            default: buttonName = "Mouse \(mouseButton)"
            }
            return text + buttonName
        }
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        return text + keyLabel
    }
}

// MARK: - Snap areas

enum SnapOrientation: String, Codable, CaseIterable {
    case any = "Any"
    case landscape = "Landscape"
    case portrait = "Portrait"

    var title: String { rawValue }
}

/// Reticle grid modes.
enum ReticleGrid: String, CaseIterable, Codable {
    case off = "Off"
    case areasOnly = "Custom Areas Only"
    case grid2x2 = "2×2 Grid"
    case grid3x3 = "3×3 Grid"
    case quarters = "Quarters (4 × 1)"
    case all = "All Grids + Areas"

    var title: String { rawValue }

    /// 1.2 wrote "Quarters (4×1)" (no spaces). Decoding it as unknown threw and
    /// quarantined the whole config, resetting every setting on upgrade.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "Quarters (4×1)" {
            self = .quarters
            return
        }
        guard let value = ReticleGrid(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: try decoder.singleValueContainer(),
                debugDescription: "Unknown reticle grid '\(raw)'")
        }
        self = value
    }
}

enum SidebarPosition: String, Codable, CaseIterable {
    case left = "Left"
    case right = "Right"

    var title: String { rawValue }
}

/// Menu bar icon rendering: monochrome template or filled accent color.
enum MenuBarIconStyle: String, Codable, CaseIterable {
    case template = "Monochrome"
    case accent = "Accent Color"

    var title: String { rawValue }
}

/// A user-defined drop target. Coordinates are normalized (0…1) inside the
/// screen's visible frame, with the origin at the bottom-left.
struct SnapArea: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    /// `nil`/empty matches every display, `"main"` only the main display,
    /// otherwise the display's `CGDirectDisplayID`.
    var displayID: String?
    var orientation: SnapOrientation

    init(id: UUID = UUID(), name: String, x: Double, y: Double,
         width: Double, height: Double,
         displayID: String? = nil, orientation: SnapOrientation = .any) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.displayID = displayID
        self.orientation = orientation
    }

    /// Imported/hand-edited JSON can carry out-of-range fractions; clamp on
    /// decode so one bad value cannot poison every save (NaN would make
    /// JSONEncoder throw and silently kill persistence).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        x = min(max(try c.decode(Double.self, forKey: .x), 0), 1)
        y = min(max(try c.decode(Double.self, forKey: .y), 0), 1)
        width = min(max(try c.decode(Double.self, forKey: .width), 0.02), 1)
        height = min(max(try c.decode(Double.self, forKey: .height), 0.02), 1)
        if x + width > 1 { width = 1 - x }
        if y + height > 1 { height = 1 - y }
        displayID = try c.decodeIfPresent(String.self, forKey: .displayID)
        orientation = (try? c.decode(SnapOrientation.self, forKey: .orientation)) ?? .any
    }

    func rect(in visibleFrame: CGRect) -> CGRect {
        CGRect(x: visibleFrame.minX + visibleFrame.width * CGFloat(x),
               y: visibleFrame.minY + visibleFrame.height * CGFloat(y),
               width: visibleFrame.width * CGFloat(width),
               height: visibleFrame.height * CGFloat(height))
    }

    func contains(_ point: CGPoint, in visibleFrame: CGRect) -> Bool {
        rect(in: visibleFrame).insetBy(dx: -2, dy: -2).contains(point)
    }
}

// MARK: - Magnetic Snap

/// Magnetic Snap behavior. Additive config — old configs decode unchanged.
/// Clamp-on-decode (no throws) like SnapArea.
struct MagneticSnapConfig: Codable, Equatable {
    var enabled: Bool = false
    var displayEdgeDistance: Double = 24
    var windowDistance: Double = 32
    var strength: Double = 0.65
    var animate: Bool = true
    var showIndicator: Bool = true
    var includeCenters: Bool = true
    var excludeFixedSizeWindows: Bool = true
    var excludedApps: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? false
        displayEdgeDistance = Self.clampDistance(
            (try? c.decode(Double.self, forKey: .displayEdgeDistance)) ?? 24)
        windowDistance = Self.clampDistance(
            (try? c.decode(Double.self, forKey: .windowDistance)) ?? 32)
        strength = Self.clamp01((try? c.decode(Double.self, forKey: .strength)) ?? 0.65)
        animate = (try? c.decode(Bool.self, forKey: .animate)) ?? true
        showIndicator = (try? c.decode(Bool.self, forKey: .showIndicator)) ?? true
        includeCenters = (try? c.decode(Bool.self, forKey: .includeCenters)) ?? true
        excludeFixedSizeWindows = (try? c.decode(Bool.self, forKey: .excludeFixedSizeWindows)) ?? true
        excludedApps = (try? c.decode([String].self, forKey: .excludedApps)) ?? []
    }

    private static func clampDistance(_ value: Double) -> Double {
        guard value.isFinite else { return 24 }
        return min(max(value, 4), 200)
    }

    private static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0.65 }
        return min(max(value, 0), 1)
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, displayEdgeDistance, windowDistance, strength
        case animate, showIndicator, includeCenters, excludeFixedSizeWindows, excludedApps
    }
}

// MARK: - Configuration

struct Config: Codable {
    var shortcuts: [String: Shortcut]
    var dragToSnapEnabled: Bool
    var dragModifiers: UInt
    var dragWithoutModifier: Bool
    var gap: Double
    var useUniformGaps: Bool
    var gapLeft: Double
    var gapRight: Double
    var gapTop: Double
    var gapBottom: Double
    var gapNotch: Double
    var gapsApplyToMaximize: Bool
    var launchAtLogin: Bool
    var cycleHalfSizes: Bool
    var moveCursorWithWindow: Bool
    var allowAnyShortcut: Bool
    var doubleClickTitleBar: Bool
    var ignoredApps: [String]
    var snapAreas: [SnapArea]
    var reticleEnabled: Bool
    var reticleGrid: ReticleGrid
    var reticleRequiresModifier: Bool
    var reticleOpacity: Double
    var stashTabsPerSide: Int
    var repetitionStages: [String: [ChainStage]]

    // Throw settings
    var throwEnabled: Bool
    var throwVelocityThreshold: Double
    var longThrowModifier: Bool
    var throwHaptic: Bool
    // Todo Mode
    var todoModeEnabled: Bool
    var todoSidebarPosition: SidebarPosition
    var todoSidebarWidth: Double
    var todoAutoHideStashed: Bool

    // App rules
    var appRules: [AppRule]

    // Displays
    var treatAllDisplaysAsOne: Bool

    // Animations
    var moveAnimationsEnabled: Bool
    var moveAnimationDuration: Double

    // Menu bar icon
    var hideMenuBarIcon: Bool
    var menuBarIconStyle: MenuBarIconStyle
    var menuBarIconSize: Double

    // Mouse triggers
    var mouseTriggersEnabled: Bool
    var rightClickTriggerEnabled: Bool
    var modifierOnlyEnabled: Bool
    var modifierOnlyDelay: Double
    var modifierOnlyTriggers: [String: String]

    // Magnetic Snap
    var magneticSnap: MagneticSnapConfig

    // Local intelligence (recommendation-only)
    var intelligence: IntelligenceSettings

    static func defaultShortcuts() -> [String: Shortcut] {
        var shortcuts: [String: Shortcut] = [:]
        for action in WindowAction.allCases {
            if let shortcut = action.defaultShortcut {
                shortcuts[action.rawValue] = shortcut
            }
        }
        return shortcuts
    }

    static func defaultRepetitionStages() -> [String: [ChainStage]] {
        [:]
    }

    static func makeDefault() -> Config {
        Config(shortcuts: defaultShortcuts(),
               dragToSnapEnabled: true,
               dragModifiers: WindowAction.controlOption.rawValue,
               dragWithoutModifier: true,
               gap: 0,
               useUniformGaps: true,
               gapLeft: 0,
               gapRight: 0,
               gapTop: 0,
               gapBottom: 0,
               gapNotch: 0,
               gapsApplyToMaximize: false,
               launchAtLogin: false,
               cycleHalfSizes: true,
               moveCursorWithWindow: true,
               allowAnyShortcut: false,
               doubleClickTitleBar: false,
               ignoredApps: [],
               snapAreas: [],
               reticleEnabled: false,
               reticleGrid: .all,
               reticleRequiresModifier: true,
               reticleOpacity: 0.6,
               stashTabsPerSide: 3,
               repetitionStages: Self.defaultRepetitionStages(),
               throwEnabled: true,
               throwVelocityThreshold: 1500,
               longThrowModifier: true,
               throwHaptic: true,
               todoModeEnabled: false,
               todoSidebarPosition: .right,
               todoSidebarWidth: 280,
               todoAutoHideStashed: true,
               treatAllDisplaysAsOne: false,
               moveAnimationsEnabled: true,
               moveAnimationDuration: 0.2,
               hideMenuBarIcon: false,
               menuBarIconStyle: .template,
               menuBarIconSize: 16,
               appRules: [],
               mouseTriggersEnabled: false,
               rightClickTriggerEnabled: false,
               modifierOnlyEnabled: false,
               modifierOnlyDelay: 0.35,
               modifierOnlyTriggers: [:],
               magneticSnap: MagneticSnapConfig(),
               intelligence: IntelligenceSettings())
    }

    init(shortcuts: [String: Shortcut], dragToSnapEnabled: Bool, dragModifiers: UInt,
         dragWithoutModifier: Bool, gap: Double, useUniformGaps: Bool,
         gapLeft: Double, gapRight: Double, gapTop: Double, gapBottom: Double,
         gapNotch: Double, gapsApplyToMaximize: Bool, launchAtLogin: Bool,
         cycleHalfSizes: Bool, moveCursorWithWindow: Bool, allowAnyShortcut: Bool,
         doubleClickTitleBar: Bool, ignoredApps: [String], snapAreas: [SnapArea],
         reticleEnabled: Bool = false, reticleGrid: ReticleGrid = .all,
         reticleRequiresModifier: Bool = true, reticleOpacity: Double = 0.6,
         stashTabsPerSide: Int = 3,
         repetitionStages: [String: [ChainStage]] = [:],
         throwEnabled: Bool = true, throwVelocityThreshold: Double = 1500,
         longThrowModifier: Bool = true, throwHaptic: Bool = true,
         todoModeEnabled: Bool = false, todoSidebarPosition: SidebarPosition = .right,
         todoSidebarWidth: Double = 280, todoAutoHideStashed: Bool = true,
         treatAllDisplaysAsOne: Bool = false,
         moveAnimationsEnabled: Bool = true,
         moveAnimationDuration: Double = 0.2,
         hideMenuBarIcon: Bool = false,
         menuBarIconStyle: MenuBarIconStyle = .template,
         menuBarIconSize: Double = 16,
         appRules: [AppRule] = [],
         mouseTriggersEnabled: Bool = false, rightClickTriggerEnabled: Bool = false,
         modifierOnlyEnabled: Bool = false, modifierOnlyDelay: Double = 0.35,
         modifierOnlyTriggers: [String: String] = [:],
         magneticSnap: MagneticSnapConfig = MagneticSnapConfig(),
         intelligence: IntelligenceSettings = IntelligenceSettings()) {
        self.shortcuts = shortcuts
        self.dragToSnapEnabled = dragToSnapEnabled
        self.dragModifiers = dragModifiers
        self.dragWithoutModifier = dragWithoutModifier
        self.gap = gap
        self.useUniformGaps = useUniformGaps
        self.gapLeft = gapLeft
        self.gapRight = gapRight
        self.gapTop = gapTop
        self.gapBottom = gapBottom
        self.gapNotch = gapNotch
        self.gapsApplyToMaximize = gapsApplyToMaximize
        self.launchAtLogin = launchAtLogin
        self.cycleHalfSizes = cycleHalfSizes
        self.moveCursorWithWindow = moveCursorWithWindow
        self.allowAnyShortcut = allowAnyShortcut
        self.doubleClickTitleBar = doubleClickTitleBar
        self.ignoredApps = ignoredApps
        self.snapAreas = snapAreas
        self.reticleEnabled = reticleEnabled
        self.reticleGrid = reticleGrid
        self.reticleRequiresModifier = reticleRequiresModifier
        self.reticleOpacity = reticleOpacity
        self.stashTabsPerSide = max(1, min(stashTabsPerSide, 3))
        self.repetitionStages = repetitionStages
        self.throwEnabled = throwEnabled
        self.throwVelocityThreshold = throwVelocityThreshold
        self.longThrowModifier = longThrowModifier
        self.throwHaptic = throwHaptic
        self.todoModeEnabled = todoModeEnabled
        self.todoSidebarPosition = todoSidebarPosition
        self.todoSidebarWidth = todoSidebarWidth
        self.todoAutoHideStashed = todoAutoHideStashed
        self.treatAllDisplaysAsOne = treatAllDisplaysAsOne
        self.moveAnimationsEnabled = moveAnimationsEnabled
        self.moveAnimationDuration = moveAnimationDuration
        self.hideMenuBarIcon = hideMenuBarIcon
        self.menuBarIconStyle = menuBarIconStyle
        self.menuBarIconSize = menuBarIconSize
        self.appRules = appRules
        self.mouseTriggersEnabled = mouseTriggersEnabled
        self.rightClickTriggerEnabled = rightClickTriggerEnabled
        self.modifierOnlyEnabled = modifierOnlyEnabled
        self.modifierOnlyDelay = modifierOnlyDelay
        self.modifierOnlyTriggers = modifierOnlyTriggers
        self.magneticSnap = magneticSnap
        self.intelligence = intelligence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        shortcuts = try container.decodeIfPresent([String: Shortcut].self, forKey: .shortcuts)
            ?? Config.defaultShortcuts()
        dragToSnapEnabled = try container.decodeIfPresent(Bool.self, forKey: .dragToSnapEnabled) ?? true
        dragModifiers = try container.decodeIfPresent(UInt.self, forKey: .dragModifiers)
            ?? WindowAction.controlOption.rawValue
        dragWithoutModifier = try container.decodeIfPresent(Bool.self, forKey: .dragWithoutModifier) ?? true
        gap = try container.decodeIfPresent(Double.self, forKey: .gap) ?? 0
        useUniformGaps = try container.decodeIfPresent(Bool.self, forKey: .useUniformGaps) ?? true
        gapLeft = try container.decodeIfPresent(Double.self, forKey: .gapLeft) ?? gap
        gapRight = try container.decodeIfPresent(Double.self, forKey: .gapRight) ?? gap
        gapTop = try container.decodeIfPresent(Double.self, forKey: .gapTop) ?? gap
        gapBottom = try container.decodeIfPresent(Double.self, forKey: .gapBottom) ?? gap
        gapNotch = try container.decodeIfPresent(Double.self, forKey: .gapNotch) ?? 0
        gapsApplyToMaximize = try container.decodeIfPresent(Bool.self, forKey: .gapsApplyToMaximize) ?? false
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        cycleHalfSizes = try container.decodeIfPresent(Bool.self, forKey: .cycleHalfSizes) ?? true
        moveCursorWithWindow = try container.decodeIfPresent(Bool.self, forKey: .moveCursorWithWindow) ?? true
        allowAnyShortcut = try container.decodeIfPresent(Bool.self, forKey: .allowAnyShortcut) ?? false
        doubleClickTitleBar = try container.decodeIfPresent(Bool.self, forKey: .doubleClickTitleBar) ?? false
        ignoredApps = try container.decodeIfPresent([String].self, forKey: .ignoredApps) ?? []
        snapAreas = try container.decodeIfPresent([SnapArea].self, forKey: .snapAreas) ?? []
        reticleEnabled = try container.decodeIfPresent(Bool.self, forKey: .reticleEnabled) ?? false
        reticleGrid = try container.decodeIfPresent(ReticleGrid.self, forKey: .reticleGrid) ?? .all
        reticleRequiresModifier = try container.decodeIfPresent(Bool.self, forKey: .reticleRequiresModifier) ?? true
        reticleOpacity = try container.decodeIfPresent(Double.self, forKey: .reticleOpacity) ?? 0.6
        stashTabsPerSide = try container.decodeIfPresent(Int.self, forKey: .stashTabsPerSide) ?? 3
        repetitionStages = try container.decodeIfPresent([String: [ChainStage]].self, forKey: .repetitionStages) ?? [:]
        throwEnabled = try container.decodeIfPresent(Bool.self, forKey: .throwEnabled) ?? true
        throwVelocityThreshold = try container.decodeIfPresent(Double.self, forKey: .throwVelocityThreshold) ?? 1500
        longThrowModifier = try container.decodeIfPresent(Bool.self, forKey: .longThrowModifier) ?? true
        throwHaptic = try container.decodeIfPresent(Bool.self, forKey: .throwHaptic) ?? true
        todoModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .todoModeEnabled) ?? false
        todoSidebarPosition = try container.decodeIfPresent(SidebarPosition.self, forKey: .todoSidebarPosition) ?? .right
        todoSidebarWidth = try container.decodeIfPresent(Double.self, forKey: .todoSidebarWidth) ?? 280
        todoAutoHideStashed = try container.decodeIfPresent(Bool.self, forKey: .todoAutoHideStashed) ?? true
        treatAllDisplaysAsOne = try container.decodeIfPresent(Bool.self, forKey: .treatAllDisplaysAsOne) ?? false
        moveAnimationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .moveAnimationsEnabled) ?? true
        moveAnimationDuration = try container.decodeIfPresent(Double.self, forKey: .moveAnimationDuration) ?? 0.2
        hideMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .hideMenuBarIcon) ?? false
        menuBarIconStyle = try container.decodeIfPresent(MenuBarIconStyle.self, forKey: .menuBarIconStyle) ?? .template
        menuBarIconSize = try container.decodeIfPresent(Double.self, forKey: .menuBarIconSize) ?? 16
        appRules = try container.decodeIfPresent([AppRule].self, forKey: .appRules) ?? []
        mouseTriggersEnabled = try container.decodeIfPresent(Bool.self, forKey: .mouseTriggersEnabled) ?? false
        rightClickTriggerEnabled = try container.decodeIfPresent(Bool.self, forKey: .rightClickTriggerEnabled) ?? false
        modifierOnlyEnabled = try container.decodeIfPresent(Bool.self, forKey: .modifierOnlyEnabled) ?? false
        modifierOnlyDelay = try container.decodeIfPresent(Double.self, forKey: .modifierOnlyDelay) ?? 0.35
        modifierOnlyTriggers = try container.decodeIfPresent([String: String].self, forKey: .modifierOnlyTriggers) ?? [:]
        magneticSnap = (try? container.decode(MagneticSnapConfig.self, forKey: .magneticSnap)) ?? MagneticSnapConfig()
        intelligence = (try? container.decode(IntelligenceSettings.self, forKey: .intelligence)) ?? IntelligenceSettings()

        // Imported/hand-edited configs may hold out-of-range or NaN values;
        // clamp here so one bad number cannot silently kill every later save.
        gap = max(0, min(gap, 200))
        gapLeft = max(0, gapLeft); gapRight = max(0, gapRight)
        gapTop = max(0, gapTop); gapBottom = max(0, gapBottom)
        gapNotch = max(0, gapNotch)
        stashTabsPerSide = max(1, min(stashTabsPerSide, 3))
        throwVelocityThreshold = max(0, throwVelocityThreshold)
        todoSidebarWidth = max(120, min(todoSidebarWidth, 600))
        reticleOpacity = max(0, min(reticleOpacity, 1))
        moveAnimationDuration = max(0, moveAnimationDuration)
        menuBarIconSize = max(10, min(menuBarIconSize, 28))
        modifierOnlyDelay = max(0, modifierOnlyDelay)
        if !Double(gap).isFinite || !Double(throwVelocityThreshold).isFinite
            || !Double(todoSidebarWidth).isFinite || !Double(reticleOpacity).isFinite
            || !Double(moveAnimationDuration).isFinite || !Double(menuBarIconSize).isFinite
            || !Double(modifierOnlyDelay).isFinite {
            throw DecodingError.dataCorrupted(
                .init(codingPath: container.codingPath, debugDescription: "Non-finite numeric value in config"))
        }
    }

    /// Effective inset for each edge (already halved so neighbouring windows
    /// sit the configured distance apart).
    var effectiveInsets: (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) {
        if useUniformGaps {
            let half = CGFloat(gap) / 2
            return (half, half, half, half)
        }
        return (CGFloat(gapLeft) / 2, CGFloat(gapRight) / 2,
                CGFloat(gapTop) / 2, CGFloat(gapBottom) / 2)
    }
}

final class ConfigStore {
    static let shared = ConfigStore()

    private(set) var config: Config
    var onChange: (() -> Void)?

    private let fileURL: URL
    private var onChangeWorkItem: DispatchWorkItem?
    /// Set when an unreadable config could not be moved aside. Saving would
    /// overwrite the only recoverable copy, so writes are refused for the session.
    private var readOnly = false

    private convenience init() {
        self.init(baseDirectory: nil)
    }

    /// Injectable base directory so tests can use an isolated store.
    init(baseDirectory: URL?) {
        let fileManager = FileManager.default
        let base = baseDirectory ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ngotak", isDirectory: true)
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true,
                                         attributes: [.posixPermissions: 0o700])
        fileURL = base.appendingPathComponent("config.json")

        guard fileManager.fileExists(atPath: fileURL.path) else {
            config = Config.makeDefault()
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            config = try JSONDecoder().decode(Config.self, from: data)
        } catch {
            // Corrupt or unreadable config: keep it for recovery instead of
            // letting the next save overwrite the only copy with defaults.
            let bak = fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
            do {
                try fileManager.moveItem(at: fileURL, to: bak)
                print("Ngotak: config.json was unreadable; moved to \(bak.lastPathComponent) and reset to defaults")
            } catch {
                readOnly = true
                print("Ngotak: config.json was unreadable and could not be preserved; automatic saves disabled")
            }
            config = Config.makeDefault()
        }
    }

    deinit {
        onChangeWorkItem?.cancel()
    }

    func shortcut(for action: WindowAction) -> Shortcut? {
        config.shortcuts[action.rawValue]
    }

    /// Returns false (and stores nothing) for keyboard shortcuts that could
    /// never register as global hotkeys — bare keys without modifiers, except
    /// function keys and when allowAnyShortcut is on, both of which
    /// HotKeyManager can register.
    @discardableResult
    func setShortcut(_ shortcut: Shortcut?, for action: WindowAction) -> Bool {
        if let shortcut, shortcut.mouseButton == nil,
           !shortcut.hasRequiredModifier, !shortcut.isFunctionKey,
           !config.allowAnyShortcut {
            return false
        }
        if let shortcut {
            // A key combination can only belong to one action. Compare the
            // modifiers Carbon actually registers (Caps Lock/Fn are ignored)
            // and treat same-button mouse bindings as collisions even when a
            // stale keyCode differs.
            for (key, existing) in config.shortcuts where key != action.rawValue {
                let collides: Bool
                if let button = shortcut.mouseButton {
                    collides = existing.mouseButton == button
                        && existing.carbonModifiers == shortcut.carbonModifiers
                } else {
                    collides = existing.mouseButton == nil
                        && existing.keyCode == shortcut.keyCode
                        && existing.carbonModifiers == shortcut.carbonModifiers
                }
                if collides { config.shortcuts[key] = nil }
            }
        }
        config.shortcuts[action.rawValue] = shortcut
        save()
        return true
    }

    func update(_ body: (inout Config) -> Void) {
        body(&config)
        save()
    }

    func replace(with newConfig: Config) {
        config = newConfig
        save()
    }

    func resetShortcuts() {
        config.shortcuts = Config.makeDefault().shortcuts
        save()
    }

    func isIgnored(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return config.ignoredApps.contains(bundleID)
    }

    func addSnapArea(_ area: SnapArea) {
        config.snapAreas.append(area)
        save()
    }

    func save() {
        guard !readOnly else {
            print("Ngotak: config save skipped — previous file could not be preserved")
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(config)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                                   ofItemAtPath: fileURL.path)
            // slider drags save per tick; coalesce observers
            onChangeWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.onChange?()
            }
            onChangeWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        } catch {
            // Never pretend a failed save happened: no onChange, loud signal.
            print("Ngotak: config save failed: \(error)")
        }
    }
}

// MARK: - Key labels

enum KeyLabel {
    private static let special: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "Home", 116: "PgUp", 119: "End", 121: "PgDn",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"
    ]

    static func label(for event: NSEvent) -> String {
        if let special = special[event.keyCode] {
            return special
        }
        if let characters = event.charactersIgnoringModifiers, !characters.isEmpty {
            let trimmed = characters.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return "Space" }
            return trimmed.uppercased()
        }
        return "Key \(event.keyCode)"
    }
}
