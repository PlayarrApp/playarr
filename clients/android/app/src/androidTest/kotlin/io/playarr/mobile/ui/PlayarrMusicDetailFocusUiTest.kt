package io.playarr.mobile.ui

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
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
import io.playarr.shared.designsystem.page.LocalPlayarrFormFactor
import io.playarr.shared.designsystem.page.PlayarrFormFactor
import io.playarr.shared.designsystem.page.PlayarrPageBody
import io.playarr.shared.designsystem.page.PlayarrPageId
import io.playarr.shared.designsystem.page.PlayarrPageLayout
import io.playarr.shared.designsystem.theme.ProvidePlayarrWebPalette
import java.time.Instant
import org.junit.Assert.assertTrue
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

    private fun sampleArtistChildren(
        albumCount: Int = 3,
        trackCount: Int = 3,
        firstAlbumTitle: String = "Sample Album 1",
    ): WorkChildren.Artist {
        val albums = (1..albumCount).map { albumIndex ->
            AlbumDetail(
                album = Album(
                    id = "album-$albumIndex",
                    artistWorkId = "artist-1",
                    title = if (albumIndex == 1) firstAlbumTitle else "Sample Album $albumIndex",
                    albumType = AlbumType.entries.first(),
                    releaseDate = null,
                    monitored = true,
                    availability = Availability.entries.first(),
                ),
                tracks = (1..trackCount).map { trackIndex ->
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

    /** Matches MainActivity.attachBaseContext on a 1080p TV panel: 1920x1080 dp at density 1.0 with the real page header. */
    @Composable
    private fun TvMusicDetailWithRealHeader(
        work: Work,
        children: WorkChildren.Artist,
        transport: MusicInlineTransportState?,
        onPlay: (String, String) -> Unit = { _, _ -> },
        darkTheme: Boolean = true,
    ) {
        CompositionLocalProvider(
            LocalDensity provides Density(density = 1f, fontScale = 1f),
            LocalPlayarrFormFactor provides PlayarrFormFactor.Tv,
        ) {
            ProvidePlayarrWebPalette(dark = darkTheme) {
                PlayarrPageLayout(
                    pageId = PlayarrPageId.Detail,
                    header = playarrPageHeader(
                        title = "Artists",
                        onBack = {},
                        subtitle = work.title,
                        largeTitle = true,
                        countLine = true,
                        backLabel = "Back to Artists",
                        backAsButton = true,
                    ),
                    body = PlayarrPageBody.Bleed,
                ) {
                    ExperienceMusicDetailContent(
                        detail = WorkDetail(work, children),
                        children = children,
                        progressByMedia = emptyMap(),
                        initialMediaFileId = null,
                        serverUrl = "http://localhost",
                        accessToken = null,
                        isTelevision = true,
                        canDownload = false,
                        onPlay = onPlay,
                        onAddToPlaylist = {},
                        onDownload = {},
                        musicTransport = transport,
                    )
                }
            }
        }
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

    @Test
    fun tvLayoutWithRealHeaderKeepsDetailsClearAndTransportVisibleAt1920x1080() {
        val longTitle = "Sample Extended Album Title Wrapping Across Two Lines"
        val children = sampleArtistChildren(albumCount = 10, trackCount = 6, firstAlbumTitle = longTitle)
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
            TvMusicDetailWithRealHeader(
                work = work,
                children = children,
                transport = activeTransport("album-1"),
            )
        }
        compose.waitForIdle()

        // Inside Density(1f, 1f) (matching MainActivity.attachBaseContext at 1080p), the TV canvas is 1920x1080 dp.
        // Note: onRoot().getUnclippedBoundsInRoot() divides by the outer Activity's raw 320 dpi (2.0), which
        // would falsely report 540 dp instead of 1080 dp.
        val viewportBottom = 1080.dp
        val backBounds = compose.onNode(hasContentDescription("Back to Artists")).getUnclippedBoundsInRoot()
        val titleBounds = compose.onAllNodes(hasText(longTitle)).onFirst().getUnclippedBoundsInRoot()
        val pauseBounds = compose.onAllNodes(hasContentDescription("Pause", substring = true) and hasClickAction())
            .onFirst()
            .getUnclippedBoundsInRoot()
        // Match track 2 so we select a LazyColumn row rather than the active track label in the transport band.
        val trackRowBounds = compose.onAllNodes(hasText("Sample Track 2")).onFirst().getUnclippedBoundsInRoot()

        assertTrue(
            "Album title top (${titleBounds.top}) must clear header Back button bottom (${backBounds.bottom})",
            titleBounds.top >= backBounds.bottom,
        )
        val titleHeight = titleBounds.bottom - titleBounds.top
        assertTrue(
            "Two-line 42sp TV album title height ($titleHeight) must be >= 84.dp to avoid vertical line overlap",
            titleHeight >= 84.dp,
        )
        assertTrue(
            "Transport Pause button bottom (${pauseBounds.bottom}) must fit inside viewport ($viewportBottom)",
            pauseBounds.bottom <= viewportBottom,
        )
        assertTrue(
            "Track row (${trackRowBounds.top}..${trackRowBounds.bottom}) must appear below transport (${pauseBounds.bottom}) and inside viewport ($viewportBottom)",
            trackRowBounds.top >= pauseBounds.bottom && trackRowBounds.bottom <= viewportBottom,
        )
    }

    @Test
    fun tvEmptyAlbumsMessageClearsRealHeaderAt1920x1080() {
        val children = WorkChildren.Artist(emptyList())
        val work = Work(
            id = "artist-empty",
            kind = WorkKind.Artist,
            title = "Sample Empty Artist",
            sortTitle = "Sample Empty Artist",
            addedAt = Instant.EPOCH,
            monitored = true,
            availability = Availability.entries.first(),
        )
        compose.setContent {
            TvMusicDetailWithRealHeader(
                work = work,
                children = children,
                transport = null,
            )
        }
        compose.waitForIdle()

        val backBounds = compose.onNode(hasContentDescription("Back to Artists")).getUnclippedBoundsInRoot()
        val emptyTitleBounds = compose.onNodeWithText("No playable albums yet").getUnclippedBoundsInRoot()

        assertTrue(
            "No-albums message top (${emptyTitleBounds.top}) must clear header Back button bottom (${backBounds.bottom})",
            emptyTitleBounds.top >= backBounds.bottom,
        )
    }
}
