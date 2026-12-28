package io.playarr.mobile.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import io.playarr.shared.data.model.PlaybackQualityOption
import io.playarr.shared.player.PlaybackState
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The phone player's quality button names the selected quality, as the web's `Quality: <level>` button does. */
class PlayarrPhonePlayerUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun qualityButtonAnnouncesTheSelectedQuality() {
        val controls = PlayarrPlaybackControls(
            qualityOptions = listOf(PlaybackQualityOption("original", "Original"), PlaybackQualityOption("medium", "Test level")),
            activeQualityId = "medium",
        )
        var expected = ""
        compose.setContent {
            expected = playerQualityButtonName(controls)
            Box(Modifier.fillMaxSize()) {
                PhonePlayerOverlay(
                    visible = true, playbackState = PlaybackState(), timeline = PlayarrPlayerTimeline(), controls = controls,
                    canPrevious = false, canNext = false, scrubPositionMs = null, onScrub = {}, onScrubFinished = {}, onTogglePlayback = {},
                    onPrevious = {}, onNext = {}, openMenu = null, onMenu = {}, onQuality = {}, onAudio = {}, onSubtitle = {},
                    onTogglePlaylist = {}, onMinimise = null, onBack = {}, onHealth = null, onPlayOnDevice = null, onCast = null,
                    castConnected = false, onActivity = {},
                )
            }
        }
        compose.waitForIdle()
        check("Test level" in expected) { expected }
        compose.onNodeWithContentDescription(expected).assertHasClickAction()
    }

    @Test
    fun qualityButtonAndLabelStayWithin360DpPortraitScreen() {
        val controls = PlayarrPlaybackControls(
            qualityOptions = listOf(
                PlaybackQualityOption("original", "Original", videoBitrateBps = 300_000L),
            ),
            activeQualityId = "original",
        )
        var expected = ""
        compose.setContent {
            expected = playerQualityButtonName(controls)
            Box(Modifier.width(360.dp)) {
                PhonePlayerOverlay(
                    visible = true, playbackState = PlaybackState(), timeline = PlayarrPlayerTimeline(), controls = controls,
                    canPrevious = false, canNext = false, scrubPositionMs = null, onScrub = {}, onScrubFinished = {}, onTogglePlayback = {},
                    onPrevious = {}, onNext = {}, openMenu = null, onMenu = {}, onQuality = {}, onAudio = {}, onSubtitle = {},
                    onTogglePlaylist = {}, onMinimise = null, onBack = {}, onHealth = null, onPlayOnDevice = null, onCast = null,
                    castConnected = false, onActivity = {},
                )
            }
        }
        compose.waitForIdle()
        val buttonBounds = compose.onNodeWithContentDescription(expected).getUnclippedBoundsInRoot()
        val labelText = playarrQualityLabel("Original", 300_000L, includeBitrate = true)
        val labelBounds = compose.onNodeWithText(labelText, useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertTrue("Button left (${buttonBounds.left}) must be >= 0.dp", buttonBounds.left >= 0.dp)
        assertTrue("Button right (${buttonBounds.right}) must fit within 360.dp", buttonBounds.right <= 360.dp)
        assertTrue("Label left (${labelBounds.left}) must stay inside button left (${buttonBounds.left})", labelBounds.left >= buttonBounds.left)
        assertTrue("Label right (${labelBounds.right}) must stay inside button right (${buttonBounds.right})", labelBounds.right <= buttonBounds.right)
    }

    @Test
    fun thePlayerScreenKeepsWhiteSystemBarIconsInTheLightTheme() {
        var player by mutableStateOf(true)
        compose.setContent { if (player) PhonePlayerSystemBars() }
        compose.waitForIdle()
        check(whiteSystemBarIcons(darkTheme = false, playerScreens = phonePlayerScreens))
        player = false
        compose.waitForIdle()
        check(!whiteSystemBarIcons(darkTheme = false, playerScreens = phonePlayerScreens))
        check(whiteSystemBarIcons(darkTheme = true, playerScreens = phonePlayerScreens))
    }

    @Test
    fun aDialogWindowTakesItsOwnSystemBarIconColour() {
        var white by mutableStateOf(false)
        var lightBars: Boolean? = null
        compose.setContent {
            androidx.compose.ui.window.Dialog(onDismissRequest = {}) {
                val view = androidx.compose.ui.platform.LocalView.current
                DialogSystemBarIcons(white)
                androidx.compose.runtime.SideEffect {
                    white
                    val window = (view.parent as androidx.compose.ui.window.DialogWindowProvider).window
                    lightBars = androidx.core.view.WindowCompat.getInsetsController(window, view).isAppearanceLightStatusBars
                }
                Box(Modifier.fillMaxSize())
            }
        }
        compose.waitForIdle()
        check(lightBars == true) { "dark icons expected in the light theme" }
        white = true
        compose.waitForIdle()
        check(lightBars == false) { "white icons expected in the dark theme" }
    }
}
