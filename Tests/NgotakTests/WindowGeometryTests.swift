import XCTest
@testable import Ngotak

final class WindowGeometryTests: XCTestCase {

    func testClampKeepsRectInsideBounds() {
        let bounds = CGRect(x: -100, y: -50, width: 500, height: 400)
        XCTAssertEqual(WindowGeometry.clamp(CGRect(x: 30, y: 30, width: 100, height: 100),
                                            to: bounds),
                       CGRect(x: 30, y: 30, width: 100, height: 100))
        let overflow = WindowGeometry.clamp(CGRect(x: 450, y: 350, width: 200, height: 200),
                                            to: bounds)
        XCTAssertLessThanOrEqual(overflow.maxX, bounds.maxX)
        XCTAssertLessThanOrEqual(overflow.maxY, bounds.maxY)
    }

    func testClampShrinksOversizedRect() {
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 200)
        let result = WindowGeometry.clamp(CGRect(x: -20, y: -20, width: 900, height: 700),
                                          to: bounds)
        XCTAssertEqual(result, bounds)
    }

    func testNonFiniteRectFallsBackToBounds() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let bad = CGRect(x: CGFloat.nan, y: 0, width: 50, height: 50)
        XCTAssertEqual(WindowGeometry.clamp(bad, to: bounds), bounds)
        XCTAssertFalse(bad.isFinite)
    }

    func testNormalizeRoundTripOnNegativeOriginDisplay() {
        let visible = CGRect(x: -1440, y: -300, width: 1440, height: 900)
        let rect = CGRect(x: -1440, y: -300, width: 720, height: 900)
        let normalized = WindowGeometry.normalized(rect, in: visible)
        XCTAssertEqual(normalized?.origin.x, 0)
        XCTAssertEqual(normalized?.width, 0.5)
        let restored = WindowGeometry.denormalized(normalized!, in: visible)
        XCTAssertEqual(restored, rect)
    }

    func testNormalizeRejectsZeroSizedDisplay() {
        XCTAssertNil(WindowGeometry.normalized(CGRect(x: 0, y: 0, width: 10, height: 10),
                                                in: .zero))
    }
}
