import Foundation

/// Detects a strap that is being worn but **isn't recording history** — the user-visible failure
/// behind "live HR works, but Today's Synthesis / history stays empty."
///
/// The signal is the strap's own newest stored record (from `GET_DATA_RANGE`). A healthy, worn strap
/// records continuously, so that record is always within minutes of now and only ever **increases**.
/// A stuck strap fails one of those: a dead RTC freezes it far in the past; a reset RTC stamps it in
/// the future; a **free-running / garbage RTC reports a different random base each read** (it jumps
/// backward). All three mean "not recording."
///
/// NOTE: we deliberately do NOT key off `GET_CLOCK` not responding — on real hardware a strap can
/// record perfectly while never answering `GET_CLOCK` (verified after an official-app reboot). And a
/// strap whose RTC is alive but grossly *behind* still records (FIX #72 re-bases its stamps on
/// offload), so we re-base the marker by the GET_CLOCK offset before judging it.
///
/// Stateful (tracks the previous reading for the monotonicity check); construct a fresh detector per
/// connection. Pure — no I/O — so it's trivially unit-testable, mirroring `StuckStrapDetector`.
struct ClockStuckDetector {
    /// A worn strap whose newest record is older than this isn't recording. 5 days cleanly separates a
    /// dead clock from a healthy strap (newest is always recent) and from a strap merely off-wrist for
    /// a day or two.
    let staleThresholdSeconds: Int
    /// Previous re-based newest record, for the non-monotonic check.
    private var lastRebasedNewest: Int?

    init(staleThresholdSeconds: Int = 5 * 86_400) {
        self.staleThresholdSeconds = staleThresholdSeconds
    }

    /// - Parameters:
    ///   - strapNewestTs: newest record the strap reports having (`GET_DATA_RANGE`), unix seconds; nil
    ///     until it has answered.
    ///   - clockOffset: `wall - device` from a GET_CLOCK correlation (re-bases a grossly-behind but
    ///     recording RTC — FIX #72 — so it's not flagged). Nil when GET_CLOCK never answered.
    ///   - worn: the strap is currently on a wrist, so it *should* be recording.
    ///   - now: wall clock, unix seconds.
    /// - Returns: true when the strap is worn but its newest record is stale, future, or jumped backward.
    mutating func observe(strapNewestTs: Int?, clockOffset: Int? = nil, worn: Bool, now: Int) -> Bool {
        guard worn, let newest = strapNewestTs else { lastRebasedNewest = nil; return false }
        // Same gross-staleness gate as correctedWall: a small offset is normal drift, not re-based.
        let rebase = clockOffset.map { abs($0) > 86_400 ? $0 : 0 } ?? 0
        let rebased = newest + rebase
        let age = now - rebased
        // A healthy strap's newest record only ever increases; a backward jump means a garbage /
        // free-running RTC (different random base each read). Tolerance 300s.
        let wentBackward = lastRebasedNewest.map { rebased < $0 - 300 } ?? false
        lastRebasedNewest = rebased
        return age > staleThresholdSeconds   // frozen far in the past
            || age < -86_400                 // implausibly in the future → reset/garbage RTC
            || wentBackward                  // jumped backward → free-running / garbage RTC
    }
}
