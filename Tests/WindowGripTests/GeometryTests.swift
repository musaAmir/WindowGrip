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
        let top = DisplayGeometry.quickTarget(at: CGPoint(x: 600, y: -1079), in: displays, distance: 7, seams: true)
        XCTAssertEqual(top?.frame, above.visibleFrame)
        let right = DisplayGeometry.quickTarget(at: CGPoint(x: 1439, y: 460), in: displays, distance: 7, seams: true)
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

    func testSeamsSnapByDefaultAndCanBeTurnedOff() {
        let left = DisplayGeometry(
            id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 875)
        )
        let right = DisplayGeometry(
            id: 2, frame: CGRect(x: 1440, y: 0, width: 1920, height: 600),
            visibleFrame: CGRect(x: 1440, y: 25, width: 1920, height: 575)
        )
        let displays = [left, right]
        func edge(_ display: DisplayGeometry, _ x: CGFloat, _ y: CGFloat, seams: Bool) -> SnapEdge? {
            display.edge(at: CGPoint(x: x, y: y), among: displays, distance: 7, seams: seams)
        }
        // A middle display's sides snap like outer edges by default.
        XCTAssertEqual(edge(left, 1439, 300, seams: true), .right)
        XCTAssertEqual(edge(right, 1440, 300, seams: true), .left)
        XCTAssertEqual(
            DisplayGeometry.quickTarget(at: CGPoint(x: 1439, y: 300), in: displays, distance: 7, seams: true)?.frame,
            CGRect(x: 720, y: 25, width: 720, height: 875)
        )
        // With seams off, shared sides pass windows through...
        XCTAssertNil(edge(left, 1439, 300, seams: false))
        XCTAssertNil(edge(right, 1440, 300, seams: false))
        XCTAssertNil(DisplayGeometry.quickTarget(at: CGPoint(x: 1439, y: 300), in: displays, distance: 7, seams: false))
        // ...but below the shorter display the same side is a real wall.
        XCTAssertEqual(edge(left, 1439, 750, seams: false), .right)
        XCTAssertEqual(edge(left, 1430, 0, seams: false), .top)
        XCTAssertEqual(edge(right, 3355, 0, seams: false), .topRight)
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

        // The preview over a light and a dark window.
        for (name, white) in [("light", 0.96), ("dark", 0.16)] {
            let backdrop = NSView(frame: CGRect(x: 0, y: 0, width: 420, height: 260))
            backdrop.wantsLayer = true
            backdrop.layer?.backgroundColor = NSColor(white: white, alpha: 1).cgColor
            let text = NSTextField(labelWithString: "Window content behind the preview")
            text.textColor = white > 0.5 ? .black : .white
            text.frame = CGRect(x: 40, y: 120, width: 340, height: 20)
            backdrop.addSubview(text)
            backdrop.addSubview(PreviewView(frame: backdrop.bounds.insetBy(dx: 24, dy: 24)))
            let rep = try XCTUnwrap(backdrop.bitmapImageRepForCachingDisplay(in: backdrop.bounds))
            backdrop.cacheDisplay(in: backdrop.bounds, to: rep)
            let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("preview-\(name).png"))
        }
    }

    func testSnapDistanceControlsTriggerAndCornerSize() {
        let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
        XCTAssertNil(SnapEdge.at(CGPoint(x: 700, y: 30), in: display, distance: 20))
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 700, y: 30), in: display, distance: 40), .top)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 1410, y: 450), in: display, distance: 40), .right)
        // The corner grows with the distance, so it's reachable without the exact corner.
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 40, y: 10), in: display, distance: 20), .topLeft)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 70, y: 10), in: display, distance: 20), .top)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 70, y: 10), in: display, distance: 60), .topLeft)
    }

    func testExtendedSnapDistanceAndSavedValues() throws {
        let suite = "WindowGripTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsModel(defaults: defaults)
        XCTAssertEqual(settings.snapDistanceValue, 20)
        for distance in [60.0, 200.0, 300.0] {
            settings.snapDistance = distance
            let restored = SettingsModel(defaults: defaults)
            XCTAssertEqual(restored.snapDistanceValue, distance)
            var tracker = SnapTracker(displays: trackerDisplays(), distance: restored.snapDistanceValue, seams: true)
            tracker.update(at: CGPoint(x: 720, y: distance + 1))
            XCTAssertNil(tracker.candidate)
            tracker.update(at: CGPoint(x: 720, y: distance))
            XCTAssertEqual(tracker.candidate?.target?.layout, .fill)
            tracker.update(at: CGPoint(x: 720, y: 450))
            XCTAssertNil(tracker.candidate)
        }
        settings.snapDistance = 400
        XCTAssertEqual(settings.snapDistanceValue, 300)
        settings.snapDistance = 0
        XCTAssertEqual(settings.snapDistanceValue, 4)
    }

    private func trackerDisplays() -> [DisplayGeometry] {
        [DisplayGeometry(
            id: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 800)
        )]
    }

    func testPickerOpensImmediatelyWithTheDefaultSelected() {
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true)
        tracker.update(at: CGPoint(x: 700, y: 12))
        XCTAssertEqual(tracker.candidate?.edge, .top)
        XCTAssertNotNil(tracker.candidate?.menuFrame)
        XCTAssertEqual(tracker.candidate?.target?.layout, .fill)
        // Sliding right one tile picks the right half.
        tracker.update(at: CGPoint(x: 700 + PickerMetrics.item.width, y: 5))
        XCTAssertEqual(tracker.candidate?.target?.layout, .right)
        // Drifting a little past the distance keeps the picker.
        tracker.update(at: CGPoint(x: 754, y: 28))
        XCTAssertEqual(tracker.candidate?.edge, .top)
        // Moving well back into the display dismisses it.
        tracker.update(at: CGPoint(x: 400, y: 450))
        XCTAssertNil(tracker.candidate)
    }

    func testSlidingAlongAnEdgeIntoACornerSwitchesToTheCornerPicker() {
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true)
        tracker.update(at: CGPoint(x: 400, y: 4))
        XCTAssertEqual(tracker.candidate?.edge, .top)
        for x in stride(from: 380.0, through: 10.0, by: -30) {
            tracker.update(at: CGPoint(x: x, y: 4))
        }
        XCTAssertEqual(tracker.candidate?.edge, .topLeft)
        XCTAssertEqual(tracker.candidate?.target?.layout, .topLeft)

        // The same from the left edge going up.
        tracker.update(at: CGPoint(x: 600, y: 450))
        tracker.update(at: CGPoint(x: 4, y: 450))
        XCTAssertEqual(tracker.candidate?.edge, .left)
        for y in stride(from: 430.0, through: 10.0, by: -30) {
            tracker.update(at: CGPoint(x: 4, y: y))
        }
        XCTAssertEqual(tracker.candidate?.edge, .topLeft)
    }

    func testLeavingACornerAlongTheTopReturnsToFill() {
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true)
        tracker.update(at: CGPoint(x: 5, y: 5))
        XCTAssertEqual(tracker.candidate?.edge, .topLeft)
        var x: CGFloat = 5
        while tracker.candidate?.edge == .topLeft, x < 600 {
            x += 10
            tracker.update(at: CGPoint(x: x, y: 4))
        }
        // The hand-off happens soon after the corner picker's span, with fill selected.
        XCTAssertLessThan(x, 260)
        XCTAssertEqual(tracker.candidate?.edge, .top)
        XCTAssertEqual(tracker.candidate?.target?.layout, .fill)
    }

    func testCornerPickerTilesCanBeReachedFromTheCorner() throws {
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true)
        tracker.update(at: CGPoint(x: 5, y: 5))
        let candidate = try XCTUnwrap(tracker.candidate)
        let menu = try XCTUnwrap(candidate.menuFrame)
        let tiles = candidate.metrics.tileArea(in: menu)
        // Walk diagonally from the corner to the last tile (top half).
        let goal = CGPoint(x: tiles.maxX - 10, y: tiles.midY)
        for step in 1...10 {
            let t = CGFloat(step) / 10
            tracker.update(at: CGPoint(x: 5 + (goal.x - 5) * t, y: 5 + (goal.y - 5) * t))
            XCTAssertEqual(tracker.candidate?.edge, .topLeft, "lost the corner picker at step \(step)")
        }
        XCTAssertEqual(tracker.candidate?.target?.layout, .top)
    }

    @MainActor
    func testPreviewFadesInGlidesBetweenLayoutsAndFadesOut() throws {
        _ = NSApplication.shared
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion skips the growth")
        guard let top = NSScreen.screens.first?.frame.maxY else { throw XCTSkip("No display") }
        func spin(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func native(_ frame: CGRect) -> CGRect { DisplayGeometry.flip(frame.insetBy(dx: 6, dy: 6), around: top) }

        let panels = SnapPanels()
        let fill = CGRect(x: 0, y: 40, width: 800, height: 500)
        panels.showPreview(fill)
        let panel = try XCTUnwrap(panels.preview)
        XCTAssertTrue(panel.isVisible)
        XCTAssertLessThan(panel.alphaValue, 1, "should start transparent")
        XCTAssertLessThan(panel.frame.width, native(fill).width, "should start slightly smaller")

        spin(0.3)
        XCTAssertEqual(panel.alphaValue, 1, accuracy: 0.01)
        XCTAssertEqual(panel.frame, native(fill))

        // Sliding to another layout glides rather than jumping.
        let right = CGRect(x: 400, y: 40, width: 400, height: 500)
        panels.showPreview(right)
        spin(0.04)
        XCTAssertNotEqual(panel.frame, native(right))
        spin(0.3)
        XCTAssertEqual(panel.frame, native(right))

        // Hiding fades out, and showing again mid-fade brings it back.
        panels.hide()
        spin(0.03)
        panels.showPreview(fill)
        spin(0.3)
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(panel.alphaValue, 1, accuracy: 0.01)

        panels.hide()
        spin(0.3)
        XCTAssertFalse(panel.isVisible)
    }

    func testStandardZonesMatchTheBuiltInLayouts() {
        for edge in SnapEdge.allCases {
            let zones = SnapZones.standard
            XCTAssertEqual(zones.pickerLayouts(for: edge), edge.layouts, "\(edge)")
            XCTAssertEqual(zones[edge].layout, edge.layouts[edge.defaultIndex], "\(edge)")
        }
    }

    func testDisabledZonesFallBackOrStaySilent() {
        let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
        var enabled = Set(SnapEdge.allCases)
        enabled.remove(.topLeft)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 3, y: 3), in: display, distance: 20, enabled: enabled), .top)
        enabled.remove(.top)
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 3, y: 3), in: display, distance: 20, enabled: enabled), .left)
        XCTAssertNil(SnapEdge.at(CGPoint(x: 700, y: 3), in: display, distance: 20, enabled: enabled))
        XCTAssertEqual(SnapEdge.at(CGPoint(x: 1437, y: 3), in: display, distance: 20, enabled: enabled), .topRight)
    }

    func testCustomZoneChangesQuickSnapAndPicker() throws {
        var zones = SnapZones.standard
        zones[.top].layout = .top
        zones[.top].picker = [.left, .fill, .top]
        zones[.bottomRight].enabled = false
        let displays = trackerDisplays()

        let quick = DisplayGeometry.quickTarget(
            at: CGPoint(x: 700, y: 3), in: displays, distance: 20, seams: true, zones: zones
        )
        XCTAssertEqual(quick?.layout, .top)
        XCTAssertEqual(
            DisplayGeometry.quickTarget(at: CGPoint(x: 1430, y: 897), in: displays, distance: 20, seams: true, zones: zones)?.layout,
            .bottom, "a disabled corner falls back to the nearer edge"
        )
        XCTAssertEqual(
            DisplayGeometry.quickTarget(at: CGPoint(x: 1437, y: 885), in: displays, distance: 20, seams: true, zones: zones)?.layout,
            .right
        )

        var tracker = SnapTracker(displays: displays, distance: 20, seams: true, zones: zones)
        tracker.update(at: CGPoint(x: 700, y: 3))
        let candidate = try XCTUnwrap(tracker.candidate)
        // Ordered left to right on screen; fill and top half share a center, larger first.
        XCTAssertEqual(candidate.layouts, [.left, .fill, .top])
        XCTAssertEqual(candidate.target?.layout, .top)
        tracker.update(at: CGPoint(x: 700 - PickerMetrics.item.width, y: 3))
        XCTAssertEqual(tracker.candidate?.target?.layout, .fill)
    }

    func testAnEmptyPickerOnlyAppliesTheQuickSnapLayout() {
        var zones = SnapZones.standard
        zones[.top].picker = []
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true, zones: zones)
        tracker.update(at: CGPoint(x: 700, y: 3))
        XCTAssertEqual(tracker.candidate?.layouts, [.fill])
        XCTAssertNil(tracker.candidate?.menuFrame, "a picker with just the quick-snap layout isn't shown")
        XCTAssertEqual(tracker.candidate?.target?.layout, .fill)
        tracker.update(at: CGPoint(x: 900, y: 3))
        XCTAssertEqual(tracker.candidate?.target?.layout, .fill)

        // A picker that only repeats the quick-snap layout isn't shown.
        zones[.left].picker = [.left]
        var single = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true, zones: zones)
        single.update(at: CGPoint(x: 3, y: 450))
        XCTAssertNil(single.candidate?.menuFrame)
    }

    func testPickerWithoutQuickSnapChoosesNothingUntilTheUserSlides() throws {
        var zones = SnapZones.standard
        zones[.top].layout = nil
        zones[.top].picker = [.left, .center, .right]
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true, zones: zones)
        tracker.update(at: CGPoint(x: 700, y: 3))
        let candidate = try XCTUnwrap(tracker.candidate)
        XCTAssertNotNil(candidate.menuFrame)
        XCTAssertNil(candidate.target, "releasing right away does nothing")
        // A small wobble doesn't choose anything.
        tracker.update(at: CGPoint(x: 706, y: 4))
        XCTAssertNil(tracker.candidate?.target)
        // Sliding a little picks the layout in line with the pointer: center sits under the arrival point.
        tracker.update(at: CGPoint(x: 716, y: 4))
        XCTAssertEqual(tracker.candidate?.target?.layout, .center)
        tracker.update(at: CGPoint(x: 700 + PickerMetrics.item.width, y: 4))
        XCTAssertEqual(tracker.candidate?.target?.layout, .right)
        // Back at the start, nothing is chosen again.
        tracker.update(at: CGPoint(x: 700, y: 4))
        XCTAssertNil(tracker.candidate?.target)
    }

    func testQuickSnapLayoutAlwaysShowsInThePicker() throws {
        var zones = SnapZones.standard
        zones[.top].picker = [.left, .right]
        var tracker = SnapTracker(displays: trackerDisplays(), distance: 20, seams: true, zones: zones)
        tracker.update(at: CGPoint(x: 700, y: 3))
        let candidate = try XCTUnwrap(tracker.candidate)
        XCTAssertEqual(candidate.layouts, [.left, .fill, .right])
        XCTAssertEqual(candidate.target?.layout, .fill)
        tracker.update(at: CGPoint(x: 700 + PickerMetrics.item.width, y: 3))
        XCTAssertEqual(tracker.candidate?.target?.layout, .right)
    }

    // The saved settings from the bug report: bottom edge set to Center, with
    // only Bottom half left in its picker.
    func testSavedCenterQuickSnapIsOfferedAndStaysSelectedThroughDrift() throws {
        let saved = """
        {"zones":["bottom",{"enabled":true,"layout":"center","alternates":["bottom"]}],"centerScale":0.8}
        """
        let zones = try JSONDecoder().decode(SnapZones.self, from: Data(saved.utf8))
        XCTAssertEqual(zones[.bottom].picker, [.bottom, .center])

        let displays = trackerDisplays()
        var tracker = SnapTracker(displays: displays, distance: 44, seams: true, zones: zones)
        tracker.update(at: CGPoint(x: 700, y: 870))
        let candidate = try XCTUnwrap(tracker.candidate)
        XCTAssertEqual(candidate.layouts, [.center, .bottom])
        XCTAssertNotNil(candidate.menuFrame)
        XCTAssertEqual(candidate.target?.layout, .center)
        XCTAssertEqual(candidate.target?.frame, CGRect(x: 144, y: 105, width: 1152, height: 640))
        // Drifting sideways while settling at the edge keeps Center.
        tracker.update(at: CGPoint(x: 720, y: 890))
        XCTAssertEqual(tracker.candidate?.target?.layout, .center)
        // Sliding a full tile picks Bottom half.
        tracker.update(at: CGPoint(x: 700 + PickerMetrics.item.width, y: 890))
        XCTAssertEqual(tracker.candidate?.target?.layout, .bottom)
        XCTAssertEqual(
            DisplayGeometry.quickTarget(at: CGPoint(x: 700, y: 890), in: displays, distance: 44, seams: true, zones: zones)?.layout,
            .center
        )
    }

    func testZoneWithNothingToApplyActsAsOff() {
        var zones = SnapZones.standard
        zones[.top].layout = nil
        zones[.top].picker = []
        zones[.topLeft].enabled = false
        XCTAssertFalse(zones[.top].isActive)
        XCTAssertFalse(zones.activeEdges.contains(.top))
        let displays = trackerDisplays()
        XCTAssertNil(DisplayGeometry.quickTarget(at: CGPoint(x: 700, y: 3), in: displays, distance: 20, seams: true, zones: zones))
        XCTAssertEqual(
            DisplayGeometry.quickTarget(at: CGPoint(x: 3, y: 3), in: displays, distance: 20, seams: true, zones: zones)?.layout,
            .left, "with the top-left corner and top edge off, the left edge takes it"
        )
    }

    func testCenterLayoutUsesTheChosenShareOfTheDisplay() {
        let visible = CGRect(x: 0, y: 25, width: 1440, height: 800)
        XCTAssertEqual(SnapLayout.center.frame(in: visible), CGRect(x: 180, y: 125, width: 1080, height: 600))
        XCTAssertEqual(SnapLayout.center.frame(in: visible, centerScale: 0.5), CGRect(x: 360, y: 225, width: 720, height: 400))
        // An app's minimum size stays centered.
        XCTAssertEqual(
            SnapLayout.center.align(size: CGSize(width: 1200, height: 700), in: CGRect(x: 180, y: 125, width: 1080, height: 600)),
            CGPoint(x: 120, y: 75)
        )
        var zones = SnapZones.standard
        zones[.top].layout = .center
        zones.centerScale = 0.8
        let target = DisplayGeometry.quickTarget(
            at: CGPoint(x: 700, y: 3), in: trackerDisplays(), distance: 20, seams: true, zones: zones
        )
        XCTAssertEqual(target?.frame, CGRect(x: 144, y: 105, width: 1152, height: 640))
    }

    func testZoneSettingsPersistAndAnythingCanBeCleared() throws {
        let suite = "WindowGripTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = SettingsModel(defaults: defaults)
        XCTAssertFalse(settings.snapping, "snap zones are opt-in")
        XCTAssertEqual(settings.zones, .standard)
        settings.setZone(.top, offers: .fill, false)
        settings.setZone(.top, offers: .center, true)
        settings.setZone(.right, layout: nil)
        for layout in SnapLayout.allCases { settings.setZone(.right, offers: layout, false) }
        settings.setZone(.bottomLeft, enabled: false)
        settings.setCenterScale(0.6)
        // Unchecking the quick-snap layout leaves quick snap at None.
        XCTAssertNil(settings.zones[.top].layout)
        XCTAssertEqual(settings.zones[.top].picker, [.left, .center, .right])
        XCTAssertFalse(settings.zones[.right].isActive)
        // Choosing a quick-snap layout adds it to the picker.
        settings.setZone(.bottom, layout: .center)
        XCTAssertEqual(settings.zones[.bottom].picker, [.bottomLeft, .bottom, .bottomRight, .center])

        let reloaded = SettingsModel(defaults: defaults)
        XCTAssertEqual(reloaded.zones, settings.zones)
        XCTAssertEqual(reloaded.zones.centerScale, 0.6)
        reloaded.resetZones()
        XCTAssertEqual(SettingsModel(defaults: defaults).zones, .standard)

        defaults.set(Data("not json".utf8), forKey: "snapZones")
        XCTAssertEqual(SettingsModel(defaults: defaults).zones, .standard)
    }

    func testZonesSavedByTheEarlierVersionStillLoad() throws {
        let saved = """
        {"zones":["top",{"enabled":true,"layout":"left","alternates":["left","right"]},
                  "left",{"enabled":false,"layout":"left","alternates":["left"]}]}
        """
        let zones = try JSONDecoder().decode(SnapZones.self, from: Data(saved.utf8))
        XCTAssertEqual(zones[.top].layout, .left)
        XCTAssertEqual(zones[.top].picker, [.left, .right])
        XCTAssertFalse(zones[.left].enabled)
        XCTAssertEqual(zones.centerScale, 0.75)
        XCTAssertEqual(zones[.bottom], SnapZones.standard[.bottom])
    }

    @MainActor
    func testRenderSettingsSnapshot() throws {
        guard let dir = ProcessInfo.processInfo.environment["WINDOWGRIP_RENDER_DIR"] else {
            throw XCTSkip("Set WINDOWGRIP_RENDER_DIR to render the settings window")
        }
        _ = NSApplication.shared
        let suite = "WindowGripTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsModel(defaults: defaults)
        settings.setStatus(.active)
        settings.snapping = true
        settings.setZone(.bottomLeft, enabled: false)
        settings.setZone(.top, offers: .fill, false)
        settings.setZone(.top, offers: .center, true)
        settings.setZone(.right, layout: nil)

        let host = NSHostingView(rootView: SettingsView(settings: settings, loginItem: LoginItem(), updates: UpdateController()) {})
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 600, height: 1180), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings.png"))
    }

    // Set WINDOWGRIP_SITE_ASSETS to render the website's product images (light appearance, real icon).
    @MainActor
    func testRenderWebsiteAssets() throws {
        guard let dir = ProcessInfo.processInfo.environment["WINDOWGRIP_SITE_ASSETS"] else {
            throw XCTSkip("Set WINDOWGRIP_SITE_ASSETS to render website images")
        }
        // Show the default blue accent rather than this Mac's own accent color.
        // AppKit reads it once, so set it before the app starts.
        UserDefaults.standard.set(4, forKey: "AppleAccentColor")
        defer { UserDefaults.standard.removeObject(forKey: "AppleAccentColor") }
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        NSApp.applicationIconImage = NSImage(contentsOf: root.appendingPathComponent("Icon/WindowGrip-Default-1024.png"))
        let out = URL(fileURLWithPath: dir)

        func write(_ view: NSView, _ name: String) throws {
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            // Render at 2x so the images stay sharp on Retina displays.
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            rep.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: rep)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: out.appendingPathComponent(name))
        }

        do {
            let suite = "WindowGripTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let settings = SettingsModel(defaults: defaults)
            settings.setStatus(.active)
            // An offscreen window is never key; render controls as they look in the active window.
            let host = NSHostingView(rootView: ShortcutSettings(settings: settings)
                .formStyle(.grouped)
                .scrollDisabled(true)
                .frame(width: 600, height: 510)
                .environment(\.controlActiveState, .key))
            host.appearance = NSAppearance(named: .aqua)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 510), styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            try write(host, "shortcuts.png")
        }

        for (name, edge, selected) in [("picker-top", SnapEdge.top, 1), ("picker-corner", .topLeft, 0)] {
            let metrics = PickerMetrics(count: edge.layouts.count, vertical: edge.isVertical)
            let view = LayoutPicker(layouts: edge.layouts, selected: selected, metrics: metrics)
                .padding(24)
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.nsImage)
            let png = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation))?.representation(using: .png, properties: [:]))
            try png.write(to: out.appendingPathComponent("\(name).png"))
        }
    }
    // Renders the settings pages and the menu bar panel for design review:
    // WINDOWGRIP_SETTINGS_RENDER=<dir> swift test --filter testRenderSettingsForReview
    func testRenderSettingsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["WINDOWGRIP_SETTINGS_RENDER"] else {
            throw XCTSkip("Set WINDOWGRIP_SETTINGS_RENDER to render the settings window")
        }
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        NSApp.applicationIconImage = NSImage(contentsOf: root.appendingPathComponent("Icon/WindowGrip-Default-1024.png"))

        func render(_ view: some View, size: CGSize, appearance: NSAppearance.Name, name: String) throws {
            let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
            host.appearance = NSAppearance(named: appearance)
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }

        for (scheme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let suite = "WindowGripTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let settings = SettingsModel(defaults: defaults)
            settings.setStatus(.active)
            settings.snapping = true
            let loginItem = LoginItem()
            let updates = UpdateController()
            for page in SettingsPage.allCases {
                let view = SettingsView(settings: settings, loginItem: loginItem, updates: updates,
                                        router: SettingsRouter(page: page)) {}
                try render(view, size: CGSize(width: 824, height: page == .snapZones ? 1300 : 570),
                           appearance: appearance, name: "\(page.rawValue)-\(scheme)")
            }
            let panel = MenuPanel(settings: settings, loginItem: loginItem, updates: updates,
                                  openSettings: {}, requestAccessibility: {}, openFeedback: {})
            try render(panel, size: CGSize(width: 300, height: 360), appearance: appearance, name: "panel-\(scheme)")
        }
    }
}
