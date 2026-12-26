package io.playarr.mobile.ui

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The television hero title wraps like the web's `h2`, which has no line limit: a long title is never cut. */
class PlayarrHeroTitleUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aLongTitleShowsEveryWord() {
        val title = "Amber Horizon Ensemble Harbour"
        val lines = linesOf(title)
        assertTrue("$lines", lines.size > 2)
        assertEquals(title, lines.joinToString(" "))
    }

    @Test
    fun aWordWiderThanTheBoxStaysWhole() {
        assertEquals(listOf("The", "Misunderstanding"), linesOf("The Misunderstanding"))
    }

    private fun linesOf(title: String): List<String> {
        compose.setContent { WebHeroTitle(title) }
        compose.waitForIdle()
        return compose.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text), useUnmergedTree = true)
            .fetchSemanticsNodes()
            .sortedBy { it.positionInRoot.y }
            .map { node -> node.config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString("") { it.text } }
    }
}
