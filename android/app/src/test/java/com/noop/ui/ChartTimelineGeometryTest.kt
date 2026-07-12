package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Test

class ChartTimelineGeometryTest {

    @Test fun elapsedTimeControlsHorizontalSpacing() {
        val positions = lineChartTimeXPositions(
            timestamps = listOf(0L, 10L, 70L),
            width = 700f,
        )

        assertEquals(0f, positions[0], 0.001f)
        assertEquals(100f, positions[1], 0.001f)
        assertEquals(700f, positions[2], 0.001f)
    }

    @Test fun missingIntervalsSplitTheStroke() {
        assertEquals(
            listOf(0..2, 3..4),
            lineChartTimestampSegments(
                timestamps = listOf(0L, 300L, 600L, 4_800L, 5_100L),
                maxGapSeconds = 450L,
            ),
        )
    }

    @Test fun continuousBucketsStayInOneSegment() {
        assertEquals(
            listOf(0..3),
            lineChartTimestampSegments(
                timestamps = listOf(0L, 300L, 600L, 900L),
                maxGapSeconds = 450L,
            ),
        )
    }
}
