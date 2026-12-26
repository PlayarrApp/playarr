package io.playarr.mobile.ui

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Test

class PlayarrStageTest {
    @Test
    fun televisionSizesFollowTheForcedDensity() {
        // A 1080p television reports 960x540 dp at 320 dpi, a 720p one 962x541 at 213 dpi: both are the panel's pixels at 160 dpi.
        assertEquals(1920, tvCanvasDp(960, 320))
        assertEquals(1080, tvCanvasDp(540, 320))
        assertEquals(720, tvCanvasDp(541, 213))
        assertEquals(1080, tvCanvasDp(1080, 160))
    }

    @Test
    fun undefinedSizesStayUndefined() {
        assertEquals(0, tvCanvasDp(0, 320))
        assertEquals(540, tvCanvasDp(540, 0))
    }

    @Test
    fun libraryGridTopIsNeverNegative() {
        assertEquals(22.dp, tvLibraryGridTop(162.dp))
        // Web's 128 px minimum is less than the 140 dp header: PaddingValues throws on a negative value.
        assertEquals(0.dp, tvLibraryGridTop(128.dp))
    }
}
