package io.playarr.mobile.ui

import androidx.compose.ui.graphics.Color
import io.playarr.shared.designsystem.theme.PlayarrWebTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

/** Web `--ink-max`: a focused card's caption is black on the light page and white on the dark one. */
class PlayarrSelectedCaptionInkTest {
    private val initial = PlayarrWebTheme.palette.dark

    @After
    fun restore() = PlayarrWebTheme.select(initial)

    @Test
    fun theSelectedCaptionContrastsWithThePageInBothThemes() {
        PlayarrWebTheme.select(false)
        assertEquals(Color.Black, WebInkMax)
        PlayarrWebTheme.select(true)
        assertEquals(Color.White, WebInkMax)
    }
}
