package io.playarr.mobile.ui

import java.io.File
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
}
