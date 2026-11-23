import XCTest
@testable import Ngotak

final class SmokeTests: XCTestCase {
    func testExecutableTargetIsImportable() {
        XCTAssertEqual(WindowAction.leftHalf.rawValue, "leftHalf")
    }
}
