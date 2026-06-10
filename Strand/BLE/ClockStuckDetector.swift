import Foundation

/// Detects a strap that is being worn but **isn't recording history** — the user-visible failure
/// behind "live HR works, but Today's Synthesis / history stays empty."
///
/// The reliable signal is the strap's own newest stored record (from `GET_DATA_RANGE`): a healthy
/// strap that's on a wrist records continuously, so its newest record is always within minutes of
/// now. A strap whose RTC is dead can't commit timestamped records, so its store is frozen far in
/// the past (months old) — or, with a reset RTC, stamped in 1970-71 or implausibly in the future.
///
/// NOTE: we deliberately do NOT key off `GET_CLOCK` not responding. On real hardware a strap can
/// stop answering `GET_CLOCK` yet still record perfectly (verified after an official-app reboot —
/// 0 GET_CLOCK replies, but 559 fresh type-47 records). Keying off GET_CLOCK there gave a false
/// positive; recording-staleness is what actually distinguishes a working strap from a stuck one.
///
/// Pure + stateless so it's trivially unit-testable, mirroring `StuckStrapDetector`.
struct ClockStuckDetector {
    /// A worn strap whose newest record is older than this isn't recording. 5 days cleanly separates
    /// a dead clock (months stale, or a 1970s / future garbage timestamp) from a healthy strap (newest
    /// is always recent) and from a strap merely not worn for a day or two.
    let staleThresholdSeconds: Int

    init(staleThresholdSeconds: Int = 5 * 86_400) {
        self.staleThresholdSeconds = staleThresholdSeconds
    }

    /// - Parameters:
    ///   - strapNewestTs: newest record the strap reports having (`GET_DATA_RANGE`), unix seconds; nil
    ///     until it has answered.
    ///   - worn: the strap is currently on a wrist, so it *should* be recording. Gates out a strap
    ///     that's simply been off-wrist for a while (its old newest record is expected, not a fault).
    ///   - now: wall clock, unix seconds.
    /// - Returns: true when the strap is worn but its newest record is stale (or implausibly future).
    func isStuck(strapNewestTs: Int?, worn: Bool, now: Int) -> Bool {
        guard worn, let newest = strapNewestTs else { return false }
        let age = now - newest
        return age > staleThresholdSeconds   // frozen far in the past
            || age < -86_400                 // implausibly in the future → reset/garbage RTC
    }
}
