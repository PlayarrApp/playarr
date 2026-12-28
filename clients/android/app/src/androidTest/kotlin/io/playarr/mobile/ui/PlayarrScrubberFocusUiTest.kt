package io.playarr.mobile.ui

import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import io.playarr.shared.player.PlaybackState
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** The scrubber keeps focus through repeated seeks and source switches, and SELECT only toggles playback. */
@OptIn(ExperimentalTestApi::class)
class PlayarrScrubberFocusUiTest {
    @get:Rule
    val compose = createComposeRule()

    // Phone emulators start in touch mode, where Compose rejects programmatic requestFocus() on focusable() nodes.
    @Before
    fun enterDpadMode() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
    }

    @Test
    fun scrubberKeepsFocusAcrossRepeatedSeeksAndSwitches() {
        val seek = FocusRequester()
        var toggles = 0
        val steps = mutableListOf<Pair<Int, Int>>()
        var switching by mutableStateOf(false)
        var position by mutableStateOf(60_000L)
        compose.setContent {
            PlayarrTelevisionControlBar(
                playbackState = PlaybackState(playWhenReady = true),
                controls = PlayarrPlaybackControls(switching = switching),
                displayedPositionMs = position,
                durationMs = 600_000L,
                bufferedProgress = 0.3f,
                seekDescription = "scrubber",
                seekFocusRequester = seek,
                canPrevious = false,
                canNext = false,
                queue = PlayarrPlaybackQueue(),
                playlistOpen = false,
                seekTargetMs = 90_000L,
                onSeekStep = { direction, repeat -> steps += direction to repeat },
                onScrub = { position = it },
                onScrubFinished = {},
                onTogglePlayback = { toggles++ },
                onPrevious = {},
                onNext = {},
                onMenu = {},
                onTogglePlaylist = {},
                trailing = {},
            )
        }
        compose.runOnUiThread { seek.requestFocus() }
        val scrubber = compose.onNode(androidx.compose.ui.test.hasStateDescription("scrubber"))
        scrubber.assertIsFocused()
        repeat(8) {
            scrubber.performKeyInput { pressKey(Key.DirectionRight) }
            // Each seek flips the control to its switching state and back.
            switching = true
            compose.waitForIdle()
            switching = false
            compose.waitForIdle()
            scrubber.assertIsFocused()
        }
        // Each press is one 10 s scrubber step (the Slider's own 1% step is bypassed): the position is untouched here.
        assertEquals(List(8) { 1 to 0 }, steps)
        assertEquals(60_000L, position)
        compose.onNodeWithText("1:30").assertExists()
        // SELECT toggles playback only and leaves focus (and position) alone.
        val before = position
        scrubber.performKeyInput { pressKey(Key.DirectionCenter) }
        assertEquals(1, toggles)
        assertEquals(before, position)
        scrubber.assertIsFocused()
    }

    /** Extra LEFT and RIGHT presses stay on the row's last control, as on web, though the close button sits above and further right. */
    @Test
    fun controlRowKeepsFocusAtBothEnds() {
        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                Box(Modifier.align(Alignment.TopEnd).size(48.dp).testTag("close").focusable())
                Box(Modifier.align(Alignment.BottomCenter)) {
                    PlayarrTelevisionControlBar(
                        playbackState = PlaybackState(playWhenReady = false),
                        controls = PlayarrPlaybackControls(),
                        displayedPositionMs = 2_000L,
                        durationMs = 60_000L,
                        bufferedProgress = 0.3f,
                        seekDescription = "scrubber",
                        seekFocusRequester = remember { FocusRequester() },
                        canPrevious = false,
                        canNext = false,
                        queue = PlayarrPlaybackQueue(),
                        playlistOpen = false,
                        onScrub = {},
                        onScrubFinished = {},
                        onTogglePlayback = {},
                        onPrevious = {},
                        onNext = {},
                        onMenu = {},
                        onTogglePlaylist = {},
                        trailing = { Box(Modifier.size(64.dp).testTag("last").focusable()) },
                    )
                }
            }
        }
        val last = compose.onNodeWithTag("last")
        last.requestFocus()
        repeat(4) {
            compose.onRoot().performKeyInput { pressKey(Key.DirectionRight) }
            last.assertIsFocused()
        }
        repeat(8) { compose.onRoot().performKeyInput { pressKey(Key.DirectionLeft) } }
        compose.onNodeWithContentDescription("Play").assertIsFocused()
    }
}
