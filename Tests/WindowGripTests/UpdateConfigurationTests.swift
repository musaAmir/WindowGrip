import Foundation
import XCTest
@testable import WindowGrip

final class UpdateConfigurationTests: XCTestCase {
    private var info: [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Info.plist")
        let data = try! Data(contentsOf: url)
        return try! PropertyListSerialization.propertyList(from: data, format: nil) as! [String: Any]
    }

    func testShippedInfoPlistHasValidFeedAndKey() throws {
        XCTAssertNoThrow(try UpdateConfiguration.validate(info))
        XCTAssertEqual(info["SUFeedURL"] as? String, "https://windowgrip.vercel.app/appcast.xml")
        XCTAssertEqual(info["SURequireSignedFeed"] as? Bool, true)
    }

    func testRejectsInsecureFeedAndBadKey() {
        var insecure = info
        insecure["SUFeedURL"] = "http://windowgrip.vercel.app/appcast.xml"
        XCTAssertThrowsError(try UpdateConfiguration.validate(insecure))
        var badKey = info
        badKey["SUPublicEDKey"] = "not-a-key"
        XCTAssertThrowsError(try UpdateConfiguration.validate(badKey))
    }
}
