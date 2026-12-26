package io.playarr.mobile.ui

import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import io.playarr.shared.designsystem.theme.PlayarrWebTheme
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** The player's queue panel and end card are dark in both themes, so their text stays light in the light theme. */
class PlayarrPlayerSurfaceColoursUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Before
    fun light() = PlayarrWebTheme.select(dark = false)

    @After
    fun dark() = PlayarrWebTheme.select(dark = true)

    private fun textLuminance(text: String): Float {
        val results = mutableListOf<TextLayoutResult>()
        val node = compose.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
        node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(results)
        return results.single().layoutInput.style.color.luminance()
    }

    @Test
    fun queuePanelIsReadableInTheLightTheme() {
        val item = PlayarrPlaybackQueueItem("test-file", "Test Movie A")
        compose.setContent {
            PlayarrPlayerPlaylistPanel(PlayarrPlaybackQueue(listOf(item), 0), "", null, isTelevision = false, onClose = {}, onSelect = {})
        }
        assertTrue("heading", textLuminance("UP NEXT") > 0.5f)
        assertTrue("active label", textLuminance("Now playing") > 0.5f)
        val row = compose.onNode(hasText("Test Movie A") and hasClickAction()).captureToImage().asAndroidBitmap()
        // The right edge of the active row is its bare background, under the white title.
        val background = androidx.compose.ui.graphics.Color(row.getPixel(row.width - 24, row.height / 2))
        assertTrue("active row $background", background.luminance() < 0.2f)
    }

    @Test
    fun endCardIsReadableInTheLightTheme() {
        compose.setContent {
            PlayarrEndOfPlaybackOverlay(
                state = PlayarrEndCardState(PlayarrEndCardMode.Standalone),
                item = PlayarrPlaybackQueueItem("test-file", "Test Movie A"),
                nextItem = null, suggestions = emptyList(), isTelevision = false, serverUrl = "", accessToken = null, dispatch = {},
            )
        }
        assertTrue("kicker", textLuminance("FINISHED") > 0.5f)
    }
}
