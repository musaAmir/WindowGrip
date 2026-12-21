import Foundation
import XCTest
@testable import WindowGrip

final class FeedbackTests: XCTestCase {
    private let privateOnly = FeedbackChannels(email: "support+mac@example.org",
                                               githubRepository: "owner/App", publicIssues: false)

    func testPrivateTrackerIsHidden() {
        XCTAssertNil(privateOnly.issues)
        XCTAssertEqual(privateOnly.address, "support+mac@example.org")
    }

    func testIssueChooserAndInvalidDestinations() {
        let publicTracker = FeedbackChannels(email: "", githubRepository: "owner/App", publicIssues: true)
        XCTAssertNil(publicTracker.draft(.idea, details: nil))
        XCTAssertEqual(publicTracker.issues?.absoluteString, "https://github.com/owner/App/issues/new/choose")
        for bad in ["https://example.org", "owner/App?query", "owner/App/extra", ""] {
            let config = FeedbackChannels(email: "x@domain.org?bcc=other@domain.org", githubRepository: bad, publicIssues: true)
            XCTAssertNil(config.address)
            XCTAssertNil(config.issues)
        }
    }

    func testDraftUsesTopicAndOnlyExplicitDetails() throws {
        for topic in FeedbackChannels.Topic.allCases {
            for details in [nil, "WindowGrip 1.1.2 (6) · macOS 15.0.0"] {
                let draft = try XCTUnwrap(privateOnly.draft(topic, details: details))
                let url = try XCTUnwrap(URLComponents(url: draft, resolvingAgainstBaseURL: false))
                XCTAssertEqual(url.scheme, "mailto")
                XCTAssertEqual(url.path, privateOnly.address)
                let items = try XCTUnwrap(url.queryItems)
                XCTAssertEqual(items.map(\.name), ["subject", "body"])
                XCTAssertEqual(items.first?.value, "WindowGrip — " + topic.rawValue)
                let body = try XCTUnwrap(items.last?.value)
                XCTAssertEqual(body.contains("macOS"), details != nil)
                if let details { XCTAssertTrue(body.contains(details)) }
            }
        }
    }

    func testSharedConfigDecodes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("website/feedback/config.json"))
        let config = try JSONDecoder().decode(FeedbackChannels.self, from: data)
        if !config.email.isEmpty { XCTAssertNotNil(config.address) }
        if config.publicIssues { XCTAssertNotNil(config.issues) }
    }
}
