import AppKit
import XCTest
@testable import WindowGrip

@MainActor
final class OwnWindowTests: XCTestCase {
    private var window: NSWindow!
    private var top: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    override func setUp() async throws {
        _ = NSApplication.shared
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 400),
                          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 400, height: 300)
        window.setFrameTopLeftPoint(CGPoint(x: 100, y: top - 100))
        window.orderFrontRegardless()
    }

    override func tearDown() async throws {
        window.close()
        window = nil
    }

    private var axFrame: CGRect { DisplayGeometry.flip(window.frame, around: top) }

    func testFindsOwnWindowUnderPointerAndMovesIt() throws {
        let start = CGPoint(x: axFrame.midX, y: axFrame.midY)
        let grabbed = try XCTUnwrap(OwnWindow.under(start, mode: .move))
        XCTAssertEqual(grabbed.originalFrame, axFrame)
        XCTAssertTrue(grabbed.canResize)

        grabbed.move(to: CGPoint(x: 250, y: 180))
        XCTAssertEqual(axFrame.origin, CGPoint(x: 250, y: 180))
        XCTAssertEqual(axFrame.size, grabbed.originalFrame.size)
    }

    func testIgnoresPointsOutsideAndNonResizableWindowsForResize() {
        XCTAssertNil(OwnWindow.under(CGPoint(x: axFrame.maxX + 50, y: axFrame.midY), mode: .move))
        window.styleMask.remove(.resizable)
        XCTAssertNil(OwnWindow.under(CGPoint(x: axFrame.midX, y: axFrame.midY), mode: .resize))
        XCTAssertNotNil(OwnWindow.under(CGPoint(x: axFrame.midX, y: axFrame.midY), mode: .move))
    }

    func testResizeFromTopLeftKeepsOppositeCornerAndMinimumSize() throws {
        let original = axFrame
        let pointer = CGPoint(x: original.minX + 5, y: original.minY + 5)
        let grabbed = try XCTUnwrap(OwnWindow.under(pointer, mode: .resize))
        let anchor = ResizeAnchor(pointer: pointer, frame: original)

        grabbed.resize(to: anchor.size(from: original, delta: CGPoint(x: -40, y: -30)), anchor: anchor)
        XCTAssertEqual(axFrame.maxX, original.maxX, accuracy: 0.5)
        XCTAssertEqual(axFrame.maxY, original.maxY, accuracy: 0.5)
        XCTAssertEqual(axFrame.width, original.width + 40, accuracy: 0.5)

        grabbed.resize(to: CGSize(width: 50, height: 50), anchor: anchor)
        XCTAssertGreaterThanOrEqual(window.contentLayoutRect.width, 399.5)
        XCTAssertGreaterThanOrEqual(window.contentLayoutRect.height, 299.5)
        XCTAssertEqual(axFrame.maxX, original.maxX, accuracy: 0.5)
    }

    func testSnapFillsTheTarget() throws {
        let grabbed = try XCTUnwrap(OwnWindow.under(CGPoint(x: axFrame.midX, y: axFrame.midY), mode: .move))
        let target = CGRect(x: 0, y: 40, width: 900, height: 600)
        grabbed.snap(to: SnapTarget(layout: .left, frame: target))
        XCTAssertEqual(axFrame, target)
    }
}
