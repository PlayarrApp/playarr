package io.playarr.mobile.ui

import org.junit.Assert.assertEquals
import org.junit.Test

/** Line breaking of a hero title whose word is wider than the web's 9ch box: words stay whole. */
class PlayarrHeroTitleLinesTest {
    @Test
    fun piecesBreakAfterSpacesAndHyphensOnly() {
        assertEquals(listOf("The ", "Transformations"), webLineBreakPieces("The Transformations"))
        assertEquals(listOf("Misunderstanding"), webLineBreakPieces("Misunderstanding"))
        assertEquals(listOf("Amber-", "Harbour"), webLineBreakPieces("Amber-Harbour"))
    }

    @Test
    fun anOverWidePieceTakesALineOfItsOwn() {
        val widths = listOf(3, 15, 2, 4)
        val fits = { from: Int, to: Int -> widths.subList(from, to).sum() <= 9 }
        assertEquals(3, greedyLineCount(widths.size, fits))
        assertEquals(1, greedyLineCount(1) { _, _ -> false })
        assertEquals(0, greedyLineCount(0) { _, _ -> true })
    }
}
