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

    func testGrosslyBehindButRecordingStrapIsNotStuck() {
        // FIX #72's case: the RTC is alive but months behind, so records carry stale stamps that
        // correctedWall re-bases on offload. Re-based here too, that strap is recording NOW → not stuck.
        let offset = 90 * day                                    // RTC 90 days behind wall clock
        let newest = now - offset + 120                          // strap stamped a record 2 min ago, RTC time
        XCTAssertFalse(det.isStuck(strapNewestTs: newest, clockOffset: offset, worn: true, now: now))
    }

    func testGrosslyBehindAndStillStaleIsStuck() {
        // Known huge offset, but even after re-basing the newest record is months old → not recording.
        let offset = 90 * day
        let newest = now - offset - 60 * day                     // stale even in re-based time
        XCTAssertTrue(det.isStuck(strapNewestTs: newest, clockOffset: offset, worn: true, now: now))
    }

    func testSmallOffsetIsNotRebased() {
        // Normal drift (< 1 day) mirrors correctedWall: no re-basing, plain staleness applies.
        XCTAssertFalse(det.isStuck(strapNewestTs: now - 3600, clockOffset: 120, worn: true, now: now))
        XCTAssertTrue(det.isStuck(strapNewestTs: now - 30 * day, clockOffset: 120, worn: true, now: now))
    }
}
