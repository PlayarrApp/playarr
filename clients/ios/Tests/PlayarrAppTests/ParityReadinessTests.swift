@testable import PlayarrApp
import XCTest

/// The capture-ready flag must not depend on whether identity or the screen load state arrives first.
final class ParityReadinessTests: XCTestCase {
    func testIdentityAfterReadinessIsReady() {
        var readiness = ParityReadiness()
        readiness.screen = .ready
        XCTAssertFalse(readiness.contentReady)
        readiness.identityVerified = true
        XCTAssertTrue(readiness.contentReady)
    }

    func testReadinessAfterIdentityIsReady() {
        var readiness = ParityReadiness()
        readiness.identityVerified = true
        XCTAssertFalse(readiness.contentReady)
        readiness.screen = .ready
        XCTAssertTrue(readiness.contentReady)
    }

    func testLoadingAndFailedAreNeverReady() {
        for screen: ParityScreenLoad? in [nil, .loading, .failed] {
            XCTAssertFalse(ParityReadiness(identityVerified: true, screen: screen).contentReady)
        }
        XCTAssertTrue(ParityReadiness(identityVerified: true, screen: .failed).failed)
        XCTAssertFalse(ParityReadiness(identityVerified: false, screen: .failed).failed)
    }

    /// The placeholder title's failure can arrive after the real title replaced it; that page is still loading, not failed.
    func testOnlyTheShownTitleCanFailATitleRoute() {
        let failed = ParityReadiness(identityVerified: true, screen: .failed)
        XCTAssertFalse(failed.reportsFailure(title: .loading))
        XCTAssertTrue(failed.reportsFailure(title: .failed))
        XCTAssertTrue(failed.reportsFailure(title: nil))
        XCTAssertFalse(ParityReadiness(identityVerified: true, screen: .loading).reportsFailure(title: .failed))
    }

    /// A blocked profile sees the household page; the refused catalogue behind it is not a failed capture.
    func testABlockedProfileIsReadyAlthoughItsScreenFailed() {
        let blocked = ParityReadiness(identityVerified: true, screen: .failed, household: .blocked)
        XCTAssertTrue(blocked.contentReady)
        XCTAssertFalse(blocked.reportsFailure(title: nil))
        XCTAssertFalse(ParityReadiness(identityVerified: false, screen: .failed, household: .blocked).contentReady)
    }

    /// The refusal can arrive before the household status, so the failure waits for that status and is then still reported.
    func testAFailureWaitsForTheHouseholdStatus() {
        var readiness = ParityReadiness(identityVerified: true, screen: .failed, household: .unknown)
        XCTAssertFalse(readiness.reportsFailure(title: nil))
        XCTAssertFalse(readiness.contentReady)
        readiness.household = .open
        XCTAssertTrue(readiness.reportsFailure(title: nil))
    }
}
