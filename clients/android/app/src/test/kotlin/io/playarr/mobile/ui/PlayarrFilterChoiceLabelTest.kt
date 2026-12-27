package io.playarr.mobile.ui

import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Test

class PlayarrFilterChoiceLabelTest {
    @Test
    fun everyWordStartsWithACapitalAsOnTheWeb() {
        assertEquals("Date Added", cssCapitalize("Date added", Locale.ENGLISH))
        assertEquals("A-Z", cssCapitalize("A-Z", Locale.ENGLISH))
        assertEquals("追加日", cssCapitalize("追加日", Locale.JAPANESE))
    }
}
