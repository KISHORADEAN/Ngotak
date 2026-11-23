import XCTest
@testable import Ngotak

final class MagneticSnapGeometryTests: XCTestCase {

    func testDisplayEdgeOnlyAcceptsItsOwnSide() {
        XCTAssertEqual(MagneticSnapGeometry.attachableLines(
            for: .displayLeftEdge(displayID: 1)), [.min])
        XCTAssertEqual(MagneticSnapGeometry.attachableLines(
            for: .displayRightEdge(displayID: 1)), [.max])
        XCTAssertEqual(MagneticSnapGeometry.attachableLines(
            for: .displayVerticalCenter(displayID: 1)), [.mid])
    }

    func testWindowEdgesAcceptBothSides() {
        XCTAssertEqual(MagneticSnapGeometry.attachableLines(for: .windowLeftEdge(key: "a")),
                       [.min, .max])
    }

    func testDisplayLeftGuideUsesInsetAndKeepsSize() {
        let dragged = CGRect(x: 20, y: 100, width: 400, height: 300)
        let guide = Guide(position: 0, target: .displayLeftEdge(displayID: 1),
                          maxDistance: 24, inset: 8)
        let frame = MagneticSnapGeometry.alignedFrame(dragged: dragged, guide: guide, line: .min)
        XCTAssertEqual(frame.origin.x, 8)
        XCTAssertEqual(frame.width, 400)
        XCTAssertEqual(frame.origin.y, 100)
    }

    func testWindowSameSideAlignmentHasNoInset() {
        let guide = Guide(position: 500, target: .windowLeftEdge(key: "n"),
                          maxDistance: 24, inset: 8)
        XCTAssertFalse(MagneticSnapGeometry.insetApplies(guide: guide, line: .min))
        XCTAssertTrue(MagneticSnapGeometry.insetApplies(guide: guide, line: .max))
        let dragged = CGRect(x: 0, y: 0, width: 200, height: 100)
        let frame = MagneticSnapGeometry.alignedFrame(dragged: dragged, guide: guide, line: .min)
        XCTAssertEqual(frame.origin.x, 500)
    }

    func testNearestCandidatePrefersClosestLine() {
        let dragged = CGRect(x: 0, y: 0, width: 100, height: 100)
        let near = Guide(position: 105, target: .windowLeftEdge(key: "a"),
                         maxDistance: 30, inset: 0)
        let far = Guide(position: 140, target: .windowRightEdge(key: "b"),
                        maxDistance: 60, inset: 0)
        let candidate = MagneticSnapGeometry.nearestCandidate(dragged: dragged, guides: [far, near])
        XCTAssertEqual(candidate?.guide, near)
        XCTAssertEqual(candidate?.distance, 5)
    }

    func testCandidateOutsideDistanceIsIgnored() {
        let dragged = CGRect(x: 0, y: 0, width: 100, height: 100)
        let guide = Guide(position: 200, target: .displayRightEdge(displayID: 1),
                          maxDistance: 10, inset: 0)
        XCTAssertNil(MagneticSnapGeometry.nearestCandidate(dragged: dragged, guides: [guide]))
    }

    func testNegativeDisplayOriginAlignsCorrectly() {
        let dragged = CGRect(x: -1500, y: -200, width: 300, height: 200)
        let guide = Guide(position: -1200, target: .displayRightEdge(displayID: 7),
                          maxDistance: 40, inset: 0)
        let frame = MagneticSnapGeometry.alignedFrame(dragged: dragged, guide: guide, line: .max)
        XCTAssertEqual(frame.maxX, -1200)
    }

    func testStrengthScalesReachWithinBounds() {
        XCTAssertEqual(MagneticSnapGeometry.reachScale(strength: 0), 0.5)
        XCTAssertEqual(MagneticSnapGeometry.reachScale(strength: 1), 1.0)
        XCTAssertEqual(MagneticSnapGeometry.reachScale(strength: 2), 1.0)
        XCTAssertEqual(MagneticSnapGeometry.reachScale(strength: -1), 0.5)
    }

    func testHysteresisUsesReleaseMultiplier() {
        XCTAssertTrue(MagneticSnapGeometry.keepAttracted(distance: 30, enterRadius: 24))
        XCTAssertFalse(MagneticSnapGeometry.keepAttracted(distance: 40, enterRadius: 24))
    }

    func testAsymmetricGapsUseTheInsetForEachEdge() {
        let guides = MagneticSnapGeometry.displayGuides(
            visibleFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
            displayID: 1,
            edgeDistance: 10,
            includeCenters: false,
            insets: (left: 20, right: 4, top: 2, bottom: 6))

        func guide(_ target: SnapTarget) -> Guide? {
            guides.first { $0.target == target }
        }
        XCTAssertEqual(guide(.displayLeftEdge(displayID: 1))?.inset, 20)
        XCTAssertEqual(guide(.displayRightEdge(displayID: 1))?.inset, 4)
        XCTAssertEqual(guide(.displayTopEdge(displayID: 1))?.inset, 2)
        XCTAssertEqual(guide(.displayBottomEdge(displayID: 1))?.inset, 6)

        let dragged = CGRect(x: 950, y: 100, width: 30, height: 100)
        guard let right = guide(.displayRightEdge(displayID: 1)) else {
            return XCTFail("missing right guide")
        }
        let frame = MagneticSnapGeometry.alignedFrame(
            dragged: dragged, guide: right, line: .max)
        XCTAssertEqual(frame.maxX, 996)
    }
}
