import AppKit
import XCTest
@testable import Ngotak

final class ConfigPersistenceTests: XCTestCase {

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NgotakConfig-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func write(_ json: String, to directory: URL) throws {
        try Data(json.utf8).write(to: directory.appendingPathComponent("config.json"))
    }

    func testLegacyReticleGridValueMigratesInsteadOfResettingConfig() throws {
        let directory = try temporaryDirectory()
        try write(#"{"reticleGrid":"Quarters (4×1)","gap":42}"#, to: directory)

        let store = ConfigStore(baseDirectory: directory)

        XCTAssertEqual(store.config.reticleGrid, .quarters)
        XCTAssertEqual(store.config.gap, 42)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(files.contains { $0.hasPrefix("config.json.corrupt-") })
    }

    func testCorruptConfigIsQuarantinedAndDefaultsAreLoaded() throws {
        let directory = try temporaryDirectory()
        try write("not json", to: directory)

        let store = ConfigStore(baseDirectory: directory)

        XCTAssertEqual(store.config.gap, Config.makeDefault().gap)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(files.filter { $0.hasPrefix("config.json.corrupt-") }.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("config.json").path))
    }

    func testShortcutCollisionUsesEffectiveModifiers() throws {
        let directory = try temporaryDirectory()
        let store = ConfigStore(baseDirectory: directory)
        let combo = Shortcut(keyCode: 123, flags: [.control, .option], keyLabel: "←")
        XCTAssertTrue(store.setShortcut(combo, for: .leftHalf))

        // Imported JSON may still carry the Fn bit; it must not make the same
        // physical combo look different from the registered Carbon hotkey.
        let rawModifiers = UInt(NSEvent.ModifierFlags([.control, .option, .function]).rawValue)
        let json = "{\"keyCode\":123,\"modifiers\":\(rawModifiers),\"keyLabel\":\"←\"}"
        let imported = try JSONDecoder().decode(Shortcut.self, from: Data(json.utf8))
        XCTAssertEqual(imported.flags, [.control, .option])

        XCTAssertTrue(store.setShortcut(imported, for: .rightHalf))
        XCTAssertNil(store.shortcut(for: .leftHalf))
        XCTAssertEqual(store.shortcut(for: .rightHalf)?.keyCode, 123)
    }

    func testCapsLockIsNotPartOfMouseShortcutMatching() {
        let shortcut = Shortcut(keyCode: 0, flags: [.command, .capsLock],
                                keyLabel: "Mouse 3", mouseButton: 3)
        XCTAssertEqual(shortcut.flags, [.command])
        XCTAssertTrue(shortcut.hasRequiredModifier)
    }

    func testBareKeyShortcutRejectedUnlessAllowed() throws {
        let store = ConfigStore(baseDirectory: try temporaryDirectory())
        store.setShortcut(nil, for: .leftHalf)
        let bare = Shortcut(keyCode: 38, flags: [], keyLabel: "J")

        XCTAssertFalse(store.setShortcut(bare, for: .leftHalf))
        XCTAssertNil(store.shortcut(for: .leftHalf))

        store.update { $0.allowAnyShortcut = true }
        XCTAssertTrue(store.setShortcut(bare, for: .leftHalf))
        XCTAssertEqual(store.shortcut(for: .leftHalf)?.keyCode, 38)
    }

    func testLaunchAgentPlistRoundTripsTheExecutablePath() throws {
        let path = "/Applications/Ngotak.app/Contents/MacOS/Ngotak"
        let data = try PropertyListSerialization.data(
            fromPropertyList: LaunchAtLogin.agentPlist(executable: path),
            format: .xml, options: 0)
        XCTAssertEqual(LaunchAtLogin.executablePath(inAgentData: data), path)
        XCTAssertNil(LaunchAtLogin.executablePath(inAgentData: nil))
        XCTAssertNil(LaunchAtLogin.executablePath(inAgentData: Data("not plist".utf8)))
    }
}
