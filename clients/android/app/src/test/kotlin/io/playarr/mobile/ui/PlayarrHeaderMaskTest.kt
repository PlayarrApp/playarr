package io.playarr.mobile.ui

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PlayarrHeaderMaskTest {
    @Test
    fun nothingIsHiddenAtRest() = assertNull(headerFade(scrolled = 2f, slop = 3f, full = 48f))

    @Test
    fun theFadeGrowsWithTheScrollThenStops() {
        assertEquals(20f, headerFade(20f, 3f, 48f))
        assertEquals(48f, headerFade(Float.MAX_VALUE, 3f, 48f))
    }

    @Test
    fun otherSourcesStaysClearOfTheSearchFieldWithoutResults() {
        assertTrue(phoneSearchExtrasShift(hasResults = false) > 0.dp)
        assertEquals((-15).dp, phoneSearchExtrasShift(hasResults = true))
    }
}
