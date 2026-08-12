import XCTest
@testable import Strand

final class ClockStuckDetectorTests: XCTestCase {
    let now = 1_700_000_000                       // arbitrary "now" in unix seconds
    let day = 86_400

    private func fresh() -> ClockStuckDetector { ClockStuckDetector() }   // default 5-day threshold

    func testWornWithRecentRecordIsNotStuck() {
        var d = fresh()
        XCTAssertFalse(d.observe(strapNewestTs: now - 60, worn: true, now: now))
        XCTAssertFalse(d.observe(strapNewestTs: now - 30, worn: true, now: now))   // advancing, recent
    }

    func testWornWithMonthsStaleRecordIsStuck() {
        var d = fresh()
        XCTAssertTrue(d.observe(strapNewestTs: now - 180 * day, worn: true, now: now))
    }

    func testNotWornIsNeverStuck() {
        var d = fresh()
        XCTAssertFalse(d.observe(strapNewestTs: now - 180 * day, worn: false, now: now))
    }

    func testNoRangeYetIsNotStuck() {
        var d = fresh()
        XCTAssertFalse(d.observe(strapNewestTs: nil, worn: true, now: now))
    }

    func testImplausibleFutureRecordIsStuck() {
        var d = fresh()
        XCTAssertTrue(d.observe(strapNewestTs: now + 3 * day, worn: true, now: now))
    }

    func testBackwardJumpIsStuck() {
        // A free-running / garbage RTC reports a different random base each read — both readings can
        // land "near now" yet the newest record jumps BACKWARD, which a healthy strap never does.
        var d = fresh()
        XCTAssertFalse(d.observe(strapNewestTs: now - 600, worn: true, now: now))   // 1st: looks fine
        XCTAssertTrue(d.observe(strapNewestTs: now - 4000, worn: true, now: now))   // jumped back → stuck
    }

    func testMonotonicAdvanceIsNotStuck() {
        // A recording strap's newest record only increases — never flagged on advancement.
        var d = fresh()
        XCTAssertFalse(d.observe(strapNewestTs: now - 300, worn: true, now: now))
        XCTAssertFalse(d.observe(strapNewestTs: now - 120, worn: true, now: now))
        XCTAssertFalse(d.observe(strapNewestTs: now - 5,   worn: true, now: now))
    }

    func testGrosslyBehindButRecordingStrapIsNotStuck() {
        // FIX #72: RTC alive but months behind, recording — re-base by the GET_CLOCK offset → recent.
        var d = fresh()
        let offset = 90 * day
        XCTAssertFalse(d.observe(strapNewestTs: now - offset + 120, clockOffset: offset, worn: true, now: now))
    }

    func testThresholdBoundary() {
        var d1 = fresh(); XCTAssertFalse(d1.observe(strapNewestTs: now - 4 * day, worn: true, now: now))
        var d2 = fresh(); XCTAssertTrue(d2.observe(strapNewestTs: now - 6 * day, worn: true, now: now))
    }
}
