import AppKit
import CoreGraphics

/// Mission Control / Spaces integration.
///
/// macOS ships no public API for switching Spaces or moving a window to a
/// Space, so this uses the same private SkyLight (CGS) symbols that other
/// open-source window managers rely on. Everything is looked up dynamically
/// and callers fall back to `false` (and a beep) when a symbol is missing.
enum Spaces {
    typealias ConnectionID = UInt32
    typealias SpaceID = UInt64

    private typealias CopyManagedDisplaySpacesFn = @convention(c) (ConnectionID) -> CFArray?
    /// Verified ABI on macOS 27: (cid, mask, CFArray of NSNumber window ids).
    private typealias CopySpacesForWindowsFn = @convention(c) (ConnectionID, Int32, CFArray) -> CFArray?
    /// CFArray-of-NSNumber windows and CFArray-of-NSNumber space ids.
    private typealias SetWindowsInSpacesFn = @convention(c) (ConnectionID, CFArray, CFArray) -> Int32

    private static func loadSymbol(_ name: String) -> UnsafeMutableRawPointer? {
        if let handle = dlopen(nil, RTLD_NOW), let symbol = dlsym(handle, name) {
            return symbol
        }
        // CGS was renamed to SLS; newer macOS may export only from SkyLight.
        let skyLight = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        if let handle = dlopen(skyLight, RTLD_NOW), let symbol = dlsym(handle, name) {
            return symbol
        }
        return nil
    }

    // Private ABI is not guaranteed across macOS releases. Gate on the oldest
    // supported OS only; a missing/changed symbol is detected by the dlsym
    // lookups and a non-empty managed-spaces probe, not by a hardcoded range
    // (the old 13...27 ceiling silently disabled Spaces from macOS 28).
    private static let supportsPrivateABI =
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 13

    private static let connection: ConnectionID = {
        guard supportsPrivateABI else { return 0 }
        if let symbol = loadSymbol("CGSMainConnectionID") {
            let fn = unsafeBitCast(symbol, to: (@convention(c) () -> ConnectionID).self)
            return fn()
        }
        return 0
    }()

    private static func dynamicSymbol(_ name: String) -> UnsafeMutableRawPointer? {
        guard supportsPrivateABI else { return nil }
        return loadSymbol(name)
    }

    private static let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFn? =
        dynamicSymbol("CGSCopyManagedDisplaySpaces").map { unsafeBitCast($0, to: CopyManagedDisplaySpacesFn.self) }

    private static let copySpacesForWindows: CopySpacesForWindowsFn? =
        dynamicSymbol("CGSCopySpacesForWindows").map { unsafeBitCast($0, to: CopySpacesForWindowsFn.self) }

    private static let addWindowsToSpaces: SetWindowsInSpacesFn? =
        dynamicSymbol("CGSAddWindowsToSpaces").map { unsafeBitCast($0, to: SetWindowsInSpacesFn.self) }

    private static let removeWindowsFromSpaces: SetWindowsInSpacesFn? =
        dynamicSymbol("CGSRemoveWindowsFromSpaces").map { unsafeBitCast($0, to: SetWindowsInSpacesFn.self) }

    // MARK: Reading Spaces

    struct DisplaySpaces {
        /// The display's UUID string (or "Main" for the main display).
        let displayIdentifier: String
        let spaceIDs: [SpaceID]
        let currentSpaceID: SpaceID?
    }

    static func managedDisplaySpaces() -> [DisplaySpaces] {
        guard connection != 0,
              let raw = copyManagedDisplaySpaces?(connection),
              CFGetTypeID(raw) == CFArrayGetTypeID() else { return [] }
        var result: [DisplaySpaces] = []
        for case let entry as NSDictionary in raw as NSArray {
            guard CFGetTypeID(entry as CFTypeRef) == CFDictionaryGetTypeID(),
                  let identifier = entry["Display Identifier"] as? String else { continue }
            var spaceIDs: [SpaceID] = []
            if let spaces = entry["Spaces"] as? [[String: Any]] {
                for space in spaces {
                    if let number = space["id64"] as? NSNumber {
                        spaceIDs.append(number.uint64Value)
                    }
                }
            }
            var current: SpaceID?
            if let currentEntry = entry["Current Space"] as? [String: Any],
               let number = currentEntry["id64"] as? NSNumber {
                current = number.uint64Value
            }
            result.append(DisplaySpaces(displayIdentifier: identifier,
                                        spaceIDs: spaceIDs,
                                        currentSpaceID: current))
        }
        return result
    }

