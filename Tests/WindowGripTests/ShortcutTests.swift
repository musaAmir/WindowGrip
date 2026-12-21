import CoreGraphics
import XCTest
@testable import WindowGrip

final class ShortcutTests: XCTestCase {
    func testFreshDefaultsAndSavedSettings() throws {
        let suite = "WindowGripTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsModel(defaults: defaults)
        XCTAssertEqual(settings.move, [.maskAlternate, .maskCommand])
        XCTAssertEqual(settings.resize, [.maskControl, .maskCommand])
        XCTAssertFalse(settings.snapping)
        settings.toggle(.shift, for: .move)
        settings.raiseWindow = true
        settings.snapping = true
        let restored = SettingsModel(defaults: defaults)
        XCTAssertEqual(restored.move, [.maskAlternate, .maskCommand, .maskShift])
        XCTAssertTrue(restored.raiseWindow)
        XCTAssertTrue(restored.snapping)
    }

    func testEmptyAndDuplicateShortcutsAreRejected() throws {
        let suite = "WindowGripTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsModel(defaults: defaults)
        settings.toggle(.option, for: .move)
        settings.toggle(.command, for: .move)
        XCTAssertEqual(settings.move, .maskCommand)
        XCTAssertNotNil(settings.shortcutFeedback)
        settings.toggle(.control, for: .move)
        XCTAssertEqual(settings.move, .maskCommand)
        XCTAssertNotNil(settings.shortcutFeedback)
        settings.toggle(.option, for: .move)
        XCTAssertNil(settings.shortcutFeedback)
    }
}
