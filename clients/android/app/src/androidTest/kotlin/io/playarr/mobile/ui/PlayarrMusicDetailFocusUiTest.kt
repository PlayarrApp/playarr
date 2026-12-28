package io.playarr.mobile.ui

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.test.platform.app.InstrumentationRegistry
import io.playarr.shared.data.model.Album
import io.playarr.shared.data.model.AlbumDetail
import io.playarr.shared.data.model.AlbumType
import io.playarr.shared.data.model.Availability
import io.playarr.shared.data.model.Track
import io.playarr.shared.data.model.TrackDetail
import io.playarr.shared.data.model.Work
import io.playarr.shared.data.model.WorkChildren
import io.playarr.shared.data.model.WorkDetail
import io.playarr.shared.data.model.WorkKind
import java.time.Instant
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** Verifies TV D-pad focus stays on the transport Play button across inactive/active transitions. */
@OptIn(ExperimentalTestApi::class)
class PlayarrMusicDetailFocusUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Before
    fun enterDpadMode() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
    }

    private fun sampleArtistChildren(): WorkChildren.Artist {
        val albums = (1..3).map { albumIndex ->
            AlbumDetail(
                album = Album(
                    id = "album-$albumIndex",
                    artistWorkId = "artist-1",
                    title = "Sample Album $albumIndex",
                    albumType = AlbumType.entries.first(),
                    releaseDate = null,
                    monitored = true,
                    availability = Availability.entries.first(),
                ),
                tracks = (1..3).map { trackIndex ->
                    TrackDetail(
                        track = Track(
                            id = "album-$albumIndex-track-$trackIndex",
                            albumId = "album-$albumIndex",
                            discNumber = 1,
                            trackNumber = trackIndex,
                            title = "Sample Track $trackIndex",
                            durationSeconds = 180,
                            availability = Availability.entries.first(),
                        ),
                        mediaFileId = "media-$albumIndex-$trackIndex",
                    )
                },
            )
        }
        return WorkChildren.Artist(albums)
    }

    private fun activeTransport(albumId: String): MusicInlineTransportState =
        MusicInlineTransportState(
            activeMediaFileId = "media-1-1",
            activeTitle = "Sample Track 1",
            activeAlbumId = albumId,
            isPlaying = true,
            positionMs = 30_000L,
            durationMs = 180_000L,
            canPrevious = true,
            canNext = true,
            onSeekTo = {},
        )

    @Test
    fun pressingPlayInInactiveBandKeepsFocusOnTransportPlayButton() {
        var transport by mutableStateOf<MusicInlineTransportState?>(null)
        val children = sampleArtistChildren()
        val work = Work(
            id = "artist-1",
            kind = WorkKind.Artist,
            title = "Sample Artist",
            sortTitle = "Sample Artist",
            addedAt = Instant.EPOCH,
            monitored = true,
            availability = Availability.entries.first(),
        )
        compose.setContent {
            Row(Modifier.fillMaxSize()) {
                Button(onClick = {}) { Text("Rail") }
                ExperienceMusicDetailContent(
                    detail = WorkDetail(work, children),
                    children = children,
                    progressByMedia = emptyMap(),
                    initialMediaFileId = null,
                    serverUrl = "http://localhost",
                    accessToken = null,
                    isTelevision = true,
                    canDownload = false,
                    onPlay = { _, albumId -> transport = activeTransport(albumId) },
                    onAddToPlaylist = {},
                    onDownload = {},
                    musicTransport = transport,
                )
            }
        }
        compose.waitForIdle()
        val inactivePlay = compose.onAllNodes(hasContentDescription("Play", substring = true) and hasClickAction()).onFirst()
        inactivePlay.requestFocus()
        compose.waitForIdle()
        compose.onRoot().performKeyInput { pressKey(Key.DirectionCenter) }
        compose.waitForIdle()
        compose.onAllNodes(hasContentDescription("Pause", substring = true) and hasClickAction())
            .onFirst()
            .assertIsFocused()
    }

    @Test
    fun closingPlaybackWhileFocusedInTransportBandKeepsFocusOnTransportPlayButton() {
        var transport by mutableStateOf<MusicInlineTransportState?>(activeTransport("album-1"))
        val children = sampleArtistChildren()
        val work = Work(
            id = "artist-1",
            kind = WorkKind.Artist,
            title = "Sample Artist",
            sortTitle = "Sample Artist",
            addedAt = Instant.EPOCH,
            monitored = true,
            availability = Availability.entries.first(),
        )
        compose.setContent {
            Row(Modifier.fillMaxSize()) {
                Button(onClick = {}) { Text("Rail") }
                ExperienceMusicDetailContent(
                    detail = WorkDetail(work, children),
                    children = children,
                    progressByMedia = emptyMap(),
                    initialMediaFileId = null,
                    serverUrl = "http://localhost",
                    accessToken = null,
                    isTelevision = true,
                    canDownload = false,
                    onPlay = { _, albumId -> transport = activeTransport(albumId) },
                    onAddToPlaylist = {},
                    onDownload = {},
                    musicTransport = transport,
                )
            }
        }
        compose.waitForIdle()
        val activePause = compose.onAllNodes(hasContentDescription("Pause", substring = true) and hasClickAction()).onFirst()
        activePause.requestFocus()
        compose.waitForIdle()
        compose.runOnIdle { transport = null }
        compose.waitForIdle()
        compose.onAllNodes(hasContentDescription("Play", substring = true) and hasClickAction())
            .onFirst()
            .assertIsFocused()
    }
}
