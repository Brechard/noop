import XCTest
@testable import Strand

final class ClockStuckDetectorTests: XCTestCase {

    func testAliveWithKnownClockIsNeverStuck() {
        var d = ClockStuckDetector(confirmAfterSeconds: 20)
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: true, now: 0))
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: true, now: 1000))
    }

    func testNotAliveIsNeverStuck() {
        var d = ClockStuckDetector(confirmAfterSeconds: 20)
        XCTAssertFalse(d.observe(strapAlive: false, clockKnown: false, now: 0))
        XCTAssertFalse(d.observe(strapAlive: false, clockKnown: false, now: 1000))
    }

    func testAliveWithoutClockBecomesStuckOnlyAfterGrace() {
        var d = ClockStuckDetector(confirmAfterSeconds: 20)
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: false, now: 100))  // first sight: start timer
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: false, now: 115))  // within grace
        XCTAssertTrue(d.observe(strapAlive: true, clockKnown: false, now: 120))   // grace elapsed → stuck
    }

    func testClockArrivingClearsAndResetsTheTimer() {
        var d = ClockStuckDetector(confirmAfterSeconds: 20)
        _ = d.observe(strapAlive: true, clockKnown: false, now: 100)              // start timer
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: true, now: 130))   // clock arrived → clear
        // Timer must have reset: a fresh alive-without-clock run needs the full grace again.
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: false, now: 131))
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: false, now: 145))  // < grace from 131
        XCTAssertTrue(d.observe(strapAlive: true, clockKnown: false, now: 151))   // >= grace from 131
    }

    func testDisappearingAliveResetsTimer() {
        var d = ClockStuckDetector(confirmAfterSeconds: 20)
        _ = d.observe(strapAlive: true, clockKnown: false, now: 100)              // start timer
        XCTAssertFalse(d.observe(strapAlive: false, clockKnown: false, now: 110)) // strap quiet → reset
        XCTAssertFalse(d.observe(strapAlive: true, clockKnown: false, now: 115))  // restart timer at 115
        XCTAssertTrue(d.observe(strapAlive: true, clockKnown: false, now: 135))   // >= grace from 115
    }
}
