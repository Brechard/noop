package com.noop.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

/**
 * Shown when the strap's clock is stuck (it answers commands / streams live HR but never returns a
 * clock reading): live readings work, but it can't record history until restarted. Explains *why*
 * the dashboard is empty and offers a one-tap restart plus a manual fallback — so the user never has
 * to guess. When [rebootFailed], a restart was already tried and the clock is still dead, so the copy
 * escalates to the hardware force-reset. Port of the macOS `ClockStuckBanner`.
 */
@Composable
fun ClockStuckBanner(rebootFailed: Boolean, onRestart: () -> Unit, modifier: Modifier = Modifier) {
    var restarted by remember { mutableStateOf(false) }
    NoopCard(modifier = modifier, padding = 16.dp) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
            Icon(
                Icons.Filled.Warning,
                contentDescription = null,
                tint = if (rebootFailed) Palette.metricRose else Palette.statusWarning,
                modifier = Modifier.size(20.dp),
            )
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    if (rebootFailed) "Restarting didn't fix the clock" else "Your strap's clock has stopped",
                    style = NoopType.headline, color = Palette.textPrimary,
                )
                Text(
                    if (rebootFailed)
                        "A restart didn't bring the clock back, so the strap still can't record " +
                            "recovery, sleep or strain. A soft restart can't revive a fully-drained " +
                            "clock — you'll need to force-reset the strap by hand."
                    else
                        "Live heart rate still works, but the strap can't record recovery, sleep or " +
                            "strain until its clock is restored — that's why today is empty. This " +
                            "usually happens after the battery runs flat. A restart often clears it; " +
                            "if it doesn't, the steps below force a full reset.",
                    style = NoopType.subhead, color = Palette.textSecondary,
                )
                Button(
                    onClick = { onRestart(); restarted = true },
                    enabled = !restarted,
                    colors = ButtonDefaults.buttonColors(containerColor = Palette.accent),
                ) {
                    Text(
                        when {
                            restarted -> "Restart sent — give it a minute, then reconnect"
                            rebootFailed -> "Try restart again"
                            else -> "Restart strap"
                        }
                    )
                }
                Text(
                    "Force-reset: charge it fully, then pull off the battery pack, hold the sensor " +
                        "button 10–15 s, reattach the pack while still holding, then release. To see " +
                        "past data right now, import your WHOOP export in Data Sources.",
                    style = NoopType.caption, color = Palette.textTertiary,
                )
            }
        }
    }
}
