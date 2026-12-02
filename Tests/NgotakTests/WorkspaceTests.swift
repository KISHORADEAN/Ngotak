import XCTest
@testable import Ngotak

final class WorkspaceTests: XCTestCase {

    private func window(_ bundleID: String, title: String? = nil,
                        index: Int = 0, displayUUID: String? = nil,
                        displayID: String? = nil,
                        x: Double = 0, y: Double = 0,
                        width: Double = 0.5, height: Double = 1) -> WorkspaceWindow {
        WorkspaceWindow(bundleID: bundleID, title: title,
                        displayID: displayID, displayUUID: displayUUID,
                        x: x, y: y, width: width, height: height,
                        windowIndex: index)
    }

    private func profile(_ windows: [WorkspaceWindow]) -> WorkspaceProfile {
        WorkspaceProfile(name: "Test", windows: windows)
    }

    func testBuiltInProfilesAreUniqueAndNamed() {
        let builtIns = WorkspaceProfile.builtInProfiles()
        XCTAssertEqual(builtIns.map(\.name), ["Coding", "Research", "Productivity",
                                              "Meeting", "Custom"])
        XCTAssertEqual(Set(builtIns.map(\.id)).count, builtIns.count)
        XCTAssertTrue(builtIns.allSatisfy(\.isBuiltIn))
    }

