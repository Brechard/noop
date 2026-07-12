package com.noop

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BuildPolicyTest {
    @Test
    fun fullRelease_isHistoryAuthority() {
        assertTrue(BuildPolicy.allowsWhoopHistory(buildHasAuthority = true, isDemo = false))
    }

    @Test
    fun fullDebug_isReadOnly() {
        assertFalse(BuildPolicy.allowsWhoopHistory(buildHasAuthority = false, isDemo = false))
    }

    @Test
    fun demoRelease_isStillReadOnly() {
        assertFalse(BuildPolicy.allowsWhoopHistory(buildHasAuthority = true, isDemo = true))
    }
}
