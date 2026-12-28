package io.playarr.mobile.ui

import androidx.compose.ui.graphics.Color
import io.playarr.shared.designsystem.theme.PlayarrWebPalette
import kotlin.math.abs

/**
 * Pure layout and presentation helpers for the native Android artist detail page, matching
 * Playarr Web's `MusicDetail.tsx` cover flow, details placement, and inline transport band.
 */
internal enum class MusicDetailSectionOrder {
    CoverFlow,
    TransportBand,
    Details,
    TrackList,
}

/**
 * On phones, stack cover art first, then the inline transport band, then album details,
 * then the track list — matching web `MusicDetail.tsx` so switching albums never moves the art.
 */
internal fun musicDetailPhoneSectionOrder(): List<MusicDetailSectionOrder> = listOf(
    MusicDetailSectionOrder.CoverFlow,
    MusicDetailSectionOrder.TransportBand,
    MusicDetailSectionOrder.Details,
    MusicDetailSectionOrder.TrackList,
)

/**
 * On television, show album details in the left column beside the cover flow, inline transport
 * band, and scrollable track list on the right.
 */
internal fun musicDetailTvBrowserSectionOrder(): List<MusicDetailSectionOrder> = listOf(
    MusicDetailSectionOrder.CoverFlow,
    MusicDetailSectionOrder.TransportBand,
    MusicDetailSectionOrder.TrackList,
)

/** Shortest signed circular distance between [index] and [selectedIndex] in a ring of [count] albums. */
internal fun musicAlbumCircularOffset(index: Int, selectedIndex: Int, count: Int): Int {
    if (count <= 1) return 0
    val normalizedIndex = ((index % count) + count) % count
    val normalizedSelected = ((selectedIndex % count) + count) % count
    val forward = (normalizedIndex - normalizedSelected + count) % count
    val backward = forward - count
    return if (abs(forward) <= abs(backward)) forward else backward
}

/** Circularly steps the selected album index by [delta] within [count] albums. */
internal fun stepMusicAlbumIndex(currentIndex: Int, delta: Int, count: Int): Int {
    if (count <= 0) return 0
    return ((currentIndex + delta) % count + count) % count
}

/** Transform values for one album card in the cover flow, mirroring `.tv-music-album-cover-flow`. */
internal data class MusicCoverFlowTransform(
    val offset: Int,
    val distance: Int,
    val xFraction: Float,
    val rotationYDeg: Float,
    val scale: Float,
    val zIndex: Float,
    val alpha: Float,
    val isSelected: Boolean,
    val isDistant: Boolean,
    val isInteractive: Boolean,
)

internal fun musicCoverFlowTransform(
    index: Int,
    selectedIndex: Int,
    count: Int,
): MusicCoverFlowTransform {
    val offset = musicAlbumCircularOffset(index, selectedIndex, count)
    val distance = abs(offset)
    val isSelected = offset == 0
    val isDistant = distance > 4
    val scale = if (isSelected) {
        1.12f
    } else {
        maxOf(0.70f, 0.91f - distance * 0.055f)
    }
    val rotationYDeg = when {
        isSelected -> 0f
        offset < 0 -> 55f
        else -> -55f
    }
    val zIndex = if (isSelected) 40f else maxOf(1f, 20f - distance.toFloat())
    val alpha = when {
        isDistant -> 0f
        isSelected -> 1f
        else -> 0.86f
    }
    return MusicCoverFlowTransform(
        offset = offset,
        distance = distance,
        xFraction = offset * 0.61f,
        rotationYDeg = rotationYDeg,
        scale = scale,
        zIndex = zIndex,
        alpha = alpha,
        isSelected = isSelected,
        isDistant = isDistant,
        isInteractive = !isDistant,
    )
}

/** State and callbacks driving the inline music transport band on the artist page. */
internal data class MusicInlineTransportState(
    val activeMediaFileId: String? = null,
    val activeTitle: String? = null,
    val activeAlbumId: String? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val canPrevious: Boolean = false,
    val canNext: Boolean = false,
    val onTogglePlayback: () -> Unit = {},
    val onSeekTo: (Long) -> Unit = {},
    val onPrevious: () -> Unit = {},
    val onNext: () -> Unit = {},
)

