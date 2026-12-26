@testable import PlayarrApp
import UIKit
import XCTest

final class BalancedTitleLayoutTests: XCTestCase {
    func testBalancesWordsWithinTheMeasuredWidth() throws {
        let font = UIFont.monospacedSystemFont(ofSize: 20, weight: .regular)
        let title = "AA BB CC DD"
        let maxWidth = ("AA BB CC" as NSString).size(withAttributes: [.font: font]).width

        let lines = try XCTUnwrap(BalancedTitleLayout.lines(for: title, font: font, tracking: 0, maxWidth: maxWidth))
        XCTAssertEqual(lines, ["AA BB", "CC DD"])
    }

    func testReturnsNilWhenAWordCannotFit() {
        let font = UIFont.monospacedSystemFont(ofSize: 20, weight: .regular)
        XCTAssertNil(BalancedTitleLayout.lines(for: "TOOLONG word", font: font, tracking: 0, maxWidth: 20))
    }

    func testLibraryPreviewFollowsActionsThenFocusThenFirstWork() {
        XCTAssertEqual(LibraryOverlayParity.previewWork(actionsWork: "action", focusedWork: "focus", works: ["first"]), "action")
        XCTAssertEqual(LibraryOverlayParity.previewWork(actionsWork: nil, focusedWork: "focus", works: ["first"]), "focus")
        XCTAssertEqual(LibraryOverlayParity.previewWork(actionsWork: nil, focusedWork: nil, works: ["first"]), "first")
        XCTAssertNil(LibraryOverlayParity.previewWork(actionsWork: nil, focusedWork: nil, works: [String]()))
    }
}

/// The phone empty state follows the web layout, measured on the web at 390 x 844 with no safe area.
final class EmptyStatePositionTests: XCTestCase {
    func testDiscIsCentredInThePageBody() {
        let watchlist = PlayarrPageTokens.emptyStateTop(screenHeight: 844, topInset: 14, bottomInset: 8)
        XCTAssertEqual(watchlist + 58, 423.7, accuracy: 1)
        let downloads = PlayarrPageTokens.emptyStateTop(screenHeight: 844, topInset: 14, bottomInset: 8, above: 38)
        XCTAssertEqual(downloads + 58, 442.8, accuracy: 1)
    }

    func testDiscNeverCoversTheHeader() {
        let top = PlayarrPageTokens.emptyStateTop(screenHeight: 240, topInset: 14, bottomInset: 21)
        XCTAssertEqual(top, PlayarrPageTokens.bodyTop(topInset: 14))
    }
}
