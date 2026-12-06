import AppKit
import CoreGraphics
import SwiftUI
import XCTest
@testable import WindowGrip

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

    func testSeamBetweenDisplaysNeverSnapsButOuterWallsDo() {
        let left = DisplayGeometry(
            id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 875)
        )
        let right = DisplayGeometry(
            id: 2, frame: CGRect(x: 1440, y: 0, width: 1920, height: 600),
            visibleFrame: CGRect(x: 1440, y: 25, width: 1920, height: 575)
        )
        let displays = [left, right]
        // Shared seam: the pointer would cross, so there is no right edge here.
        XCTAssertNil(left.edge(at: CGPoint(x: 1439, y: 300), among: displays))
        XCTAssertNil(right.edge(at: CGPoint(x: 1440, y: 300), among: displays))
        XCTAssertNil(DisplayGeometry.quickTarget(at: CGPoint(x: 1439, y: 300), in: displays))
        // Below the shorter display the same side is a real wall.
        XCTAssertEqual(left.edge(at: CGPoint(x: 1439, y: 750), among: displays), .right)
        // Top corners next to the seam fall back to the top edge.
        XCTAssertEqual(left.edge(at: CGPoint(x: 1430, y: 0), among: displays), .top)
        XCTAssertEqual(right.edge(at: CGPoint(x: 1445, y: 0), among: displays), .top)
        XCTAssertEqual(right.edge(at: CGPoint(x: 3355, y: 0), among: displays), .topRight)
    }

    func testExitZoneIsWiderThanTheEntryBand() {
        let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
        XCTAssertNil(SnapEdge.at(CGPoint(x: 700, y: 14), in: display))
        XCTAssertTrue(SnapEdge.top.isNear(CGPoint(x: 700, y: 14), in: display, tolerance: 18))
        XCTAssertFalse(SnapEdge.top.isNear(CGPoint(x: 700, y: 30), in: display, tolerance: 18))
        XCTAssertTrue(SnapEdge.left.isNear(CGPoint(x: 16, y: 450), in: display, tolerance: 18))
        XCTAssertTrue(SnapEdge.topLeft.isNear(CGPoint(x: 12, y: 30), in: display, tolerance: 18))
        XCTAssertFalse(SnapEdge.topLeft.isNear(CGPoint(x: 12, y: 60), in: display, tolerance: 18))
    }

    func testPickerHitTestingUsesTilesOnly() {
        let metrics = PickerMetrics(count: 3, vertical: false)
        let frame = metrics.frame(centering: 1, on: CGPoint(x: 700, y: 40))
        let tiles = metrics.tileArea(in: frame)
        XCTAssertEqual(tiles.midX, 700, accuracy: 0.001)
        XCTAssertEqual(tiles.midY, 40, accuracy: 0.001)
        XCTAssertEqual(metrics.index(at: CGPoint(x: 700, y: 40), in: frame), 1)
        XCTAssertEqual(metrics.index(at: CGPoint(x: tiles.minX + 1, y: 40), in: frame), 0)
        XCTAssertEqual(metrics.index(at: CGPoint(x: tiles.maxX - 1, y: 40), in: frame), 2)
        // The label strip below the tiles doesn't pick anything.
        XCTAssertNil(metrics.index(at: CGPoint(x: 700, y: tiles.maxY + 5), in: frame))

        let column = PickerMetrics(count: 3, vertical: true)
        let columnFrame = column.frame(centering: 1, on: CGPoint(x: 80, y: 450))
        XCTAssertGreaterThan(columnFrame.width, column.tilesSize.width)
        XCTAssertEqual(column.index(at: CGPoint(x: 80, y: 450), in: columnFrame), 1)
        XCTAssertEqual(column.index(at: CGPoint(x: 80, y: 450 - PickerMetrics.item.height), in: columnFrame), 0)
        XCTAssertNil(column.index(at: CGPoint(x: columnFrame.minX + 2, y: 450), in: columnFrame))
    }

    // Set WINDOWGRIP_RENDER_DIR to write PNGs of the picker for a visual check.
    @MainActor
    func testRenderPickerSnapshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["WINDOWGRIP_RENDER_DIR"] else {
            throw XCTSkip("Set WINDOWGRIP_RENDER_DIR to render picker snapshots")
        }
        let cases: [(String, SnapEdge, Int)] = [("top", .top, 2), ("left", .left, 0), ("corner", .topLeft, 0)]
        for (name, edge, selected) in cases {
            let metrics = PickerMetrics(count: edge.layouts.count, vertical: edge.isVertical)
            let view = LayoutPicker(layouts: edge.layouts, selected: selected, metrics: metrics)
                .padding(20)
                .background(Color(white: 0.85))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let tiff = try XCTUnwrap(image.tiffRepresentation)
            let png = try XCTUnwrap(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("picker-\(name).png"))
        }
    }
}

