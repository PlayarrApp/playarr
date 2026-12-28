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
import androidx.compose.ui.unit.DpRect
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

    private fun assertWithinWidth(bounds: DpRect, label: String, maxWidthDp: Float = 360f) {
        assertTrue("$label left (${bounds.left}) must be >= 0.dp", bounds.left >= 0.dp)
        assertTrue("$label right (${bounds.right}) must fit within ${maxWidthDp}.dp", bounds.right <= maxWidthDp.dp)
    }

    private fun assertNoOverlap(a: DpRect, b: DpRect, labelA: String, labelB: String) {
        val separateVertically = a.bottom <= b.top || b.bottom <= a.top
        val separateHorizontally = a.right <= b.left || b.right <= a.left
        assertTrue(
            "$labelA ($a) must not overlap $labelB ($b)",
            separateVertically || separateHorizontally,
        )
    }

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
        var fullscreenLabel = ""
        compose.setContent {
            expected = playerQualityButtonName(controls)
            fullscreenLabel = playarrString(PlayarrString.PlayerEnterFullscreen)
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
        val fullscreenBounds = compose.onNodeWithContentDescription(fullscreenLabel).getUnclippedBoundsInRoot()
        val labelText = playarrQualityLabel("Original", 300_000L, includeBitrate = true)
        val labelBounds = compose.onNodeWithText(labelText, useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertWithinWidth(buttonBounds, "Quality button")
        assertWithinWidth(fullscreenBounds, "Fullscreen button")
        assertTrue("Label left (${labelBounds.left}) must stay inside button left (${buttonBounds.left})", labelBounds.left >= buttonBounds.left)
        assertTrue("Label right (${labelBounds.right}) must stay inside button right (${buttonBounds.right})", labelBounds.right <= buttonBounds.right)
        assertNoOverlap(buttonBounds, fullscreenBounds, "Quality button", "Fullscreen button")
    }

    @Test
    fun qualityButtonDoesNotOverlapSiblingsAt360DpWithOptionalControls() {
        val controls = PlayarrPlaybackControls(
            qualityOptions = listOf(
                PlaybackQualityOption("original", "Original", videoBitrateBps = 300_000L),
            ),
            activeQualityId = "original",
        )
        var qualityDesc = ""
        var castDesc = ""
        var healthDesc = ""
        var playOnDesc = ""
        var fullscreenDesc = ""
        compose.setContent {
            qualityDesc = playerQualityButtonName(controls)
            castDesc = playarrString(PlayarrString.CastButtonLabel)
            healthDesc = playarrString(PlayarrString.HealthOpen)
            playOnDesc = playarrString(PlayarrString.RemotePlayOnTitle)
            fullscreenDesc = playarrString(PlayarrString.PlayerEnterFullscreen)
            Box(Modifier.width(360.dp)) {
                PhonePlayerOverlay(
                    visible = true, playbackState = PlaybackState(), timeline = PlayarrPlayerTimeline(), controls = controls,
                    canPrevious = false, canNext = false, scrubPositionMs = null, onScrub = {}, onScrubFinished = {}, onTogglePlayback = {},
                    onPrevious = {}, onNext = {}, openMenu = null, onMenu = {}, onQuality = {}, onAudio = {}, onSubtitle = {},
                    onTogglePlaylist = {}, onMinimise = null, onBack = {}, onHealth = {}, onPlayOnDevice = {}, onCast = {},
                    castConnected = false, onActivity = {},
                )
            }
        }
        compose.waitForIdle()
        val siblings = listOf(
            "Quality button" to compose.onNodeWithContentDescription(qualityDesc).getUnclippedBoundsInRoot(),
            "Cast button" to compose.onNodeWithContentDescription(castDesc).getUnclippedBoundsInRoot(),
            "Health button" to compose.onNodeWithContentDescription(healthDesc).getUnclippedBoundsInRoot(),
            "Play-on button" to compose.onNodeWithContentDescription(playOnDesc).getUnclippedBoundsInRoot(),
            "Fullscreen button" to compose.onNodeWithContentDescription(fullscreenDesc).getUnclippedBoundsInRoot(),
        )
        siblings.forEach { (name, bounds) -> assertWithinWidth(bounds, name) }
        for (i in siblings.indices) {
            for (j in i + 1 until siblings.size) {
                assertNoOverlap(siblings[i].second, siblings[j].second, siblings[i].first, siblings[j].first)
            }
        }
    }

    @Test
    fun longQualityLabelTruncatesWithin360DpWithoutOverlappingSiblings() {
        val longLabel = "Original · 4K HDR10+ · 85.4 Mbps (Direct Play)"
        val controls = PlayarrPlaybackControls(
            qualityOptions = listOf(
                PlaybackQualityOption("long", longLabel),
            ),
            activeQualityId = "long",
        )
        var qualityDesc = ""
        var castDesc = ""
        var healthDesc = ""
        var playOnDesc = ""
        var fullscreenDesc = ""
        compose.setContent {
            qualityDesc = playerQualityButtonName(controls)
            castDesc = playarrString(PlayarrString.CastButtonLabel)
            healthDesc = playarrString(PlayarrString.HealthOpen)
            playOnDesc = playarrString(PlayarrString.RemotePlayOnTitle)
            fullscreenDesc = playarrString(PlayarrString.PlayerEnterFullscreen)
            Box(Modifier.width(360.dp)) {
                PhonePlayerOverlay(
                    visible = true, playbackState = PlaybackState(), timeline = PlayarrPlayerTimeline(), controls = controls,
                    canPrevious = false, canNext = false, scrubPositionMs = null, onScrub = {}, onScrubFinished = {}, onTogglePlayback = {},
                    onPrevious = {}, onNext = {}, openMenu = null, onMenu = {}, onQuality = {}, onAudio = {}, onSubtitle = {},
                    onTogglePlaylist = {}, onMinimise = null, onBack = {}, onHealth = {}, onPlayOnDevice = {}, onCast = {},
                    castConnected = false, onActivity = {},
                )
            }
        }
        compose.waitForIdle()
        val qualityBounds = compose.onNodeWithContentDescription(qualityDesc).getUnclippedBoundsInRoot()
        val labelBounds = compose.onNodeWithText(longLabel, useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertWithinWidth(qualityBounds, "Quality button")
        assertTrue("Label left (${labelBounds.left}) must stay inside button left (${qualityBounds.left})", labelBounds.left >= qualityBounds.left)
        assertTrue("Label right (${labelBounds.right}) must stay inside button right (${qualityBounds.right})", labelBounds.right <= qualityBounds.right)
        val siblings = listOf(
            "Quality button" to qualityBounds,
            "Cast button" to compose.onNodeWithContentDescription(castDesc).getUnclippedBoundsInRoot(),
            "Health button" to compose.onNodeWithContentDescription(healthDesc).getUnclippedBoundsInRoot(),
            "Play-on button" to compose.onNodeWithContentDescription(playOnDesc).getUnclippedBoundsInRoot(),
            "Fullscreen button" to compose.onNodeWithContentDescription(fullscreenDesc).getUnclippedBoundsInRoot(),
        )
        siblings.forEach { (name, bounds) -> assertWithinWidth(bounds, name) }
        for (i in siblings.indices) {
            for (j in i + 1 until siblings.size) {
                assertNoOverlap(siblings[i].second, siblings[j].second, siblings[i].first, siblings[j].first)
            }
        }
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
