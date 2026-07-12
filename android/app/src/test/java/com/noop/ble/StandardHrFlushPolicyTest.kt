package com.noop.ble

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StandardHrFlushPolicyTest {

    @Test fun denseStreamFlushesAtTheRowBound() {
        assertFalse(WhoopBleClient.standardHrFlushDue(pendingRows = 29, elapsedMs = 1_000L))
        assertTrue(WhoopBleClient.standardHrFlushDue(pendingRows = 30, elapsedMs = 1_000L))
    }

    @Test fun sparseStreamFlushesAtTheTimeBound() {
        assertFalse(WhoopBleClient.standardHrFlushDue(pendingRows = 1, elapsedMs = 29_999L))
        assertTrue(WhoopBleClient.standardHrFlushDue(pendingRows = 1, elapsedMs = 30_000L))
    }

    @Test fun anEmptyBufferNeverSchedulesAWrite() {
        assertFalse(WhoopBleClient.standardHrFlushDue(pendingRows = 0, elapsedMs = Long.MAX_VALUE))
    }
}
