package io.playarr.mobile.ui

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Test

class PlayarrStageTest {
    @Test
    fun televisionSizesFollowTheForcedDensity() {
        // Every panel is web's 1920 px canvas, whatever density it reports: 1080p at 320 or 240 dpi, 720p at 213, 4K at 640.
        for ((panel, dpi) in listOf(
            Triple(960, 540, 320) to 160, Triple(1280, 720, 240) to 160, Triple(1920, 1080, 160) to 160,
            Triple(962, 541, 213) to 107, Triple(960, 540, 640) to 320,
        )) {
            val (width, height, from) = panel
            val to = tvCanvasDensityDpi(width, from)
            assertEquals("$panel", dpi, to)
            assertEquals("$panel", 1920f, tvCanvasDp(width, from, to).toFloat(), 6f)
            assertEquals("$panel", 1080f, tvCanvasDp(height, from, to).toFloat(), 6f)
        }
        assertEquals(1920, tvCanvasDp(960, 320, 160))
        assertEquals(1080, tvCanvasDp(540, 320, 160))
    }

    @Test
    fun aSmallTelevisionWindowKeepsTheDefaultDensity() {
        assertEquals(160, tvCanvasDensityDpi(240, 320))
        assertEquals(160, tvCanvasDensityDpi(0, 320))
    }

    @Test
    fun undefinedSizesStayUndefined() {
        assertEquals(0, tvCanvasDp(0, 320, 160))
        assertEquals(540, tvCanvasDp(540, 0, 160))
    }

    @Test
    fun libraryGridTopIsNeverNegative() {
        assertEquals(22.dp, tvLibraryGridTop(162.dp))
        // Web's 128 px minimum is less than the 140 dp header: PaddingValues throws on a negative value.
        assertEquals(0.dp, tvLibraryGridTop(128.dp))
    }
}
