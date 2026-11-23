import XCTest
@testable import Ngotak

final class DisplayChangeTests: XCTestCase {

    func testAutoRestoreStrictness() {
        let layout: Set<String> = ["1", "2"]
        let connected: Set<String> = ["1", "2", "3"]

        XCTAssertFalse(AutoRestoreRule.matches(layoutDisplayIDs: layout,
                                               connectedDisplayIDs: connected,
                                               strictness: .exact))
        XCTAssertTrue(AutoRestoreRule.matches(layoutDisplayIDs: layout,
                                              connectedDisplayIDs: connected,
                                              strictness: .superset))
        XCTAssertTrue(AutoRestoreRule.matches(layoutDisplayIDs: layout,
                                              connectedDisplayIDs: connected,
                                              strictness: .any))

        XCTAssertFalse(AutoRestoreRule.matches(layoutDisplayIDs: layout,
                                               connectedDisplayIDs: ["3"],
                                               strictness: .any))
    }

    func testThrowNeverCrossesAPerpendicularDisplay() {
        let left = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let right = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let above = CGRect(x: 0, y: 800, width: 1000, height: 800)

        XCTAssertEqual(ThrowManager.destinationIndex(
            sourceFrame: left, velocity: CGVector(dx: 2000, dy: 10),
            screenFrames: [left, right, above]), 1)

        // A horizontal flick with only a display above must not throw upward.
        XCTAssertNil(ThrowManager.destinationIndex(
            sourceFrame: left, velocity: CGVector(dx: 2000, dy: 10),
            screenFrames: [left, above]))

        XCTAssertEqual(ThrowManager.destinationIndex(
            sourceFrame: above, velocity: CGVector(dx: 0, dy: -2000),
            screenFrames: [left, above]), 0)
    }

    func testThrowPicksNearestDisplayInFlickDirection() {
        let source = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let near = CGRect(x: 1000, y: 0, width: 800, height: 800)
        let far = CGRect(x: 1800, y: 0, width: 800, height: 800)

        XCTAssertEqual(ThrowManager.destinationIndex(
            sourceFrame: source, velocity: CGVector(dx: 900, dy: 0),
            screenFrames: [far, source, near]), 2)

        XCTAssertEqual(ThrowManager.destinationIndex(
            sourceFrame: near, velocity: CGVector(dx: -900, dy: 0),
            screenFrames: [far, source, near]), 1)
    }
}
