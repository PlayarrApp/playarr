package io.playarr.mobile.ui

import androidx.compose.ui.graphics.Color
import io.playarr.shared.designsystem.theme.PlayarrWebPalette
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PlayarrMusicDetailLayoutTest {
    @Test
    fun `circular offset matches shortest wraparound path`() {
        assertEquals(0, musicAlbumCircularOffset(index = 0, selectedIndex = 0, count = 1))
        assertEquals(0, musicAlbumCircularOffset(index = 2, selectedIndex = 2, count = 6))
        assertEquals(1, musicAlbumCircularOffset(index = 3, selectedIndex = 2, count = 6))
        assertEquals(-1, musicAlbumCircularOffset(index = 1, selectedIndex = 2, count = 6))
        // Shortest wrap from index 5 to selected 0 is -1, not +5.
        assertEquals(-1, musicAlbumCircularOffset(index = 5, selectedIndex = 0, count = 6))
        // Shortest wrap from index 0 to selected 5 is +1, not -5.
        assertEquals(1, musicAlbumCircularOffset(index = 0, selectedIndex = 5, count = 6))
    }

    @Test
    fun `stepping album index wraps circularly in both directions`() {
        assertEquals(0, stepMusicAlbumIndex(currentIndex = 0, delta = 1, count = 0))
        assertEquals(0, stepMusicAlbumIndex(currentIndex = 2, delta = 1, count = 3))
        assertEquals(2, stepMusicAlbumIndex(currentIndex = 0, delta = -1, count = 3))
        assertEquals(1, stepMusicAlbumIndex(currentIndex = 0, delta = 1, count = 4))
    }

    @Test
    fun `cover flow transform matches web perspective values`() {
        val selected = musicCoverFlowTransform(index = 2, selectedIndex = 2, count = 12)
        assertTrue(selected.isSelected)
        assertFalse(selected.isDistant)
        assertTrue(selected.isInteractive)
        assertEquals(0, selected.offset)
        assertEquals(0f, selected.xFraction, 0.0001f)
        assertEquals(0f, selected.rotationYDeg, 0.0001f)
        assertEquals(1.12f, selected.scale, 0.0001f)
        assertEquals(40f, selected.zIndex, 0.0001f)
        assertEquals(1f, selected.alpha, 0.0001f)

        val left = musicCoverFlowTransform(index = 1, selectedIndex = 2, count = 12)
        assertFalse(left.isSelected)
        assertFalse(left.isDistant)
        assertTrue(left.isInteractive)
        assertEquals(-1, left.offset)
        assertEquals(-0.61f, left.xFraction, 0.0001f)
        assertEquals(55f, left.rotationYDeg, 0.0001f)
        assertEquals(0.855f, left.scale, 0.0001f)
        assertEquals(19f, left.zIndex, 0.0001f)
        assertEquals(0.86f, left.alpha, 0.0001f)

        val right = musicCoverFlowTransform(index = 3, selectedIndex = 2, count = 12)
        assertEquals(1, right.offset)
        assertEquals(0.61f, right.xFraction, 0.0001f)
        assertEquals(-55f, right.rotationYDeg, 0.0001f)

        val distant = musicCoverFlowTransform(index = 7, selectedIndex = 2, count = 12)
        assertEquals(5, distant.distance)
        assertTrue(distant.isDistant)
        assertFalse(distant.isInteractive)
        assertEquals(0f, distant.alpha, 0.0001f)
        assertEquals(0.70f, distant.scale, 0.0001f)
    }

    @Test
    fun `phone places cover flow and transport band before details and tracks`() {
        assertEquals(
            listOf(
                MusicDetailSectionOrder.CoverFlow,
                MusicDetailSectionOrder.TransportBand,
                MusicDetailSectionOrder.Details,
                MusicDetailSectionOrder.TrackList,
            ),
            musicDetailPhoneSectionOrder(),
        )
    }

    @Test
    fun `tv right browser places cover flow and transport band before tracks`() {
        assertEquals(
            listOf(
                MusicDetailSectionOrder.CoverFlow,
                MusicDetailSectionOrder.TransportBand,
                MusicDetailSectionOrder.TrackList,
            ),
            musicDetailTvBrowserSectionOrder(),
        )
    }

    @Test
    fun `transport active and playing checks scope strictly to current artist albums`() {
        val artistAlbums = setOf("album-1", "album-2")
        val playing = MusicInlineTransportState(
            activeMediaFileId = "media-1",
            activeTitle = "Sample Track 1",
            activeAlbumId = "album-2",
            isPlaying = true,
            positionMs = 42_000L,
            durationMs = 180_000L,
        )
        assertTrue(isArtistTransportActive(artistAlbums, playing))
        assertTrue(isMusicAlbumPlaying("album-2", artistAlbums, playing))
        assertFalse(isMusicAlbumPlaying("album-1", artistAlbums, playing))

        val paused = playing.copy(isPlaying = false)
        assertTrue(isArtistTransportActive(artistAlbums, paused))
        assertFalse(isMusicAlbumPlaying("album-2", artistAlbums, paused))

        val otherArtist = playing.copy(activeAlbumId = "other-album")
        assertFalse(isArtistTransportActive(artistAlbums, otherArtist))
        assertFalse(isMusicAlbumPlaying("other-album", artistAlbums, otherArtist))

        assertFalse(isArtistTransportActive(artistAlbums, null))
        assertFalse(isMusicAlbumPlaying("album-1", artistAlbums, null))
    }

    @Test
    fun `transport time formatting and progress clamping handle bounds`() {
        assertEquals("0:00", formatMusicTransportTime(-5000L))
        assertEquals("0:00", formatMusicTransportTime(0L))
        assertEquals("1:05", formatMusicTransportTime(65_000L))
        assertEquals("12:34", formatMusicTransportTime(754_999L))

        assertEquals(0f, musicTransportProgress(positionMs = 5000L, durationMs = 0L), 0.0001f)
        assertEquals(0f, musicTransportProgress(positionMs = -100L, durationMs = 1000L), 0.0001f)
        assertEquals(0.25f, musicTransportProgress(positionMs = 250L, durationMs = 1000L), 0.0001f)
        assertEquals(1f, musicTransportProgress(positionMs = 1500L, durationMs = 1000L), 0.0001f)
    }

    @Test
    fun `theme colours follow dark and light palettes distinctly`() {
        val dark = resolveMusicDetailThemeColors(PlayarrWebPalette.Dark)
        val light = resolveMusicDetailThemeColors(PlayarrWebPalette.Light)

        assertEquals(PlayarrWebPalette.Dark.surface, dark.surface)
        assertEquals(PlayarrWebPalette.Dark.ink, dark.ink)
        assertEquals(PlayarrWebPalette.Dark.accent, dark.accent)
        assertEquals(PlayarrWebPalette.Dark.brandInk, dark.kicker)
        assertEquals(Color.White, dark.selectedCaption)

        assertEquals(PlayarrWebPalette.Light.surface, light.surface)
        assertEquals(PlayarrWebPalette.Light.ink, light.ink)
        assertEquals(PlayarrWebPalette.Light.accent, light.accent)
        assertEquals(PlayarrWebPalette.Light.brandInk, light.kicker)
        assertEquals(Color.Black, light.selectedCaption)

        assertNotEquals(dark.surface, light.surface)
        assertNotEquals(dark.ink, light.ink)
        assertNotEquals(dark.transportBackground, light.transportBackground)
        assertNotEquals(dark.trackRowRest, light.trackRowRest)
    }

    @Test
    fun `initial focused album index targets selected album or falls back to first`() {
        assertEquals(-1, resolveInitialFocusedAlbumIndex(emptyList(), null))
        assertEquals(-1, resolveInitialFocusedAlbumIndex(emptyList(), "album-1"))
        assertEquals(0, resolveInitialFocusedAlbumIndex(listOf("album-1", "album-2"), null))
        assertEquals(1, resolveInitialFocusedAlbumIndex(listOf("album-1", "album-2"), "album-2"))
        assertEquals(0, resolveInitialFocusedAlbumIndex(listOf("album-1", "album-2"), "missing-album"))
    }

    @Test
    fun `scrubber seek ignores finish events unless user was actively scrubbing`() {
        assertEquals(null, resolveMusicScrubSeekMs(scrubbing = false, scrubValue = 0f, durationMs = 180_000L))
        assertEquals(null, resolveMusicScrubSeekMs(scrubbing = false, scrubValue = 0.5f, durationMs = 180_000L))
        assertEquals(null, resolveMusicScrubSeekMs(scrubbing = true, scrubValue = 0.5f, durationMs = 0L))
        assertEquals(0L, resolveMusicScrubSeekMs(scrubbing = true, scrubValue = -0.2f, durationMs = 100_000L))
        assertEquals(50_000L, resolveMusicScrubSeekMs(scrubbing = true, scrubValue = 0.5f, durationMs = 100_000L))
        assertEquals(100_000L, resolveMusicScrubSeekMs(scrubbing = true, scrubValue = 1.4f, durationMs = 100_000L))
    }

    @Test
    fun `cover flow window handles 10 plus albums symmetrically when stepping`() {
        val count = 12
        val visibleAt4 = (0 until count).filter { musicCoverFlowTransform(it, selectedIndex = 4, count = count).distance <= 4 }
        val visibleAt5 = (0 until count).filter { musicCoverFlowTransform(it, selectedIndex = 5, count = count).distance <= 4 }
        assertEquals(listOf(0, 1, 2, 3, 4, 5, 6, 7, 8), visibleAt4)
        assertEquals(listOf(1, 2, 3, 4, 5, 6, 7, 8, 9), visibleAt5)
        assertTrue(musicCoverFlowTransform(5, selectedIndex = 5, count = count).isSelected)
        assertTrue(musicCoverFlowTransform(0, selectedIndex = 5, count = count).isDistant)
        assertFalse(musicCoverFlowTransform(9, selectedIndex = 5, count = count).isDistant)
    }
}
