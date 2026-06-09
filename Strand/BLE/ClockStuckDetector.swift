import Foundation

/// Detects a "clock-stuck" strap: it is demonstrably alive (answers commands like GET_BATTERY and
/// streams live HR) yet never returns a GET_CLOCK reading. A WHOOP RTC that is lost — e.g. after a
/// full battery drain — can't timestamp records, so the strap keeps streaming LIVE data (which
/// needs no stored timestamp) while its on-device HISTORICAL store freezes: it can't commit new
/// type-47 records. The user-visible symptom is "Live works, but Today's Synthesis / history never
/// fills." SET_CLOCK on connect is meant to fix this, but on a hard-stuck RTC it isn't latched
/// (see `BLEManager.setClockPayload` notes), so the only recovery is a strap reboot.
///
/// This is distinct from `StuckStrapDetector`, which fires only when the strap is *ahead* of our
/// frontier; a clock-stuck strap is *frozen behind*, so it slips right past that check.
///
/// Pure + value-typed so it's trivially unit-testable, mirroring `StuckStrapDetector`.
struct ClockStuckDetector {
    /// Grace window: how long the strap may be alive-without-a-clock before we call it stuck, so a
    /// GET_CLOCK that simply hasn't round-tripped yet isn't flagged prematurely.
    let confirmAfterSeconds: TimeInterval
    private var firstSeenWall: TimeInterval?

    init(confirmAfterSeconds: TimeInterval = 20) {
        self.confirmAfterSeconds = confirmAfterSeconds
    }

    /// - Parameters:
    ///   - strapAlive: the strap is responding this session (battery/data-range answered, or live HR).
    ///   - clockKnown: we have a valid clock reading from the strap (GET_CLOCK responded).
    ///   - now: wall clock, unix seconds.
    /// - Returns: true once the strap has been alive-but-clockless for at least `confirmAfterSeconds`.
    mutating func observe(strapAlive: Bool, clockKnown: Bool, now: TimeInterval) -> Bool {
        guard strapAlive, !clockKnown else {   // healthy, or not enough signal yet → clear and reset
            firstSeenWall = nil
            return false
        }
        let since = firstSeenWall ?? now
        firstSeenWall = since
        return (now - since) >= confirmAfterSeconds
    }
}
