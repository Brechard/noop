# Clock-stuck detection + strap reset — work-in-progress handoff

Branch: `clock-stuck-detection` (fork = Brechard/noop, PR #2, issue #1). This file is scratch WIP —
delete before merging.

## Goal
A WHOOP strap whose RTC has died streams **live HR fine** but **records no history** (recovery/
sleep/strain stay empty) — the strap "doesn't save data to flash" without a valid RTC. We added:
1. **Detection** of this state + a warning popup/banner ("Your strap's clock has stopped").
2. A **"Restart strap"** action, and an **escalation** when it doesn't fix the clock.
Both on **macOS** (`Strand/`) and **Android** (`android/`).

## Status
- ✅ **Detection works** — verified live on real stuck bands (screenshots taken). macOS unit tests 9/9;
  Android builds + its unit suite green. Both apps build clean.
- ✅ **Popup + escalation copy** in place, en+de localized (macOS String Catalog).
- ❌ **In-app reset does NOT revive a hard-dead RTC** (tested `REBOOT_STRAP` 29 and `POWER_CYCLE_STRAP`
  32 on Android against a real stuck band — neither fixes it). The **official WHOOP app → Device
  Settings → Restart Device DOES** (proven: it revived band 4C2175919, which then recorded 559 fresh
  type-47 records with correct 2026 timestamps). So the feature now **escalates to the official app**.
  Replicating the official reset would need a BLE sniff of the official app — not done.

## Commits (committed) vs uncommitted
Committed on the branch (oldest→newest):
- `40cf36c` Detect a clock-stuck strap and warn the user (macOS + Android)
- `3071dcd` Rework detection to recording-staleness (fixed a GET_CLOCK-based false positive)
- `50a8e3f` Merge origin/main (v1.62 "the missing clock" / FIX #72)
- `e44c7fc` Re-base clock-stuck staleness by the GET_CLOCK offset; port to Android

**Uncommitted** (the latest rework — needs a commit): non-monotonic detection + escalate-to-official-app
copy. Files: `Strand/{App/RootView,BLE/BLEManager,BLE/ClockStuckDetector,Screens/ClockStuckBanner}.swift`,
`StrandTests/ClockStuckDetectorTests.swift`, `Strand/Resources/Localizable.xcstrings`,
`Tools/translate-de.py`, `android/.../ble/WhoopBleClient.kt`, `.../protocol/Enums.kt`,
`.../ui/{ClockStuckBanner,MainActivity}.kt`. All temp instrumentation (CLKTEST logs, Buzz→reboot hack)
has been reverted/removed.

## Detection design (final)
`ClockStuckDetector` (Swift) / `isClockStuck()` (Kotlin). Flag = strap **worn** AND its newest stored
record (from `GET_DATA_RANGE`, `strapNewestTs`) is implausible:
- **stale** > 5 days, OR
- **future** > 1 day (reset/garbage RTC), OR
- **jumped backward** since the last read (non-monotonic — a healthy strap's newest only increases; a
  free-running garbage RTC reports a different random base each read). ← key robustness fix.
Re-base `strapNewestTs` by the GET_CLOCK `(wall−device)` offset when `|offset|>1 day`, mirroring
upstream's FIX #72 (`correctedWall`), so a *behind-but-recording* strap is NOT flagged.
We deliberately **do not** use "GET_CLOCK silent" as the signal — a strap can record fine while never
answering GET_CLOCK (verified). Wiring: `BLEManager.keepAliveFire` re-queries GET_DATA_RANGE each tick +
an 8s post-connect prompt check. Re-armed per connection. `raiseClockStuck`/`clearClockStuck` +
`clockRebootAttempted` (persists across the reboot reconnect → escalation). Popup is one-shot per
connection (`clockStuckAlertPending` + `clockStuckAlerted`), banner persists.

## Hardware findings (the two test straps)
- **4C2175919** (UUID `0E3CE82B-289A-0692-6209-77EAFAC89AAD`... see scan): was stuck; **fixed by the
  official app's Restart Device**; now records 2026 data but STILL never answers GET_CLOCK. Use as the
  "healthy/recording" control. (We hold it busy from the Mac so the phone only sees the stuck one.)
- **4C2088668** (UUID `DA16A9B4-A36F-BC68-855F-BDCAE6B38B84`): genuinely stuck, **not reset**. Its RTC
  is *free-running garbage* — `GET_DATA_RANGE` returns a different random date each read (saw 2025-11-18,
  2029, Jun-13-2026, Jan-26-2024, May-09-2024); `GET_CLOCK` silent; battery telemetry also bogus
  (80%→100% with no charge, then 77.9% / 94-95%). Offloaded history newest = 2025-11-13 (frozen).
  **Very flaky BLE**: connects intermittently, often answers GET_DATA_RANGE only once per session.
  IMPORTANT: do the reset test on the **Android phone**, not the Mac — once a reset works the band is
  fixed and can't be re-tested. The Mac currently can't even reach it ("Peer removed pairing
  information" — stale CoreBluetooth bond; no sudo/blueutil to clear it).

## What was tried for the reset (all on Android, against 4C2088668)
- `REBOOT_STRAP` (29): link survives (transparent reboot), RTC stays garbage.
- `POWER_CYCLE_STRAP` (32): same — no visible reboot, RTC stays garbage.
- POWER_CYCLE **+ forced in-app reconnect** (so the handshake re-clocks the fresh boot): could not get
  a clean post-reset GET_DATA_RANGE read (band stopped responding); earlier manual reconnect after a
  power-cycle still showed garbage. Conclusion: these commands don't re-init the dead RTC.
- Protocol JSON has more levers we did NOT try: `SHIP_MODE_*` (37/38/39 — dangerous, avoid),
  `BLE_SYSTEM_RESET` (43), `RESET_FUEL_GAUGE` (99, would fix the bogus battery), events `RTC_LOST` (13)
  / `BOOT` (15). `rebootStrap()` currently sends `POWER_CYCLE_STRAP(32)` + forced reconnect (best-effort).

## Test rig / how to reproduce
- Python venv with bleak: `/tmp/bleakenv/bin/python`. Scan: a `BleakScanner` loop filtering "WHOOP".
- "Hold the healthy band busy" so the phone only finds the stuck one: connect bleak to 4C2175919 and
  `await asyncio.sleep(...)` (Mac BLE). Scripts were under `/tmp/hold*.py` (deleted — recreate easily).
- Probe a band's clock/range directly: connect via bleak, send framed commands with
  `Tools/linux-capture/whoop_frame.build_command_frame(cmd, seq, payload)`; cmd 26=battery, 11=GET_CLOCK
  (empty payload), 34=GET_DATA_RANGE. Parse COMMAND_RESPONSE = frame type@4==36; GET_CLOCK device clock
  u32 LE @ frame[9..13]. (`Tools/linux-capture/whoop_sync.py` got a one-line macOS guard around the
  Linux-only `bluetoothctl` call — see commit / PR.)
- Android UI driving via adb (phone serial `48171FDJHS0EUK`; an emulator `emulator-5554` is also
  attached — always pass `-s 48171FDJHS0EUK`). Connect: Live tab (bottom-center) → "Connect"/"Re-scan";
  band 2 often needs several Re-scan retries. Read the strap's reported range live by temporarily
  logging it (a `Log.d("CLKTEST", ...)` at the `strapNewestTs = it` site) + `adb logcat -s CLKTEST`.

## Suggested next steps
1. **Commit** the uncommitted rework (message ~ "Non-monotonic clock-stuck detection; escalate reset to
   official app").
2. Decide on the reset: either (a) accept escalate-to-official-app (current), or (b) BLE-sniff the
   official WHOOP app's "Restart Device" to find the real sequence and wire it into `rebootStrap`.
   Untried safe-ish candidates: `RESET_FUEL_GAUGE(99)`, `BLE_SYSTEM_RESET(43)`.
3. Optionally verify the escalated banner ("…official WHOOP app… Restart Device") renders on band 2
   after tapping Restart (the band's flakiness makes this finicky).
4. When ready, push to update PR #2 — **but the user must confirm before any push/PR update** (standing
   instruction this session).