    func testPlannerMatchesTitlesBeforeIndices() {
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["Alpha", "Beta"]],
            displaysByUUID: ["D": CGRect(x: 0, y: 0, width: 1000, height: 800)],
            mainDisplay: CGRect(x: 0, y: 0, width: 1000, height: 800))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("app", title: "Beta", index: 0, displayUUID: "D")]),
            availability: availability)
        XCTAssertEqual(plan.entries.count, 1)
        XCTAssertEqual(plan.entries.first?.windowIndex, 1)
    }

    func testPlannerReportsMissingAppsAndWindows() {
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["Only"]],
            mainDisplay: CGRect(x: 0, y: 0, width: 100, height: 100))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([
                window("app", index: 0),
                window("app", index: 5),
                window("missing", index: 0)
            ]),
            availability: availability)
        XCTAssertEqual(plan.entries.count, 1)
        XCTAssertEqual(plan.unavailableApps, ["missing"])
        XCTAssertEqual(plan.missingWindows, 1)
    }

    func testPlannerNeverReusesOneWindow() {
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["Only"]],
            mainDisplay: CGRect(x: 0, y: 0, width: 100, height: 100))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("app", index: 0), window("app", index: 0)]),
            availability: availability)
        XCTAssertEqual(plan.entries.count, 1)
        XCTAssertEqual(plan.missingWindows, 1)
    }

    func testPlannerFallsBackToMainDisplayAndCountsIt() {
        let main = CGRect(x: 100, y: 50, width: 1200, height: 800)
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["W"]],
            mainDisplay: main)
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("app", displayUUID: "gone",
                                     x: 0.5, y: 0.5, width: 0.5, height: 0.5)]),
            availability: availability)
        XCTAssertEqual(plan.unavailableDisplays, 1)
        XCTAssertEqual(plan.entries.first?.target,
                       CGRect(x: 700, y: 450, width: 600, height: 400))
    }

    func testWindowFractionsAreClampedIntoScreen() {
        let screen = CGRect(x: -2000, y: -500, width: 1200, height: 800)
        let w = window("app", x: 1.5, y: -1, width: 2, height: 0.5)
        let rect = w.rect(in: screen)
        XCTAssertGreaterThanOrEqual(rect.minX, screen.minX)
        XCTAssertGreaterThanOrEqual(rect.minY, screen.minY)
        XCTAssertLessThanOrEqual(rect.maxX, screen.maxX)
        XCTAssertLessThanOrEqual(rect.maxY, screen.maxY)
    }

    func testPersistenceRoundTripsAndMigratesLegacyArray() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NgotakWorkspace-\(UUID().uuidString)", isDirectory: true)
        let persistence = WorkspacePersistence(baseDirectory: directory)
        let file = WorkspaceFile(profiles: [profile([window("app")])],
                                 launchMissingApps: true)
        try persistence.save(file)
        let loaded = persistence.load()
        XCTAssertEqual(loaded.version, WorkspaceFile.currentVersion)
        XCTAssertTrue(loaded.launchMissingApps)
        XCTAssertEqual(loaded.profiles.map(\.name), ["Test"])
        XCTAssertEqual(loaded.profiles.first?.windows.first?.bundleID, "app")

        let legacy = try JSONEncoder().encode([profile([window("legacy")])])
        let decoded = try persistence.decode(legacy)
        XCTAssertEqual(decoded.version, 0)
        XCTAssertEqual(decoded.profiles.first?.windows.first?.bundleID, "legacy")
        XCTAssertFalse(decoded.launchMissingApps)
    }

    func testCorruptFileIsQuarantinedInsteadOfOverwritten() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NgotakWorkspace-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("workspaces.json")
        try Data("not json".utf8).write(to: file)
        let persistence = WorkspacePersistence(baseDirectory: directory)
        let loaded = persistence.load()
        XCTAssertTrue(loaded.profiles.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let backups = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("workspaces.json.corrupt-") }
        XCTAssertEqual(backups.count, 1)
    }

    func testInvalidFractionsAreSanitizedOnDecode() throws {
        let json = #"{"bundleID":"app","x":0,"y":0,"width":-4,"height":0,"windowIndex":-3}"#
        let w = try JSONDecoder().decode(WorkspaceWindow.self, from: Data(json.utf8))
        XCTAssertEqual(w.width, 0.02)
        XCTAssertEqual(w.height, 0.02)
        XCTAssertEqual(w.windowIndex, 0)
    }

    private func persistenceDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NgotakWorkspace-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func testInvalidProfilePayloadIsQuarantinedNotEmpty() throws {
        let directory = try persistenceDirectory()
        let file = directory.appendingPathComponent("workspaces.json")
        try Data(#"{"version":1,"profiles":{}}"#.utf8).write(to: file)

        let loaded = WorkspacePersistence(baseDirectory: directory).load()

        XCTAssertTrue(loaded.profiles.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .contains { $0.hasPrefix("workspaces.json.corrupt-") })
    }

    func testInvalidWindowsPayloadIsQuarantined() throws {
        let directory = try persistenceDirectory()
        let file = directory.appendingPathComponent("workspaces.json")
        try Data(#"{"version":1,"profiles":[{"name":"W","windows":"x"}]}"#.utf8).write(to: file)

        let loaded = WorkspacePersistence(baseDirectory: directory).load()

        XCTAssertTrue(loaded.profiles.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .contains { $0.hasPrefix("workspaces.json.corrupt-") })
    }

    func testNewerWorkspaceVersionIsNotDowngraded() throws {
        let directory = try persistenceDirectory()
        let file = directory.appendingPathComponent("workspaces.json")
        try Data(#"{"version":2,"profiles":[]}"#.utf8).write(to: file)

        let loaded = WorkspacePersistence(baseDirectory: directory).load()

        XCTAssertTrue(loaded.profiles.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .contains { $0.hasPrefix("workspaces.json.corrupt-") })
    }

    func testPlannerPrefersUUIDOverDisplayID() {
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["W"]],
            displaysByUUID: ["uuid-b": CGRect(x: 500, y: 0, width: 500, height: 500)],
            displaysByID: ["7": CGRect(x: 0, y: 0, width: 500, height: 500)],
            mainDisplay: CGRect(x: 0, y: 0, width: 500, height: 500))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("app", displayUUID: "uuid-b", displayID: "7")]),
            availability: availability)
        XCTAssertEqual(plan.entries.first?.target.minX, 500)
        XCTAssertEqual(plan.unavailableDisplays, 0)
    }

    func testPlannerUsesDisplayIDWhenUUIDIsMissing() {
        let availability = WorkspaceAvailability(
            windowTitles: ["app": ["W"]],
            displaysByID: ["7": CGRect(x: 500, y: 0, width: 500, height: 500)],
            mainDisplay: CGRect(x: 0, y: 0, width: 500, height: 500))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("app", displayUUID: "gone", displayID: "7")]),
            availability: availability)
        XCTAssertEqual(plan.entries.first?.target.minX, 500)
        XCTAssertEqual(plan.unavailableDisplays, 0)
    }

    func testPlannerSkipsEntriesWithoutBundleID() {
        let availability = WorkspaceAvailability(
            windowTitles: ["": ["Ghost"]],
            mainDisplay: CGRect(x: 0, y: 0, width: 100, height: 100))
        let plan = WorkspaceRestorePlanner.plan(
            profile: profile([window("", title: "Ghost")]),
            availability: availability)
        XCTAssertTrue(plan.entries.isEmpty)
        XCTAssertTrue(plan.unavailableApps.isEmpty)
    }

    func testPersistenceRejectsWorkspaceWindowWithEmptyBundleID() throws {
        let invalid = WorkspaceFile(profiles: [profile([window("")])])
        let data = try JSONEncoder().encode(invalid)
        let persistence = WorkspacePersistence(baseDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true))

        XCTAssertThrowsError(try persistence.decode(data))
    }

    func testReportSummaryMentionsEveryProblem() {
        var report = WorkspaceRestoreReport()
        report.applied = 2
        report.unavailableApps = ["com.example.Missing"]
        report.missingWindows = 1
        report.failedWindows = 1
        XCTAssertFalse(report.isComplete)
        XCTAssertTrue(report.summary.contains("Restored 2 windows"))
        XCTAssertTrue(report.summary.contains("com.example.Missing"))
        XCTAssertTrue(report.summary.contains("refused"))
    }
}