    /// UUID string for an NSScreen, matching the "Display Identifier" used by CGS.
    private static func uuid(for screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else {
            return nil
        }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Finds the display-spaces record that corresponds to `screen`, falling
    /// back to the first record (usually the main display).
    static func displaySpaces(for screen: NSScreen, in spaces: [DisplaySpaces]) -> DisplaySpaces? {
        if let uuid = uuid(for: screen) {
            if let match = spaces.first(where: {
                $0.displayIdentifier.compare(uuid, options: .caseInsensitive) == .orderedSame
            }) {
                return match
            }
        }
        if screen == NSScreen.screens.first {
            if let main = spaces.first(where: { $0.displayIdentifier == "Main" }) {
                return main
            }
            return spaces.first
        }
        // Secondary display with no UUID match: returning the first record
        // would move its window to the main display's Space and report success.
        return nil
    }

    static func spaces(for windowID: CGWindowID) -> [SpaceID] {
        guard connection != 0,
              let copy = copySpacesForWindows else { return [] }
        let windowArray = [NSNumber(value: windowID)] as CFArray
        guard let raw = copy(connection, 0x7, windowArray),
              CFGetTypeID(raw) == CFArrayGetTypeID() else { return [] }
        return (raw as NSArray).compactMap { ($0 as? NSNumber)?.uint64Value }
    }

    // MARK: Switching Spaces

    /// Switch to the next/previous Space with synthetic arrow-key events.
    /// Relies on the default Mission Control shortcuts (⌃← / ⌃→).
    @discardableResult
    static func switchSpace(step: Int) -> Bool {
        let keyCode: CGKeyCode = step >= 0 ? 124 : 123 // kVK_RightArrow / kVK_LeftArrow
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return false }
        for event in [down, up] {
            event.flags = .maskControl
            event.post(tap: .cghidEventTap)
        }
        return true
    }

    // MARK: Moving windows between Spaces

    /// Moves `windowID` into the space at `index` (0-based) on the display that
    /// contains `screen`. Returns true on success.
    @discardableResult
    static func moveWindow(windowID: CGWindowID, toSpaceIndex index: Int,
                           screen: NSScreen) -> Bool {
        guard connection != 0,
              let add = addWindowsToSpaces,
              let remove = removeWindowsFromSpaces else { return false }
        let all = managedDisplaySpaces()
        guard let display = displaySpaces(for: screen, in: all),
              index >= 0, index < display.spaceIDs.count else { return false }
        let target = display.spaceIDs[index]
        let windowArray = [NSNumber(value: windowID)] as CFArray
        let spaceArray = [NSNumber(value: target)] as CFArray
        guard add(connection, windowArray, spaceArray) == 0 else { return false }

        // Remove the window from other spaces on the same display.
        let currentSpaces = spaces(for: windowID).filter { $0 != target }
        if !currentSpaces.isEmpty {
            let others = currentSpaces.map { NSNumber(value: $0) } as CFArray
            guard remove(connection, windowArray, others) == 0 else {
                // Do not leave the window in both spaces when the second half
                // of the move fails. Best effort rollback of the add.
                _ = remove(connection, windowArray, spaceArray)
                return false
            }
        }
        return true
    }

    /// Moves `windowID` one space in the given direction on the window's display.
    @discardableResult
    static func moveWindowToAdjacentSpace(windowID: CGWindowID, step: Int,
                                          screen: NSScreen) -> Bool {
        let all = managedDisplaySpaces()
        guard let display = displaySpaces(for: screen, in: all), !display.spaceIDs.isEmpty else {
            return false
        }
        let currentID = spaces(for: windowID).first(where: { display.spaceIDs.contains($0) })
            ?? display.currentSpaceID
            ?? display.spaceIDs.first
        guard let currentID, let currentIndex = display.spaceIDs.firstIndex(of: currentID) else {
            return false
        }
        let target = currentIndex + step
        guard target >= 0, target < display.spaceIDs.count else { return false }
        return moveWindow(windowID: windowID, toSpaceIndex: target, screen: screen)
    }
}
