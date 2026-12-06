import CoreGraphics
import XCTest
@testable import EdgeGlide

final class GeometryTests: XCTestCase {
    func testTopEdgeFillsAndTopCornersPickQuarters() {
        let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 700, y: 0), in: display), .top)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 0, y: 16), in: display), .topLeft)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 1430, y: 0), in: display), .topRight)
        XCTAssertNil(SnapEdge.at(CGPoint(x: 25, y: 25), in: display))
        XCTAssertEqual(SnapEdge.top.layouts[SnapEdge.top.defaultIndex], .fill)
        XCTAssertEqual(SnapEdge.topLeft.layouts[SnapEdge.topLeft.defaultIndex], .topLeft)
        XCTAssertEqual(SnapEdge.topRight.layouts[SnapEdge.topRight.defaultIndex], .topRight)
    }

    func testPickerFollowsAlongEdgeAndClampsSelection() {
        let anchor = CGPoint(x: 700, y: 0)
        XCTAssertEqual(SnapEdge.top.selection(at: anchor, from: anchor, itemLength: 66), 1)
        XCTAssertEqual(SnapEdge.top.selection(at: CGPoint(x: 657, y: 0), from: anchor, itemLength: 66), 0)
        XCTAssertEqual(SnapEdge.top.selection(at: CGPoint(x: 1300, y: 0), from: anchor, itemLength: 66), 2)
        XCTAssertEqual(SnapEdge.left.selection(
            at: CGPoint(x: 1, y: 490), from: CGPoint(x: 1, y: 450), itemLength: 52
        ), 2)
    }

    func testAdjacentLayoutsCoverOddSizedVisibleFrame() {
        let visible = CGRect(x: -1600, y: 25, width: 1599, height: 871)
        let left = SnapLayout.left.frame(in: visible)
        let right = SnapLayout.right.frame(in: visible)
        XCTAssertEqual(left.maxX, right.minX)
        XCTAssertEqual(left.union(right), visible)
        XCTAssertEqual(SnapLayout.topRight.frame(in: visible).union(SnapLayout.bottomRight.frame(in: visible)), right)
        XCTAssertEqual(SnapLayout.fill.frame(in: visible), visible)
    }

    func testQuickSnapUsesTheDisplayUnderPointerAndRespectsDock() {
        let internalDisplay = DisplayGeometry(
            id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 27, width: 1440, height: 830)
        )
        let above = DisplayGeometry(
            id: 2, frame: CGRect(x: -120, y: -1080, width: 1920, height: 1080),
            visibleFrame: CGRect(x: -120, y: -1056, width: 1850, height: 1056)
        )
        let displays = [internalDisplay, above]
        let top = DisplayGeometry.quickTarget(at: CGPoint(x: 600, y: -1079), in: displays)
        XCTAssertEqual(top?.frame, above.visibleFrame)
        let right = DisplayGeometry.quickTarget(at: CGPoint(x: 1439, y: 460), in: displays)
        XCTAssertEqual(right?.frame, CGRect(x: 720, y: 27, width: 720, height: 830))
    }

    func testQuartzAndAppKitConversionWithNegativeOrigin() {
        let quartz = CGRect(x: -123, y: -400, width: 800, height: 400)
        let appKit = DisplayGeometry.flip(quartz, around: 900)
        XCTAssertEqual(appKit, CGRect(x: -123, y: 900, width: 800, height: 400))
        XCTAssertEqual(DisplayGeometry.flip(appKit, around: 900), quartz)
    }

    func testNorthwestResizeKeepsFarEdgesAnchoredAtAppMinimumSize() {
        let initial = CGRect(x: 100, y: 200, width: 900, height: 600)
        let anchor = ResizeAnchor(pointer: CGPoint(x: 120, y: 220), frame: initial)
        XCTAssertEqual(anchor.size(from: initial, delta: CGPoint(x: 500, y: 500)), CGSize(width: 400, height: 100))
        let actual = CGSize(width: 500, height: 300)
        let origin = anchor.origin(from: initial, size: actual)
        XCTAssertEqual(origin, CGPoint(x: 500, y: 500))
        XCTAssertEqual(origin.x + actual.width, initial.maxX)
        XCTAssertEqual(origin.y + actual.height, initial.maxY)
    }

    func testSideAndCenterResizes() {
        let initial = CGRect(x: 100, y: 100, width: 600, height: 400)
        let delta = CGPoint(x: 25, y: 30)
        let right = ResizeAnchor(pointer: CGPoint(x: 690, y: 300), frame: initial)
        let center = ResizeAnchor(pointer: CGPoint(x: 400, y: 300), frame: initial)
        XCTAssertEqual(right.size(from: initial, delta: delta), CGSize(width: 625, height: 400))
        XCTAssertEqual(center.size(from: initial, delta: delta), CGSize(width: 625, height: 430))
        XCTAssertEqual(center.origin(from: initial, size: .zero), initial.origin)
    }
}
