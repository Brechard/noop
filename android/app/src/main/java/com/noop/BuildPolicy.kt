package com.noop

/**
 * Compile-time safety boundaries that differ between installable app variants.
 *
 * Stored WHOOP history is a finite device-side queue. Only the full release build may consume and
 * acknowledge it; side-by-side development builds can still exercise live streaming without telling
 * the strap that its retained history is safe to delete. Demo builds are never history authorities,
 * even when assembled as release variants.
 */
object BuildPolicy {
    val canConsumeWhoopHistory: Boolean =
        allowsWhoopHistory(
            buildHasAuthority = BuildConfig.WHOOP_HISTORY_AUTHORITY,
            isDemo = BuildConfig.ENABLE_DEMO,
        )

    internal fun allowsWhoopHistory(buildHasAuthority: Boolean, isDemo: Boolean): Boolean =
        buildHasAuthority && !isDemo
}
