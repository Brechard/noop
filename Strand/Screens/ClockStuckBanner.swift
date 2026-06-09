import SwiftUI
import StrandDesign

/// Shown when the strap's clock is stuck (see `ClockStuckDetector`): live readings still work, but
/// the strap can't record history until it's restarted. Explains *why* the dashboard is empty and
/// offers a one-tap restart plus a manual fallback — so the user never has to guess.
///
/// When `rebootFailed` is true, a restart was already tried and the clock is still dead (a soft
/// reboot can't revive a hard-dead RTC), so the copy escalates to the hardware force-reset.
///
/// All user-facing text is `LocalizedStringKey` so it extracts into the String Catalog (en/de).
struct ClockStuckBanner: View {
    /// True once a restart was attempted and the clock is still stuck → escalate to a hardware reset.
    let rebootFailed: Bool
    /// Sends REBOOT_STRAP to the connected strap (AppModel → BLEManager).
    let onRestart: () -> Void
    @State private var restarted = false

    private var title: LocalizedStringKey {
        rebootFailed ? "Restarting didn't fix the clock" : "Your strap's clock has stopped"
    }
    private var detail: LocalizedStringKey {
        rebootFailed
            ? "A restart didn't bring the clock back, so the strap still can't record recovery, sleep or strain. A soft restart can't revive a fully-drained clock — you'll need to force-reset the strap by hand."
            : "Live heart rate still works, but the strap can't record recovery, sleep or strain until its clock is restored — that's why today is empty. This usually happens after the battery runs flat. A restart often clears it; if it doesn't, the steps below force a full reset."
    }
    private var restartLabel: LocalizedStringKey {
        if restarted { return "Restart sent — give it a minute, then reconnect" }
        return rebootFailed ? "Try restart again" : "Restart strap"
    }
    private var fallback: LocalizedStringKey {
        "Force-reset: charge it fully, then pull off the battery pack, hold the sensor button 10–15 s, reattach the pack while still holding, then release. To see past data right now, import your WHOOP export in Data Sources."
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: rebootFailed ? "exclamationmark.triangle.fill" : "clock.badge.exclamationmark.fill")
                .foregroundStyle(rebootFailed ? StrandPalette.metricRose : StrandPalette.statusWarning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                Text(detail)
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    onRestart()
                    restarted = true
                } label: {
                    Text(restartLabel).font(StrandFont.subhead)
                }
                .buttonStyle(.borderedProminent)
                .tint(StrandPalette.accent)
                .disabled(restarted)
                Text(fallback)
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder((rebootFailed ? StrandPalette.metricRose : StrandPalette.statusWarning).opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
