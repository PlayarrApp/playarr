package io.playarr.mobile.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import io.playarr.shared.data.model.PlaybackQualityOption
import io.playarr.shared.player.PlaybackState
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
}
