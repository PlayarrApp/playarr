package io.playarr.mobile.ui

import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Guards the phone player quality button against fixed 42/44 px box overflow on 360 dp screens (mo-8zgk4o). */
class PlayarrPhonePlayerQualityLayoutTest {
    private fun source(): String {
        val candidates = listOf(
            File("src/main/kotlin/io/playarr/mobile/ui/PlayarrPhonePlayer.kt"),
            File("app/src/main/kotlin/io/playarr/mobile/ui/PlayarrPhonePlayer.kt"),
        )
        val file = candidates.firstOrNull { it.isFile }
            ?: error("Could not locate PlayarrPhonePlayer.kt from ${File(".").absolutePath}")
        return file.readText()
    }

    @Test
    fun qualityButtonUsesBoundedIntrinsicPillWithEllipsis() {
        val text = source()
        val start = text.indexOf("val qualityName = playerQualityButtonName(controls)")
        assertTrue("Expected quality button block in PlayarrPhonePlayer.kt", start >= 0)
        val end = text.indexOf("if (onCast != null)", start)
        assertTrue("Expected end of quality button block in PlayarrPhonePlayer.kt", end > start)
        val block = text.substring(start, end)

        assertFalse("Quality button row must not overflow with unbounded = true", "unbounded = true" in block)
        assertFalse("Quality label must not be locked to width(44.dp)", "Modifier.width(44.dp)" in block)
        assertTrue("Quality button must size height from qualityHeight", ".height(qualityHeight)" in block)
        assertTrue("Quality button must set minimum width without locking max width", ".widthIn(min = qualityHeight)" in block)
        assertTrue("Quality label must truncate with ellipsis", "overflow = TextOverflow.Ellipsis" in block)
        assertTrue("Quality label must stay on one line", "maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis" in block)
        assertTrue("Quality label must shrink without squishing the badge", "Modifier.weight(1f, fill = false)" in block)
    }

    @Test
    fun centredFlowArrangementUsesMeasuredSizesAndSpacing() {
        assertEquals(2.dp, CentredFractionalFlowArrangement.spacing)
        val density = Density(density = 1f)
        // Variable-width quality pill (153 px) followed by a 44 px sibling inside 336 px (360 dp - 24 dp padding).
        val sizes = intArrayOf(153, 44)
        val positions = IntArray(sizes.size)
        with(CentredFractionalFlowArrangement) {
            density.arrange(totalSize = 336, sizes = sizes, layoutDirection = LayoutDirection.Ltr, outPositions = positions)
        }
        assertEquals(69, positions[0])
        assertEquals(224, positions[1])
        assertTrue("Sibling must start at least 2 px after pill right", positions[1] >= positions[0] + sizes[0] + 2)
    }

    @Test
    fun centredFlowArrangementFitsEightStandardButtonsOn390DpLine() {
        val density = Density(density = 1f)
        val sizes = IntArray(8) { 44 }
        val positions = IntArray(sizes.size)
        // 390 dp phone minus 12 dp horizontal padding on each side = 366 dp.
        with(CentredFractionalFlowArrangement) {
            density.arrange(totalSize = 366, sizes = sizes, layoutDirection = LayoutDirection.Ltr, outPositions = positions)
        }
        assertEquals(0, positions[0])
        assertEquals(322, positions[7])
        assertEquals(366, positions[7] + sizes[7])
        for (i in 0 until sizes.lastIndex) {
            assertEquals(positions[i] + sizes[i] + 2, positions[i + 1])
        }
    }

    @Test
    fun centredFlowArrangementHandlesEmptyAndOverflowingLines() {
        val density = Density(density = 1f)
        with(CentredFractionalFlowArrangement) {
            density.arrange(totalSize = 336, sizes = intArrayOf(), layoutDirection = LayoutDirection.Ltr, outPositions = intArrayOf())
        }
        val oversized = intArrayOf(380)
        val positions = IntArray(1)
        with(CentredFractionalFlowArrangement) {
            density.arrange(totalSize = 336, sizes = oversized, layoutDirection = LayoutDirection.Ltr, outPositions = positions)
        }
        assertEquals(0, positions[0])
    }
}
