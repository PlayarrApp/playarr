import XCTest
@testable import PlayarrTV

final class TVRemoteCapabilitiesTests: XCTestCase {
    func testAdvertisesOnlySupportedRoles() {
        XCTAssertEqual(TVRemoteCapabilities.platform, "tvos")
        XCTAssertEqual(
            TVRemoteCapabilities.advertised(canNavigate: true),
            ["navigate"]
        )
        XCTAssertEqual(
            TVRemoteCapabilities.advertised(canNavigate: true, canControlPlayback: true),
            ["navigate", "playback"]
        )
        XCTAssertEqual(TVRemoteCapabilities.advertised(), [])
    }

    func testSupportsChecksAdvertisedList() {
        let caps = TVRemoteCapabilities.advertised(canNavigate: true, canControlPlayback: true)
        XCTAssertTrue(TVRemoteCapabilities.supports("navigate", in: caps))
        XCTAssertFalse(TVRemoteCapabilities.supports("input", in: caps))
        XCTAssertFalse(TVRemoteCapabilities.supports("handoff", in: caps))
    }

    func testUnsupportedDetailIsExplicit() {
        XCTAssertEqual(
            TVRemoteCapabilities.unsupportedDetail(for: "handoff_offer"),
            "handoff not supported on this device"
        )
        XCTAssertEqual(
            TVRemoteCapabilities.unsupportedDetail(for: "input"),
            "capture input not supported on this device"
        )
    }
}