/** True when [transport] is actively playing [albumId] and that album belongs to the current artist. */
internal fun isMusicAlbumPlaying(
    albumId: String,
    artistAlbumIds: Set<String>,
    transport: MusicInlineTransportState?,
): Boolean {
    if (transport == null || !transport.isPlaying) return false
    return transport.activeAlbumId == albumId && albumId in artistAlbumIds
}

/** True when [transport] belongs to any album on the current artist page. */
internal fun isArtistTransportActive(
    artistAlbumIds: Set<String>,
    transport: MusicInlineTransportState?,
): Boolean {
    val activeAlbumId = transport?.activeAlbumId ?: return false
    return transport.activeMediaFileId != null && activeAlbumId in artistAlbumIds
}

/** Formats playback elapsed/duration timestamps as `m:ss` (clamped at zero). */
internal fun formatMusicTransportTime(ms: Long): String {
    val totalSeconds = (ms.coerceAtLeast(0L) / 1000L)
    val minutes = totalSeconds / 60L
    val seconds = totalSeconds % 60L
    return "$minutes:${seconds.toString().padStart(2, '0')}"
}

/** Computes the clamped scrubber progress fraction in `0f..1f`. */
internal fun musicTransportProgress(positionMs: Long, durationMs: Long): Float {
    if (durationMs <= 0L) return 0f
    return (positionMs.coerceAtLeast(0L).toFloat() / durationMs.toFloat()).coerceIn(0f, 1f)
}

/** Theme-resolved colours for the artist detail page in both dark and light palettes. */
internal data class MusicDetailThemeColors(
    val surface: Color,
    val coverFallback: Color,
    val transportBackground: Color,
    val transportBorder: Color,
    val transportTrack: Color,
    val transportFill: Color,
    val trackRowRest: Color,
    val trackRowSelected: Color,
    val kicker: Color,
    val ink: Color,
    val inkSoft: Color,
    val inkMuted: Color,
    val accent: Color,
    val selectedCaption: Color,
    val visualiserScrimTop: Color,
    val visualiserScrimBottom: Color,
)

internal fun resolveMusicDetailThemeColors(palette: PlayarrWebPalette): MusicDetailThemeColors =
    MusicDetailThemeColors(
        surface = palette.surface,
        coverFallback = palette.surfaceSoft,
        transportBackground = palette.surfaceStrong.copy(alpha = if (palette.dark) 0.78f else 0.90f),
        transportBorder = palette.pillBorder,
        transportTrack = palette.inkMuted.copy(alpha = if (palette.dark) 0.28f else 0.22f),
        transportFill = palette.accent,
        trackRowRest = palette.surfaceStrong.copy(alpha = if (palette.dark) 0.68f else 0.88f),
        trackRowSelected = palette.surfaceSoft.copy(alpha = if (palette.dark) 0.92f else 0.96f),
        kicker = palette.brandInk,
        ink = palette.ink,
        inkSoft = palette.inkSoft,
        inkMuted = palette.inkMuted,
        accent = palette.accent,
        selectedCaption = if (palette.dark) Color.White else Color.Black,
        visualiserScrimTop = Color(0x14080507),
        visualiserScrimBottom = Color(0xAD080507),
    )

/** Computes the seek position in milliseconds when a scrubber interaction finishes, or null if no scrub occurred. */
internal fun resolveMusicScrubSeekMs(
    scrubbing: Boolean,
    scrubValue: Float,
    durationMs: Long,
): Long? {
    if (!scrubbing || durationMs <= 0L) return null
    return (scrubValue.coerceIn(0f, 1f) * durationMs).toLong()
}

/**
 * Resolves the initial album index that receives D-pad focus when the artist page opens,
 * matching web `data-tv-focus-default` on the selected album.
 */
internal fun resolveInitialFocusedAlbumIndex(
    albumIds: List<String>,
    selectedAlbumId: String?,
): Int {
    if (albumIds.isEmpty()) return -1
    val index = selectedAlbumId?.let { id -> albumIds.indexOf(id) } ?: -1
    return if (index >= 0) index else 0
}
