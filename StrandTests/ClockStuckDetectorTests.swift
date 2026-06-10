import XCTest
@testable import Strand

final class ClockStuckDetectorTests: XCTestCase {
    let now = 1_700_000_000                       // arbitrary "now" in unix seconds
    let day = 86_400
    let det = ClockStuckDetector()                // default 5-day stale threshold

    func testWornWithRecentRecordIsNotStuck() {
        // A recording strap's newest record is always within minutes of now.
        XCTAssertFalse(det.isStuck(strapNewestTs: now - 60, worn: true, now: now))
        XCTAssertFalse(det.isStuck(strapNewestTs: now - 12 * 3600, worn: true, now: now))
    }

    func testWornWithMonthsStaleRecordIsStuck() {
        // The dead-clock strap was frozen ~6 months back while being worn.
        XCTAssertTrue(det.isStuck(strapNewestTs: now - 180 * day, worn: true, now: now))
    }

    func testNotWornIsNeverStuck() {
        // Off-wrist: an old newest record is expected (not recording), not a fault to nag about.
        XCTAssertFalse(det.isStuck(strapNewestTs: now - 180 * day, worn: false, now: now))
    }

    func testNoRangeYetIsNotStuck() {
        XCTAssertFalse(det.isStuck(strapNewestTs: nil, worn: true, now: now))
    }

    func testImplausibleFutureRecordIsStuck() {
        // A reset/garbage RTC can stamp records in the future (we saw a 2029 reading).
        XCTAssertTrue(det.isStuck(strapNewestTs: now + 3 * day, worn: true, now: now))
    }

    func testThresholdBoundary() {
        XCTAssertFalse(det.isStuck(strapNewestTs: now - 4 * day, worn: true, now: now)) // under 5d
        XCTAssertTrue(det.isStuck(strapNewestTs: now - 6 * day, worn: true, now: now))  // over 5d
    }
}
