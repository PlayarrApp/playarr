package io.playarr.mobile.ui

import io.playarr.shared.designsystem.page.parityBackground
import io.playarr.shared.designsystem.page.parityShape
import io.playarr.shared.designsystem.page.parityBox
import io.playarr.shared.designsystem.page.parityPainted
import io.playarr.shared.designsystem.page.playarrEdgeFades
import io.playarr.shared.designsystem.page.PlayarrRingShape
import io.playarr.shared.designsystem.page.playarrFocusRing
import io.playarr.shared.designsystem.page.PlayarrCardMotions
import io.playarr.shared.designsystem.page.mediaCardLift
import io.playarr.shared.designsystem.page.PlayarrPageBody
import io.playarr.shared.designsystem.page.PlayarrPageLayout
import io.playarr.shared.designsystem.page.PlayarrPageId
import io.playarr.shared.designsystem.page.playarrPageMetrics
import io.playarr.shared.designsystem.page.PlayarrEmptyArt
import io.playarr.shared.designsystem.page.PlayarrEmptySpec
import io.playarr.shared.designsystem.page.PlayarrPageState
import io.playarr.shared.designsystem.page.PlayarrEmptyState
import io.playarr.shared.designsystem.page.PlayarrErrorState
import io.playarr.shared.designsystem.page.PlayarrLoadingState
import io.playarr.shared.designsystem.icons.PlayarrWebIcons
import io.playarr.shared.designsystem.component.PlayarrButton
import io.playarr.shared.designsystem.component.PlayarrButtonVariant
import io.playarr.shared.designsystem.component.PlayarrIconButton
import android.util.Log
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import io.playarr.shared.designsystem.theme.FocusMotion
import io.playarr.shared.designsystem.page.background
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import io.playarr.shared.designsystem.component.PlayarrFadeKind
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.PlaylistPlay
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Bookmark
import androidx.compose.material.icons.outlined.CastConnected
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.FilterList
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.BookmarkAdd
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.MusicNote
import androidx.compose.material.icons.outlined.PictureInPictureAlt
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Tv
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import io.playarr.shared.designsystem.page.Surface
import io.playarr.shared.designsystem.page.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.ui.zIndex
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.SkipNext
import androidx.compose.material.icons.outlined.SkipPrevious
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.scale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.invisibleToUser
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.wrapContentHeight
import io.playarr.shared.designsystem.component.PlayarrButtonSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import androidx.navigation.navDeepLink
import coil3.compose.AsyncImage
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import coil3.network.NetworkHeaders
import coil3.network.httpHeaders
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import dagger.hilt.android.lifecycle.HiltViewModel
import io.playarr.mobile.BuildConfig
import io.playarr.mobile.R
import io.playarr.mobile.cast.PlayarrCastAuthRotatedMessage
import io.playarr.mobile.cast.PlayarrCastConnectionState
import io.playarr.mobile.cast.PlayarrCastCredentials
import io.playarr.mobile.cast.PlayarrCastEndSessionMessage
import io.playarr.mobile.cast.PlayarrCastErrorMessage
import io.playarr.mobile.cast.PlayarrCastItem
import io.playarr.mobile.cast.PlayarrCastItemKind
import io.playarr.mobile.cast.PlayarrCastLoadRequest
import io.playarr.mobile.cast.PlayarrCastPlaybackIntent
import io.playarr.mobile.cast.PlayarrCastQueueEntry
import io.playarr.mobile.cast.PlayarrCastRoute
import io.playarr.mobile.cast.PlayarrCastSelectQualityMessage
import io.playarr.mobile.cast.PlayarrCastSelectTracksMessage
import io.playarr.mobile.cast.PlayarrCastSender
import io.playarr.mobile.cast.PlayarrCastSenderPlatform
import io.playarr.mobile.cast.PlayarrCastServer
import io.playarr.mobile.cast.PlayarrCastSession
import io.playarr.mobile.cast.PlayarrCastStateMessage
import io.playarr.mobile.cast.PlayarrCastStopReason
import io.playarr.mobile.cast.PlayarrDelegatedDeviceAuth
import io.playarr.mobile.cast.shouldOfferPlayarrCast
import io.playarr.mobile.connected.PlayarrWorkSourceChoice
import io.playarr.mobile.connected.PlayarrWorkSourceSelector
import io.playarr.shared.auth.TokenStore
import io.playarr.shared.data.events.LiveArea
import io.playarr.shared.data.events.LiveFetchStamp
import io.playarr.shared.data.events.LiveInvalidationBus
import io.playarr.shared.data.events.LiveTarget
import io.playarr.shared.data.model.AlbumDetail
import io.playarr.shared.data.model.CreditResponse
import io.playarr.shared.data.model.EpisodeDetail
import io.playarr.shared.data.model.ImageKind
import io.playarr.shared.data.model.MediaChapter
import io.playarr.shared.data.model.MediaMetadata
import io.playarr.shared.data.model.MediaPlaybackOptionsResponse
import io.playarr.shared.data.model.Playlist
import io.playarr.shared.data.model.PlaybackEventRequest
import io.playarr.shared.data.model.PlaybackInfoResponse
import io.playarr.shared.data.model.PlaybackStopReason
import io.playarr.shared.data.model.ProfileAvatarPreference
import io.playarr.shared.data.model.SeasonDetail
import io.playarr.shared.data.model.TrackDetail
import io.playarr.shared.data.model.LanguageFacetEntry
import io.playarr.shared.data.model.LanguageFacets
import io.playarr.shared.data.model.HomeRailDto
import io.playarr.shared.data.model.Work
import io.playarr.shared.data.model.WorkChildren
import io.playarr.shared.data.model.WorkDetail
import io.playarr.shared.data.model.WorkKind
import io.playarr.shared.data.model.WorkCreditsResponse
import io.playarr.shared.data.model.ResumePlan
import io.playarr.shared.data.model.WatchProgress
import io.playarr.shared.data.model.WatchState
import io.playarr.shared.data.model.UpdateMediaPlaybackPreferencesRequest
import io.playarr.shared.data.model.UpdateWatchProgressRequest
import io.playarr.shared.data.model.ViewSummary
import io.playarr.shared.data.model.wireName
import io.playarr.shared.data.remote.PlayarrApi
import io.playarr.shared.data.remote.PlayarrServerAccess
import io.playarr.shared.data.remote.PlayarrServerAccessResolver
import io.playarr.shared.domain.model.PlayarrError
import io.playarr.shared.domain.model.PlayarrResult
import io.playarr.shared.domain.usecase.BrowseLibraryUseCase
import io.playarr.shared.domain.usecase.GetPlaybackInfoUseCase
import io.playarr.shared.domain.usecase.GetWorkDetailsUseCase
import io.playarr.shared.domain.usecase.ListCatalogKindsUseCase
import io.playarr.shared.domain.usecase.SearchCatalogUseCase
import io.playarr.shared.download.DownloadCandidate
import io.playarr.shared.download.DownloadRepository
import io.playarr.shared.download.OfflineProgressRepository
import io.playarr.shared.player.StreamFormat
import io.playarr.shared.player.PlaybackState
import io.playarr.shared.player.PlayarrPlayer
import io.playarr.shared.player.PlayarrSubtitleTrack
import java.net.URI
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import javax.inject.Inject
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import io.playarr.shared.designsystem.theme.PlayarrWebTheme
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

private data class PlayarrSessionClosure(
    val sessionId: String,
    val positionMs: Long,
    val terminal: PlaybackEventRequest,
)

/** Whether the active Playarr palette is the dark one (drives the key-art filter and glass border tokens). */
internal val webIsDark: Boolean get() = PlayarrWebTheme.palette.dark

/** Web `--ink-max`: the selected card's caption keeps 7:1 contrast over the lifted card's shadow in both themes. */
internal val WebInkMax: Color get() = if (webIsDark) Color.White else Color.Black

/**
 * The web client's own fonts (`--font` Nunito Sans, `--mono` JetBrains Mono, SIL OFL, licences in clients/android/licenses),
 * embedded as the same variable files the web bundles (`docs/parity/fonts`): every weight the web CSS asks for (200 to 1000
 * for Nunito Sans) is a variation of the one file, as in the browser, with the other axes at their defaults. Phone, tablet
 * and television all use them.
 */
internal var webFontFamily: androidx.compose.ui.text.font.FontFamily? = null
/**
 * The few symbols Nunito Sans lacks (play, download, check, chevron, the playback glyph, circle): the web draws them from DejaVu Sans, the
 * browser's own fallback on the reference host, so a subset of it is bundled (clients/android/licenses). Android's own fallback has other advances.
 */
internal val webSymbolFamily: androidx.compose.ui.text.font.FontFamily by lazy {
    androidx.compose.ui.text.font.FontFamily(androidx.compose.ui.text.font.Font(io.playarr.mobile.R.font.dejavu_sans_symbols))
}
/** A symbol drawn from [webSymbolFamily] inside a Nunito Sans text, as a browser falls back for one missing glyph (the line keeps Nunito's metrics). */
internal fun webSymbol(glyph: String): androidx.compose.ui.text.AnnotatedString =
    // Basic Latin (a plain "+") is in Nunito Sans: web draws it from the primary font, so it stays in the text's own family.
    if (glyph.all { it.code < 0x80 }) androidx.compose.ui.text.AnnotatedString(glyph) else
    androidx.compose.ui.text.buildAnnotatedString { withStyle(androidx.compose.ui.text.SpanStyle(fontFamily = webSymbolFamily)) { append(glyph) } }

internal var webMonoFamily: androidx.compose.ui.text.font.FontFamily? = null

@OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)
private fun variableFamily(resId: Int, range: IntProgression): androidx.compose.ui.text.font.FontFamily =
    androidx.compose.ui.text.font.FontFamily(
        range.map { weight ->
            androidx.compose.ui.text.font.Font(
                resId = resId,
                weight = FontWeight(weight),
                variationSettings = androidx.compose.ui.text.font.FontVariation.Settings(
                    FontWeight(weight),
                    androidx.compose.ui.text.font.FontStyle.Normal,
                ),
            )
        },
    )

internal fun setPlayarrWebFont(enabled: Boolean) {
    if (enabled && webFontFamily == null) {
        webFontFamily = variableFamily(io.playarr.mobile.R.font.nunito_sans, 200..1000 step 10)
        webMonoFamily = variableFamily(io.playarr.mobile.R.font.jetbrains_mono, 100..800 step 10)
    } else if (!enabled) {
        webFontFamily = null
        webMonoFamily = null
    }
}

internal fun setPlayarrWebPalette(darkTheme: Boolean) {
    PlayarrWebTheme.select(darkTheme)
}

/** Cubic-bezier matching Playarr Web `focusMotion.transitionEasing`. */
private val PlayarrFocusEasing = CubicBezierEasing(
    FocusMotion.easingControlPoints[0],
    FocusMotion.easingControlPoints[1],
    FocusMotion.easingControlPoints[2],
    FocusMotion.easingControlPoints[3],
)

/**
 * Animated focus scale driven by [FocusMotion] tokens so television tiles
 * grow with the same duration/easing as Playarr Web rather than snapping.
 */
@Composable
internal fun rememberPlayarrFocusScale(
    focused: Boolean,
    focusedScale: Float = FocusMotion.tileFocusScale,
    unfocusedScale: Float = FocusMotion.restScale,
    label: String = "playarrFocusScale",
): Float {
    val scale by animateFloatAsState(
        targetValue = if (focused) focusedScale else unfocusedScale,
        animationSpec = tween(
            durationMillis = FocusMotion.transitionMs,
            easing = PlayarrFocusEasing,
        ),
        label = label,
    )
    return scale
}

internal val WebBackground get() = PlayarrWebTheme.palette.background
internal val WebSurface get() = PlayarrWebTheme.palette.surface
internal val WebSurfaceStrong get() = PlayarrWebTheme.palette.surfaceStrong
internal val WebSurfaceSoft get() = PlayarrWebTheme.palette.surfaceSoft
internal val WebInk get() = PlayarrWebTheme.palette.ink
internal val WebInkSoft get() = PlayarrWebTheme.palette.inkSoft
internal val WebInkMuted get() = PlayarrWebTheme.palette.inkMuted
internal val WebAccent get() = PlayarrWebTheme.palette.accent

/** Old name of [WebAccent] (the accent is not pink). Kept until in-flight branches have moved; removed in A7. */
@Deprecated("Use WebAccent", ReplaceWith("WebAccent"))
internal val WebPink get() = WebAccent

/** Clears the series' remembered resume answers (web "Ask again"); provided by the detail screen. */
/** Network fetches and parsing leave Main on at most two shared workers: more threads only add per-thread allocator arenas (memory). */
private val PlayarrFetchDispatcher = Dispatchers.Default.limitedParallelism(2)
/** Detail page Play pill focus hooks: negotiate the playback info early (web's dwell prefetch) and release it when focus leaves. */
internal class PlayarrPlayPrewarm(val prewarm: (String, PlayarrPlaybackLaunchSettings?) -> Unit, val release: (String) -> Unit)
internal val LocalPlayPrewarm = androidx.compose.runtime.staticCompositionLocalOf<PlayarrPlayPrewarm?> { null }
private const val PREWARM_RELEASE_GRACE_MS = 2_000L
/** Focus dwell before the playback info is negotiated, so a D-pad pass over Play opens no session. */
private const val PLAY_PREWARM_DWELL_MS = 250L
internal val LocalResumeAskAgain = androidx.compose.runtime.staticCompositionLocalOf<((String) -> Unit)?> { null }

/**
 * Web `--card-w` / `--card-w-cover` at 1920 x 1080: the Library grid column, 1033.44 dp of rail split into 3 (thumbnail)
 * or 5 (cover) columns with 25.92 / 19.2 dp gaps, one column more for Small and one fewer for Large.
 */
internal fun tvPosterCardWidth(size: LibraryArtworkSize, cover: Boolean): Dp {
    val step = when (size) { LibraryArtworkSize.Small -> 1; LibraryArtworkSize.Medium -> 0; LibraryArtworkSize.Large -> -1 }
    val cols = (if (cover) 5 else 3) + step
    val gap = if (cover) 19.2f else 25.92f
    return ((1033.44f - (cols - 1) * gap) / cols).dp
}

/** [tvPosterCardWidth] for the screen in force: a tablet takes web's rail for its own viewport (cover drops to 4 columns at 1100 px or less). */
@Composable
internal fun tvPosterCardWidthHere(size: LibraryArtworkSize, cover: Boolean): Dp {
    val scale = LocalStageScale.current
    if (scale == 1f) return tvPosterCardWidth(size, cover)
    val step = when (size) { LibraryArtworkSize.Small -> 1; LibraryArtworkSize.Medium -> 0; LibraryArtworkSize.Large -> -1 }
    val narrow = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * scale <= 1100f
    return webLibraryRail().cardWidth((if (cover) (if (narrow) 4 else 5) else 3) + step, cover)
}

/** Web kicker / eyebrow accent (`#cf3157`), distinct from the neutral palette accent. */
internal val WebKicker = Color(0xFFCF3157)

/** Fraction-sized hero backdrop pinned top-start: `fillMaxSize()` first would make the later fraction a no-op. */
internal fun Modifier.heroBackdrop(isTelevision: Boolean, tvWidthFraction: Float, phoneHeightFraction: Float): Modifier =
    if (isTelevision) composed {
        val stage = LocalStageScale.current
        if (stage == 1f) this.tvHeroBackdrop() else this.tabletHeroBackdrop(stage)
    } else {
        fillMaxWidth().fillMaxHeight(phoneHeightFraction).heroBackdropFade(false)
    }

/**
 * Web `.tv-key-art img` at a tablet viewport: it starts at the nav clearance (`--tv-nav-edge` + 64 px item + 2 x 0.4rem
 * + 2 px + 12 px), is `52vw` minus that clearance wide and 106% of the viewport height tall, scaled 1.04 from its left centre.
 */
private fun Modifier.tabletHeroBackdrop(stage: Float): Modifier = layout { measurable, constraints ->
    val density = this
    val widthCss = 1920f * stage
    val clearanceCss = (widthCss * 0.022f).coerceIn(18f, 44f) + 64f + 12.8f + 2f + 12f
    val start = (clearanceCss / stage * density.density).toInt()
    val width = ((0.52f * widthCss - clearanceCss) / stage * density.density).toInt()
    val height = (constraints.maxHeight * 1.06f).toInt()
    val placeable = measurable.measure(androidx.compose.ui.unit.Constraints.fixed(width, height))
    layout(width + start, constraints.maxHeight) { placeable.place(start, 0) }
}
    .graphicsLayer { scaleX = 1.04f; scaleY = 1.04f; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f) }
    .parityBox("image", opacity = heroArtOpacity(webIsDark))
    .heroBackdropFade(true)

private fun Modifier.tvHeroBackdrop(): Modifier =
    run {
        // Web `.tv-key-art img`: starts at the nav clearance (133.03 px), is 865.35 px wide and 106% (1144.8 px) tall, scaled 1.04
        // from its left centre (so it paints 900 x 1190.6 from x 133), masked to fade out over the last 28%. The box is placed for
        // real: its measured bounds are what the layout export reads.
        layout { measurable, constraints ->
            val start = 133.03.dp.roundToPx()
            val placeable = measurable.measure(androidx.compose.ui.unit.Constraints.fixed(865.35.dp.roundToPx(), 1144.8.dp.roundToPx()))
            layout(start + placeable.width, constraints.maxHeight) { placeable.place(start, 0) }
        }
            .graphicsLayer { scaleX = 1.04f; scaleY = 1.04f; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f) }
            .parityBox("image", opacity = heroArtOpacity(webIsDark))
            .heroBackdropFade(true)
    }

/**
 * Web `.details-panel::before`: a surface band at 94% behind the details panel, from 40% of its width before it to 22%
 * after it and 14% above and below, faded in over its first 22% and out over its last 20%, and masked to fade over the
 * top and bottom 10%. Drawn behind the column, outside its bounds.
 */
internal fun Modifier.detailsPanelBand(): Modifier = drawBehind {
    val scrim = WebSurface.copy(alpha = 0.94f)
    val left = -0.40f * size.width
    val top = -0.14f * size.height
    val w = size.width * 1.62f
    val h = size.height * 1.28f
    val clear = scrim.copy(alpha = 0f)
    drawContext.canvas.saveLayer(androidx.compose.ui.geometry.Rect(left, top, left + w, top + h), androidx.compose.ui.graphics.Paint())
    drawRect(Brush.horizontalGradient(0f to clear, 0.22f to scrim, 0.80f to scrim, 1f to clear, startX = left, endX = left + w), topLeft = Offset(left, top), size = Size(w, h))
    drawRect(Brush.verticalGradient(0f to Color.Transparent, 0.10f to Color.Black, 0.90f to Color.Black, 1f to Color.Transparent, startY = top, endY = top + h), topLeft = Offset(left, top), size = Size(w, h), blendMode = BlendMode.DstIn)
    drawContext.canvas.restore()
}

/** Fraction of the backdrop, from its leading edge, kept fully opaque before the trailing fade (web `.tv-key-art img` mask: 72%). */
internal const val HERO_BACKDROP_FADE_START = 0.72f

/** Fades the trailing edge (end on TV, bottom on phone) to transparent so the artwork dissolves into the surface with no seam. */
private fun Modifier.heroBackdropFade(isTelevision: Boolean): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
            drawContent()
            val stops = arrayOf(0f to Color.Black, HERO_BACKDROP_FADE_START to Color.Black, 1f to Color.Transparent)
            drawRect(
                brush = if (isTelevision) Brush.horizontalGradient(colorStops = stops) else Brush.verticalGradient(colorStops = stops),
                blendMode = BlendMode.DstIn,
            )
        }

/**
 * Scrim laid over listing/detail hero artwork. The copy column sits over the
 * strongest stops so Ink Soft text clears WCAG AA (>= 4.5:1) over the filtered
 * artwork's worst-case pixel in both themes (see [heroScrimWorstCaseContrast]).
 */
internal const val HERO_SCRIM_TEXT_ALPHA = 0.70f

/**
 * The hero scrim. Television mirrors web exactly: `.tv-key-art::after` (a 22% edge fade on the left, top and bottom)
 * plus `.tv-stage-wash` (surface at .94 to .90 over the left 36%, gone by 52%, and at .5 over the right 34%), so the key art
 * shows through everywhere else. Phones keep [heroScrimBrush].
 */
@Composable
internal fun Modifier.heroScrim(isTelevision: Boolean): Modifier {
    if (!isTelevision) return background(heroScrimBrush(false))
    val surface = WebSurface
    val clear = surface.copy(alpha = 0f)
    return drawBehind {
        // `.tv-key-art::after`: 90deg surface to transparent at 22%; 0deg (bottom up) surface to transparent at 22%, back to surface from 82%.
        drawRect(Brush.horizontalGradient(0f to surface, 0.22f to clear, 1f to clear))
        drawRect(Brush.verticalGradient(0f to surface, 0.18f to clear, 0.78f to clear, 1f to surface))
        // `.tv-stage-wash`: surface at .94, .90 at 36%, transparent at 52%; and from the right, .5 fading out by 34%.
        drawRect(Brush.horizontalGradient(0f to surface.copy(alpha = 0.94f), 0.36f to surface.copy(alpha = 0.90f), 0.52f to clear, 1f to clear))
        drawRect(Brush.horizontalGradient(0f to clear, 0.66f to clear, 1f to surface.copy(alpha = 0.5f)))
    }
}

@Composable
internal fun heroScrimBrush(isTelevision: Boolean): Brush {
    val surface = WebSurface
    return if (isTelevision) {
        Brush.horizontalGradient(
            0f to surface.copy(alpha = 0.90f),
            0.15f to surface.copy(alpha = HERO_SCRIM_TEXT_ALPHA),
            0.45f to surface.copy(alpha = HERO_SCRIM_TEXT_ALPHA),
            0.60f to surface.copy(alpha = 0.92f),
            1f to surface,
        )
    } else {
        Brush.verticalGradient(
            0f to surface.copy(alpha = 0.30f),
            0.30f to surface.copy(alpha = 0.55f),
            0.45f to surface.copy(alpha = HERO_SCRIM_TEXT_ALPHA),
            0.60f to surface.copy(alpha = 0.95f),
            1f to surface,
        )
    }
}

/**
 * Worst-case contrast of [text] over hero artwork behind a [surface] scrim of
 * [alpha]. Artwork is always drawn through the key-art filter and opacity
 * (see [heroArtFilter]), so the extreme backdrop pixels are the filtered
 * pure-white and pure-black values composited over [surface]; the lower of the
 * two contrast ratios is returned.
 */
internal fun heroScrimWorstCaseContrast(text: Color, surface: Color, alpha: Float, dark: Boolean): Float {
    fun lin(c: Float) = if (c <= 0.03928f) c / 12.92f else Math.pow(((c + 0.055f) / 1.055f).toDouble(), 2.4).toFloat()
    fun lum(c: Color) = 0.2126f * lin(c.red) + 0.7152f * lin(c.green) + 0.0722f * lin(c.blue)
    val contrast = if (dark) WebGlass.ART_CONTRAST_DARK else WebGlass.ART_CONTRAST_LIGHT
    val brightness = if (dark) WebGlass.ART_BRIGHTNESS_DARK else WebGlass.ART_BRIGHTNESS_LIGHT
    val artAlpha = heroArtOpacity(dark)
    return listOf(0f, 1f).minOf { pixel ->
        val art = heroArtFilteredPixelValue(pixel, contrast, brightness)
        fun channel(surfaceChannel: Float): Float {
            val withArt = art * artAlpha + surfaceChannel * (1f - artAlpha)
            return surfaceChannel * alpha + withArt * (1f - alpha)
        }
        val bg = Color(channel(surface.red), channel(surface.green), channel(surface.blue))
        val a = lum(text) + 0.05f
        val b = lum(bg) + 0.05f
        maxOf(a, b) / minOf(a, b)
    }
}

private fun heroArtFilteredPixelValue(gray: Float, contrast: Float, brightness: Float) = heroArtFilteredGray(gray, contrast, brightness)

/** Ghost button for use over hero artwork: opaque-enough fill and Ink content so it never depends on the backdrop. */
@Composable
internal fun HeroOutlinedButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    PlayarrButton(
        onClick = onClick,
        modifier = modifier,
        variant = PlayarrButtonVariant.Secondary,
        containerColor = WebSurfaceStrong.copy(alpha = 0.88f),
        contentColor = WebInk,
        content = content,
    )
}

internal sealed interface ExperienceLoad<out T> {
    data object Loading : ExperienceLoad<Nothing>
    data class Ready<T>(val value: T) : ExperienceLoad<T>
    data class Failed(val message: PlayarrMessage) : ExperienceLoad<Nothing>
}

private class PlayarrMessageException(val playarrMessage: PlayarrMessage) : IllegalStateException()

@HiltViewModel
internal class PlayarrExperienceViewModel @Inject constructor(
    private val browseLibrary: BrowseLibraryUseCase,
    private val searchCatalog: SearchCatalogUseCase,
    private val listCatalogKinds: ListCatalogKindsUseCase,
    private val tokenStore: TokenStore,
    private val api: PlayarrApi,
    val serverAccessResolver: PlayarrServerAccessResolver,
    val remoteController: io.playarr.mobile.remote.RemoteController,
    val liveBus: LiveInvalidationBus,
    @param:dagger.hilt.android.qualifiers.ApplicationContext private val appContext: android.content.Context,
) : ViewModel() {
    private val homeStamp = LiveFetchStamp()
    private val libraryStamps = mutableMapOf<WorkKind, LiveFetchStamp>()
    private val progressStamp = LiveFetchStamp()
    private val searchStamp = LiveFetchStamp()
    private var homeRefreshJob: Job? = null
    private var searchRefreshJob: Job? = null
    private var lastSearch: SearchArgs? = null

    private data class SearchArgs(val query: String, val mediaType: PlayarrSearchMediaType, val libraryId: String?)

    private val _runtimes = MutableStateFlow<Map<String, Long>>(emptyMap())
    /** Runtime per work id, from its detail (web `useFocusedDetail` + `runtimeLabel`), fetched once per title. */
    val runtimes: StateFlow<Map<String, Long>> = _runtimes.asStateFlow()
    private val runtimeRequested = mutableSetOf<String>()

    fun loadRuntime(workId: String) {
        if (!runtimeRequested.add(workId)) return
        viewModelScope.launch {
            val ms = runCatching { api.getWork(workId).runtimeMs }.getOrNull()?.takeIf { it > 0 } ?: return@launch
            _runtimes.value = _runtimes.value + (workId to ms)
        }
    }

    /** Start of the latest Home fetch (`0` before the first); lets live events skip data already fetched. */
    val homeFetchStartedMs: Long get() = homeStamp.startedMs
    val progressFetchStartedMs: Long get() = progressStamp.startedMs
    val searchFetchStartedMs: Long get() = searchStamp.startedMs
    fun libraryFetchStartedMs(kind: WorkKind): Long = libraryStamps[kind]?.startedMs ?: 0L

    private val _home = MutableStateFlow<ExperienceLoad<List<HomeRail>>>(ExperienceLoad.Loading)
    val home: StateFlow<ExperienceLoad<List<HomeRail>>> = _home.asStateFlow()
    private var homeByKind: Map<WorkKind, List<Work>> = emptyMap()
    private var homeOnDeck: List<PlayarrOnDeckEntry> = emptyList()
    private var serverRails: List<HomeRailDto> = emptyList()
    private var railLanguage = "en"

    /** The rails the server computed for the current app language (empty on failure or an older server). */
    private suspend fun fetchServerRails(): List<HomeRailDto> =
        runCatching { api.homeRails(railLanguage).rails }.getOrDefault(emptyList())

    /** Re-titles the server rails when the app language changes. */
    fun setRailLanguage(code: String) {
        if (code == railLanguage) return
        railLanguage = code
        if (_home.value !is ExperienceLoad.Ready) return
        viewModelScope.launch {
            serverRails = fetchServerRails()
            _home.value = ExperienceLoad.Ready(buildPlayarrHomeRails(homeByKind, homeOnDeck, serverRails))
        }
    }

    /** Re-reads the rails after the user changed their Home customisation in Settings. */
    fun refreshHomeRails() {
        viewModelScope.launch { refreshServerRails() }
    }

    private suspend fun refreshServerRails() {
        serverRails = fetchServerRails()
        if (_home.value is ExperienceLoad.Ready) {
            _home.value = ExperienceLoad.Ready(buildPlayarrHomeRails(homeByKind, homeOnDeck, serverRails))
        }
    }

    private val libraryJobs = mutableMapOf<WorkKind, Job>()
    private var languageJob: Job? = null
    private var facetsJob: Job? = null

    private val _libraries = MutableStateFlow<Map<WorkKind, ExperienceLoad<List<Work>>>>(emptyMap())
    val libraries: StateFlow<Map<WorkKind, ExperienceLoad<List<Work>>>> = _libraries.asStateFlow()
    private val _libraryLoadsComplete = MutableStateFlow<Map<WorkKind, Boolean>>(emptyMap())
    val libraryLoadsComplete: StateFlow<Map<WorkKind, Boolean>> = _libraryLoadsComplete.asStateFlow()
    private val _libraryTotals = MutableStateFlow<Map<WorkKind, Long>>(emptyMap())
    /** The server's catalogue `total` per library, known from the first page. */
    val libraryTotals: StateFlow<Map<WorkKind, Long>> = _libraryTotals.asStateFlow()

    // Audio/subtitle language filters per library (task 183). The matching work
    // ids come from the server (`audio_lang`/`subtitle_lang`); the full library
    // list stays cached and is narrowed to these ids on screen.
    private val _languageSelections = MutableStateFlow<Map<WorkKind, LanguageSelection>>(emptyMap())
    val languageSelections: StateFlow<Map<WorkKind, LanguageSelection>> = _languageSelections.asStateFlow()
    private val _languageMatches = MutableStateFlow<Map<WorkKind, Set<String>>>(emptyMap())
    val languageMatches: StateFlow<Map<WorkKind, Set<String>>> = _languageMatches.asStateFlow()
    private val _languageFacets = MutableStateFlow<LanguageFacets?>(null)
    val languageFacets: StateFlow<LanguageFacets?> = _languageFacets.asStateFlow()

    fun setLanguageSelection(kind: WorkKind, selection: LanguageSelection) {
        _languageSelections.value = _languageSelections.value + (kind to selection)
        languageJob?.cancel()
        if (selection.isEmpty) {
            _languageMatches.value = _languageMatches.value - kind
        } else {
            languageJob = viewModelScope.launch {
                runCatching {
                    val ids = mutableSetOf<String>()
                    var offset = 0L
                    while (true) {
                        val page = api.browseCatalog(
                            kind = kind.wireName(),
                            availableOnly = true,
                            limit = LIBRARY_PAGE_SIZE.toLong(),
                            offset = offset,
                            audioLang = selection.audioParam,
                            subtitleLang = selection.subtitleParam,
                        )
                        ids += page.items.map { it.id }
                        offset += page.items.size
                        if (page.items.size < LIBRARY_PAGE_SIZE) break
                    }
                    ids
                }.onSuccess { _languageMatches.value = _languageMatches.value + (kind to it) }
            }
        }
        loadLanguageFacets(kind, selection)
    }

    /** Available languages for [kind] given the other active filters. */
    fun loadLanguageFacets(kind: WorkKind, selection: LanguageSelection) {
        facetsJob?.cancel()
        facetsJob = viewModelScope.launch {
            _languageFacets.value = runCatching {
                api.catalogLanguages(
                    kind = kind.wireName(),
                    availableOnly = true,
                    audioLang = selection.audioParam,
                    subtitleLang = selection.subtitleParam,
                )
            }.getOrNull()
        }
    }

    private val _search = MutableStateFlow<ExperienceLoad<PlayarrSearchResults>>(
        ExperienceLoad.Ready(PlayarrSearchResults()),
    )
    val search: StateFlow<ExperienceLoad<PlayarrSearchResults>> = _search.asStateFlow()

    private val _searchViews = MutableStateFlow<List<ViewSummary>>(emptyList())
    val searchViews: StateFlow<List<ViewSummary>> = _searchViews.asStateFlow()

    private var searchJob: Job? = null
    private var availableSearchWorkIds: Set<String>? = null
    private val searchAvailabilityMutex = Mutex()

    private val _availableKinds = MutableStateFlow<Set<WorkKind>?>(null)
    val availableKinds: StateFlow<Set<WorkKind>?> = _availableKinds.asStateFlow()

    private val _hasFolders = MutableStateFlow(false)

    /** Whether at least one unsorted-folders root is browsable by this account (shows the Folders destination). */
    val hasFolders: StateFlow<Boolean> = _hasFolders.asStateFlow()

    private val _canDownload = MutableStateFlow<Boolean?>(null)
    val canDownload: StateFlow<Boolean?> = _canDownload.asStateFlow()

    private val _household = MutableStateFlow<io.playarr.shared.data.model.HouseholdStatus?>(null)

    /** The server's household state for the signed-in profile; `null` until known. */
    val household: StateFlow<io.playarr.shared.data.model.HouseholdStatus?> = _household.asStateFlow()

    /**
     * Re-reads the household state. A failed read keeps the last value: the
     * server enforces regardless, this only lets the app say "not right now"
     * before a request fails.
     */
    fun refreshHousehold() {
        viewModelScope.launch {
            runCatching { api.getHouseholdStatus() }.onSuccess { _household.value = it }
        }
    }

    fun clearHousehold() {
        _household.value = null
    }

    /** Asks a guardian for more time; `true` when the request was recorded. */
    suspend fun askGuardian(subject: String): Boolean = runCatching {
        api.createHouseholdApproval(
            io.playarr.shared.data.model.CreateHouseholdApprovalRequest(kind = "time", subject = subject),
        )
    }.isSuccess

    private val _progress = MutableStateFlow<List<WatchProgress>>(emptyList())
    val progress: StateFlow<List<WatchProgress>> = _progress.asStateFlow()

    private val _progressLoaded = MutableStateFlow(false)
    val progressLoaded: StateFlow<Boolean> = _progressLoaded.asStateFlow()

    /** Fetches watch progress once so library cards can show the unwatched dot without visiting Home first. */
    fun ensureProgressLoaded() {
        if (_progressLoaded.value) return
        refreshProgress()
    }

    /** Re-reads watch progress in place; a failed read keeps the rows already shown. */
    fun refreshProgress() {
        viewModelScope.launch {
            progressStamp.begin()
            withContext(PlayarrFetchDispatcher) { runCatching { api.listWatchProgress() }.getOrNull() }?.let {
                _progress.value = it
                _progressLoaded.value = true
            }
        }
    }

    val profileAvatar: StateFlow<ProfileAvatarPreference?> = tokenStore.currentProfileAvatar
        .map { it?.toPlayarrProfileAvatarPreference() }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    private val _playbackQueue = MutableStateFlow(PlayarrPlaybackQueue())
    val playbackQueue: StateFlow<PlayarrPlaybackQueue> = _playbackQueue.asStateFlow()

    val accessToken = tokenStore.accessToken.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)
    val currentUserId = tokenStore.currentUserId.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)
    val currentUserName = tokenStore.currentUserName.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    /** The user whose session the first loads below ran with (the saved one), read once the store answers. */
    private val initialLoadUserId = viewModelScope.async { tokenStore.currentUserId.first() }
    private var initialLoadPending = true

    init {
        loadAvailableKinds()
        loadHome()
        viewModelScope.launch {
            // Saved sessions from before the display name was resolved hold the typed username.
            syncProfileDisplayName(
                savedName = tokenStore.currentUserName.first(),
                listProfiles = { api.listAvailableProfiles() },
                saveIdentity = { id, name -> tokenStore.saveIdentity(id, name) },
            )
        }
        viewModelScope.launch {
            while (isActive) {
                refreshCapabilities()
                delay(CAPABILITIES_POLL_MS)
            }
        }
        // Cheap, account-wide state refreshes in place whenever the server says it moved
        // (watched state from another device, household and capability edits).
        viewModelScope.launch {
            liveBus.refetchTriggers(setOf(LiveTarget(LiveArea.Progress))) { progressStamp.startedMs }
                .collect { if (_progressLoaded.value) refreshProgress() }
        }
        viewModelScope.launch {
            liveBus.refetchTriggers(setOf(LiveTarget(LiveArea.Household), LiveTarget(LiveArea.Account))) { 0L }
                .collect {
                    if (_household.value != null) refreshHousehold()
                    refreshCapabilities()
                }
        }
    }

    private fun loadAvailableKinds() {
        viewModelScope.launch {
            _hasFolders.value = runCatching { api.listFolderRoots().roots.isNotEmpty() }.getOrDefault(false)
        }
        viewModelScope.launch {
            _availableKinds.value = when (val result = listCatalogKinds()) {
                is PlayarrResult.Success -> result.value.toSet()
                is PlayarrResult.Failure -> emptySet()
            }
        }
    }

    fun loadHome() {
        launchHome(silent = false)
    }

    /** After a player exit: once the final progress write lands, re-read Home so On deck shows the new position. */
    fun refreshHomeAfterPlayback(saved: Job?) {
        viewModelScope.launch {
            saved?.join()
            refreshProgress()
            refreshHome()
        }
    }

    /** Live-event / fallback refresh: rebuilds the rails in place, keeping the current ones until the new arrive. */
    fun refreshHome() {
        homeRefreshJob?.cancel()
        homeRefreshJob = launchHome(silent = true)
    }

    private fun launchHome(silent: Boolean): Job {
        // Fetch and parse on Default: Main is busy composing Home's first frame; only the state writes below go back to Main.
        return viewModelScope.launch {
            android.os.Trace.beginSection("pl:launchHome_start"); android.os.Trace.endSection()
            homeStamp.begin()
            if (!silent) _home.value = ExperienceLoad.Loading
            val progressRequest = async { runCatching { api.listWatchProgress() }.getOrNull() }
            // Series with several ways to continue are shown as a stacked card (ask on Home).
            val plansRequest = async {
                runCatching { api.listResumePlans() }.getOrDefault(emptyList()).filter { it.isStacked }
            }
            val railsRequest = async { fetchServerRails() }
            val kinds = listOf(WorkKind.Movie, WorkKind.Series, WorkKind.Site)
            val results = kinds.map { kind ->
                async { kind to browseLibrary(kind = kind, availableOnly = true, sort = "recent", limit = 36) }
            }.awaitAll()
            val failure = results.firstNotNullOfOrNull { (_, result) ->
                (result as? PlayarrResult.Failure)?.error
            }
            if (silent && (results.any { it.second is PlayarrResult.Failure } || progressRequest.await() == null)) {
                return@launch
            }
            if (failure != null && results.all { it.second is PlayarrResult.Failure }) {
                _home.value = ExperienceLoad.Failed(
                    failure.userMessageForExperience(PlayarrString.ErrorSubjectHome),
                )
                return@launch
            }
            val byKind = results.associate { (kind, result) ->
                kind to ((result as? PlayarrResult.Success)?.value ?: emptyList())
            }
            val progressRows = progressRequest.await()
            val progress = progressRows ?: emptyList()
            val stackedPlans = plansRequest.await().associateBy(ResumePlan::seriesWorkId)
            val resumableRows = progress
                .asSequence()
                .filter { it.state == WatchState.PartWatched }
                .sortedByDescending { it.updatedAt.orEmpty() }
                .distinctBy(WatchProgress::workId)
                .take(10)
                .toList()
            val fromRows = resumableRows.map { row ->
                async {
                    runCatching { api.getWork(row.workId) }
                        .getOrNull()
                        ?.let { resolvePlayarrOnDeckEntry(it, row, stackedPlans[row.workId]) }
                }
            }
            // Series that need a choice but have no part-watched episode still belong here.
            val rowWorkIds = resumableRows.mapTo(mutableSetOf(), WatchProgress::workId)
            val fromPlans = stackedPlans.values
                .filter { it.seriesWorkId !in rowWorkIds }
                .take((10 - resumableRows.size).coerceAtLeast(0))
                .map { plan ->
                    async {
                        runCatching { api.getWork(plan.seriesWorkId) }
                            .getOrNull()
                            ?.let { resolvePlayarrOnDeckEntry(it, null, plan) }
                    }
                }
            val onDeck = (fromRows + fromPlans).awaitAll().filterNotNull()
            val rails = railsRequest.await()
            android.os.Trace.beginSection("pl:launchHome_fetched"); android.os.Trace.endSection()
            val ready = android.os.Trace.beginSection("pl:buildHomeRails").let {
                try { ExperienceLoad.Ready(buildPlayarrHomeRails(byKind, onDeck, rails)) } finally { android.os.Trace.endSection() }
            }
            withContext(Dispatchers.Main.immediate) {
                android.os.Trace.beginSection("pl:home_state_set"); android.os.Trace.endSection()
                _progress.value = progress
                if (progressRows != null) _progressLoaded.value = true
                homeByKind = byKind
                homeOnDeck = onDeck
                serverRails = rails
                _home.value = ready
            }
        }
    }

    /**
     * The signed-in user changed (or appeared). The first user the screen sees is normally the saved session whose data the
     * ViewModel's own initial loads already fetch: loading it all a second time only competes with Home's first paint.
     */
    fun reloadForProfile(userId: String) {
        viewModelScope.launch {
            if (initialLoadPending) {
                initialLoadPending = false
                if (initialLoadUserId.await() == userId) {
                    refreshProfileAvatar()
                    return@launch
                }
            }
            reloadForProfileNow()
        }
    }

    private fun reloadForProfileNow() {
        // Libraries a screen has already asked for are reloaded for the new profile; otherwise a library opened as the
        // first screen (a restored route) was left without data.
        val openLibraries = (libraryJobs.keys + _libraries.value.keys).toSet()
        libraryJobs.values.forEach(Job::cancel)
        libraryJobs.clear()
        _availableKinds.value = null
        _canDownload.value = null
        _libraries.value = emptyMap()
        _languageSelections.value = emptyMap()
        _languageMatches.value = emptyMap()
        _languageFacets.value = null
        searchJob?.cancel()
        availableSearchWorkIds = null
        _search.value = ExperienceLoad.Ready(PlayarrSearchResults())
        _searchViews.value = emptyList()
        loadAvailableKinds()
        loadHome()
        openLibraries.forEach(::loadLibrary)
        viewModelScope.launch {
            refreshCapabilities()
            refreshProfileAvatar()
        }
    }

    fun refreshProfileAvatar() {
        viewModelScope.launch {
            val preference = runCatching { api.getProfileAvatar().preference }.getOrNull() ?: return@launch
            val serverUrl = tokenStore.currentServerUrl.first() ?: return@launch
            val userId = tokenStore.currentUserId.first() ?: return@launch
            tokenStore.saveProfileAvatar(serverUrl, userId, preference.toSavedProfileAvatar())
        }
    }

    private suspend fun refreshCapabilities() {
        // Offline (the one time downloads matter most) the call fails: keep the last answer the server gave on this device.
        val prefs = appContext.getSharedPreferences("playarr_capabilities", android.content.Context.MODE_PRIVATE)
        val fresh = runCatching { api.getSelfCapabilities().canDownload }.getOrNull()
        if (fresh != null) prefs.edit().putBoolean("can_download", fresh).apply()
        _canDownload.value = fresh ?: prefs.getBoolean("can_download", false)
    }

    /**
     * Re-pages [kind] in place and swaps the list in one step, so the visible
     * list (and its scroll position and focus) is untouched until the new data is complete.
     */
    fun refreshLibrary(kind: WorkKind) {
        if (_libraries.value[kind] !is ExperienceLoad.Ready) return loadLibrary(kind)
        libraryJobs.remove(kind)?.cancel()
        libraryJobs[kind] = viewModelScope.launch {
            _libraryLoadsComplete.value = _libraryLoadsComplete.value + (kind to false)
            libraryStamps.getOrPut(kind) { LiveFetchStamp() }.begin()
            var offset = 0L
            var loaded = emptyList<Work>()
            while (true) {
                val result = browseLibrary(
                    kind = kind,
                    availableOnly = true,
                    sort = "title",
                    limit = LIBRARY_PAGE_SIZE,
                    offset = offset,
                )
                if (result !is PlayarrResult.Success) return@launch
                loaded = mergeLibraryPage(loaded, result.value)
                offset += result.value.size
                if (result.value.size < LIBRARY_PAGE_SIZE) break
            }
            _libraries.value = _libraries.value + (kind to ExperienceLoad.Ready(loaded))
            _libraryLoadsComplete.value = _libraryLoadsComplete.value + (kind to true)
        }
    }

    fun loadLibrary(kind: WorkKind) {
        if (_libraries.value[kind] is ExperienceLoad.Ready) return
        libraryJobs.remove(kind)?.cancel()
        libraryStamps.getOrPut(kind) { LiveFetchStamp() }.begin()
        libraryJobs[kind] = viewModelScope.launch {
            _libraries.value = _libraries.value + (kind to ExperienceLoad.Loading)
            _libraryLoadsComplete.value = _libraryLoadsComplete.value + (kind to false)
            // Page through the whole catalogue as Playarr Web does (200 per
            // request): the first page is shown immediately and later pages
            // are appended while the viewer browses.
            var offset = 0L
            var loaded = emptyList<Work>()
            var complete = false
            while (true) {
                val result = browseLibrary.page(
                    kind = kind,
                    availableOnly = true,
                    sort = "title",
                    limit = LIBRARY_PAGE_SIZE,
                    offset = offset,
                )
                when (result) {
                    is PlayarrResult.Success -> {
                        result.value.total?.let { _libraryTotals.value = _libraryTotals.value + (kind to it) }
                        val page = result.value.items
                        loaded = mergeLibraryPage(loaded, page)
                        _libraries.value = _libraries.value + (kind to ExperienceLoad.Ready(loaded))
                        offset += page.size
                        if (page.size < LIBRARY_PAGE_SIZE) {
                            complete = true
                            break
                        }
                    }
                    is PlayarrResult.Failure -> {
                        // A cancelled load (profile reload) is not an error; the replacement load reports its own result.
                        kotlinx.coroutines.currentCoroutineContext().ensureActive()
                        // Keep whatever has loaded; only a failed first page is an error.
                        if (loaded.isEmpty()) {
                            _libraries.value = _libraries.value + (
                                kind to ExperienceLoad.Failed(
                                    result.error.userMessageForExperience(kind.playarrPluralKey()),
                                )
                                )
                        }
                        break
                    }
                }
            }
            _libraryLoadsComplete.value = _libraryLoadsComplete.value + (kind to complete)
        }
    }

    fun prepareSearch() {
        viewModelScope.launch {
            _searchViews.value = runCatching { api.listViews() }.getOrDefault(emptyList())
        }
        // Warm the availability index as soon as Search opens (Playarr Web does the
        // same) so the first query does not wait on a full catalogue crawl.
        viewModelScope.launch {
            try {
                loadAvailableSearchWorkIds()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Throwable) {
                // The query path retries and reports failures itself.
            }
        }
    }

    fun search(
        query: String,
        mediaType: PlayarrSearchMediaType = PlayarrSearchMediaType.All,
        libraryId: String? = null,
        debounce: Boolean = true,
    ) {
        searchJob?.cancel()
        searchRefreshJob?.cancel()
        val normalised = query.trim()
        lastSearch = SearchArgs(normalised, mediaType, libraryId).takeIf { normalised.isNotEmpty() }
        if (normalised.isEmpty()) {
            _search.value = ExperienceLoad.Ready(PlayarrSearchResults())
            return
        }
        searchJob = viewModelScope.launch {
            if (debounce) delay(SEARCH_DEBOUNCE_MS)
            searchStamp.begin()
            _search.value = ExperienceLoad.Loading
            try {
                _search.value = ExperienceLoad.Ready(computeSearch(normalised, mediaType, libraryId))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                _search.value = ExperienceLoad.Failed(
                    (error as? PlayarrMessageException)?.playarrMessage
                        ?: error.message?.takeIf(String::isNotBlank)?.let(PlayarrMessage::Dynamic)
                        ?: PlayarrMessage.Localized(PlayarrString.ErrorUnableSearch),
                )
            }
        }
    }

    /** Runs one search (catalogue, availability index, library view, playlists); throws on failure. */
    private suspend fun computeSearch(
        normalised: String,
        mediaType: PlayarrSearchMediaType,
        libraryId: String?,
    ): PlayarrSearchResults = kotlinx.coroutines.coroutineScope {
        val includesWorks = mediaType != PlayarrSearchMediaType.Playlist &&
            mediaType != PlayarrSearchMediaType.Game
        val worksRequest = async {
            if (!includesWorks) return@async emptyList()
            when (val result = searchCatalog(normalised, limit = SEARCH_LIMIT)) {
                is PlayarrResult.Success -> result.value
                is PlayarrResult.Failure -> throw PlayarrMessageException(
                    result.error.userMessageForExperience(PlayarrString.ErrorSubjectSearch),
                )
            }
        }
        val availableIdsRequest = async {
            if (includesWorks) loadAvailableSearchWorkIds() else emptySet()
        }
        val libraryIdsRequest = async {
            if (includesWorks && libraryId != null) {
                api.resolveView(libraryId, limit = SEARCH_LIBRARY_LIMIT).items.mapTo(mutableSetOf(), Work::id)
            } else {
                null
            }
        }
        val playlistsRequest = async {
            if (libraryId == null && mediaType in setOf(
                    PlayarrSearchMediaType.All,
                    PlayarrSearchMediaType.Playlist,
                )
            ) {
                try {
                    api.listPlaylists()
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Throwable) {
                    if (mediaType == PlayarrSearchMediaType.Playlist) throw error
                    emptyList()
                }
            } else {
                emptyList()
            }
        }
        val works = filterPlayarrSearchWorks(
            works = worksRequest.await(),
            availableWorkIds = availableIdsRequest.await(),
            mediaType = mediaType,
            libraryWorkIds = libraryIdsRequest.await(),
        )
        val playlists = filterPlayarrSearchPlaylists(
            playlists = playlistsRequest.await(),
            query = normalised,
            mediaType = mediaType,
            libraryId = libraryId,
        )
        PlayarrSearchResults(works, playlists)
    }

    /** Live-event / fallback refresh: re-runs the last query in place, keeping the shown results until the new arrive. */
    fun refreshSearch() {
        val last = lastSearch ?: return
        searchRefreshJob?.cancel()
        searchRefreshJob = viewModelScope.launch {
            searchStamp.begin()
            // Library events change which works are available; rebuild the index on the next query.
            searchAvailabilityMutex.withLock { availableSearchWorkIds = null }
            val results = try {
                computeSearch(last.query, last.mediaType, last.libraryId)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Throwable) {
                return@launch
            }
            if (lastSearch == last) _search.value = ExperienceLoad.Ready(results)
        }
    }

    private suspend fun loadAvailableSearchWorkIds(): Set<String> = searchAvailabilityMutex.withLock {
        availableSearchWorkIds?.let { return@withLock it }
        // Every catalogue call costs the server a roughly fixed few seconds whatever the page size
        // (measured on a 2.7k-title library: 3 s at limit=1, 4.5 s at limit=1000), so walking the
        // index page by page took 6+ sequential round trips. Ask for a big first page, then fetch
        // whatever is left concurrently using the page size the server actually honoured.
        val first = api.browseCatalog(availableOnly = true, limit = SEARCH_AVAILABILITY_PAGE_SIZE, offset = 0L)
        val ids = first.items.mapTo(mutableSetOf(), Work::id)
        val total = first.total
        if (first.items.isNotEmpty() && total != null && first.items.size < total) {
            val pageSize = first.items.size.toLong()
            val offsets = generateSequence(pageSize) { it + pageSize }.takeWhile { it < total }.toList()
            kotlinx.coroutines.coroutineScope {
                offsets.map { offset ->
                    async { api.browseCatalog(availableOnly = true, limit = pageSize, offset = offset) }
                }.awaitAll()
            }.forEach { page -> page.items.mapTo(ids, Work::id) }
        } else if (total == null && first.items.size.toLong() >= SEARCH_AVAILABILITY_PAGE_SIZE) {
            // No total reported: walk on sequentially until a short page.
            var offset = first.items.size.toLong()
            while (true) {
                val page = api.browseCatalog(availableOnly = true, limit = SEARCH_AVAILABILITY_PAGE_SIZE, offset = offset)
                page.items.mapTo(ids, Work::id)
                offset += page.items.size
                if (page.items.size < SEARCH_AVAILABILITY_PAGE_SIZE) break
            }
        }
        ids.toSet().also { availableSearchWorkIds = it }
    }

    fun markWork(work: Work, watched: Boolean) {
        viewModelScope.launch {
            val detail = runCatching { api.getWork(work.id) }.getOrNull() ?: return@launch
            val existing = _progress.value.associateBy(WatchProgress::mediaFileId)
            detail.mediaFileIds().forEach { mediaFileId ->
                val current = existing[mediaFileId]
                val duration = current?.durationMs?.takeIf { it > 0 } ?: 1L
                runCatching {
                    api.updateWatchProgress(
                        mediaFileId,
                        UpdateWatchProgressRequest(
                            positionMs = if (watched) duration else 0L,
                            durationMs = duration,
                            completed = watched,
                        ),
                    )
                }
            }
            loadHome()
        }
    }

    /**
     * Home's stacked Continue Watching card: reports the pick (so declined
     * gaps and rewatch answers are remembered) and returns the series' watch
     * order, or null when the series cannot be loaded.
     */
    suspend fun resumeQueueFor(
        seriesWorkId: String,
        option: io.playarr.shared.data.model.ResumeOption,
    ): List<PlayarrPlaybackQueueItem>? {
        runCatching {
            api.recordResumeChoice(
                seriesWorkId,
                io.playarr.shared.data.model.ResumeChoiceRequest(option.kind, option.episodeId),
            )
        }
        return runCatching { api.getWork(seriesWorkId).playarrPlaybackQueueItems() }.getOrNull()
    }

    fun startPlayback(
        mediaFileId: String,
        orderedItems: List<PlayarrPlaybackQueueItem>,
        startPositionMs: Long? = null,
        launchSettings: PlayarrPlaybackLaunchSettings? = null,
    ) {
        _playbackQueue.value = playarrPlaybackQueue(mediaFileId, orderedItems, startPositionMs, launchSettings)
    }

    fun movePlayback(delta: Int) {
        _playbackQueue.value = _playbackQueue.value.move(delta)
    }

    fun selectPlayback(index: Int) {
        _playbackQueue.value = _playbackQueue.value.select(index)
    }

    fun clearPlayback() {
        _playbackQueue.value = PlayarrPlaybackQueue()
    }

}

/** Lets a detail page report which top-level nav section it belongs to (null on leave). */
internal val LocalDetailSection = androidx.compose.runtime.staticCompositionLocalOf<(String?) -> Unit> { {} }

/** Top-level nav route that owns works of [kind]. */
internal fun navRouteForKind(kind: WorkKind): String? = when (kind) {
    WorkKind.Series -> "series"
    WorkKind.Movie -> "movies"
    WorkKind.Artist -> "music"
    WorkKind.Site -> "sites"
    else -> null
}

@Composable
internal fun ReportDetailSection(kind: WorkKind) {
    val report = LocalDetailSection.current
    DisposableEffect(kind) {
        report(navRouteForKind(kind))
        onDispose { report(null) }
    }
}

internal data class ExperienceDestination(
    val route: String,
    val label: PlayarrString,
    val icon: ImageVector,
    val kind: WorkKind? = null,
    /** Hidden until an administrator has enabled at least one folder this account may browse. */
    val requiresFolders: Boolean = false,
)

internal enum class LibraryViewMode { List, Screen, Cover, CoverFlow }
internal enum class LibraryArtworkSize { Small, Medium, Large }

internal val experienceDestinations = listOf(
    ExperienceDestination("downloads", PlayarrString.NavDownloads, PlayarrWebIcons.Downloads),
    ExperienceDestination("search", PlayarrString.NavSearch, PlayarrWebIcons.Search),
    ExperienceDestination("home", PlayarrString.NavHome, PlayarrWebIcons.Home),
    ExperienceDestination("series", PlayarrString.NavSeries, PlayarrWebIcons.Series, WorkKind.Series),
    ExperienceDestination("movies", PlayarrString.NavMovies, PlayarrWebIcons.Movies, WorkKind.Movie),
    ExperienceDestination("sites", PlayarrString.NavSites, PlayarrWebIcons.Sites, WorkKind.Site),
    ExperienceDestination("music", PlayarrString.NavMusic, PlayarrWebIcons.Music, WorkKind.Artist),
    ExperienceDestination("folders", PlayarrString.NavFolders, PlayarrWebIcons.Folders, requiresFolders = true),
    ExperienceDestination("playlists", PlayarrString.NavPlaylists, PlayarrWebIcons.Playlists),
    ExperienceDestination("watchlist", PlayarrString.NavWatchlist, PlayarrWebIcons.Watchlist),
    ExperienceDestination("requests", PlayarrString.NavRequests, PlayarrWebIcons.Requests),
    ExperienceDestination("calendar", PlayarrString.NavCalendar, PlayarrWebIcons.Calendar),
)

internal fun visibleExperienceDestinations(
    availableKinds: Set<WorkKind>?,
    canDownload: Boolean?,
    hasFolders: Boolean = false,
): List<ExperienceDestination> = if (availableKinds == null) {
    emptyList()
} else {
    experienceDestinations.filter { destination ->
        (destination.kind == null || availableKinds.contains(destination.kind)) &&
            (destination.route != "downloads" || canDownload == true) &&
            (!destination.requiresFolders || hasFolders)
    }
}

internal fun televisionDestinationGroups(
    destinations: List<ExperienceDestination>,
): List<List<ExperienceDestination>> = listOf(
    destinations.filter { it.route in setOf("downloads", "search") },
    destinations.filter { it.route in setOf("home", "series", "movies", "sites", "music", "folders") },
    destinations.filter { it.route in setOf("playlists", "watchlist", "requests", "calendar") },
).filter(List<ExperienceDestination>::isNotEmpty)

/** Hairlines drawn by the web as a translucent line colour: light ink on dark, dark ink on light (alpha per CSS). */
private fun webHairline(darkAlpha: Float, lightAlpha: Float): Color =
    if (webIsDark) Color(0xFFDFDCDD).copy(alpha = darkAlpha) else Color(0xFF382621).copy(alpha = lightAlpha)
internal val WebPillBorder: Color get() = webHairline(0.1527f, 0.1838f)
/** Web `.page-filters-button` border: `--line` at 68%. */
internal val WebLauncherBorder: Color get() = webHairline(0.0747f, 0.0952f)
internal val WebDivider: Color get() = webHairline(0.23f, 0.28f)
internal val WebSearchBorder: Color get() = webHairline(0.1758f, 0.2116f)

/**
 * CSS puts half the line-height leading above and below the glyphs. With the bundled Liberation Sans, Chromium sets the
 * glyphs about 0.075 em higher in a 1.5 line than Compose's centred leading does, so the phone font uses a proportional
 * split (0.3 above, 0.7 below, which is 0.075 em at 1.5 line height); other fonts keep the plain centre.
 */
internal val WebTextStyle: androidx.compose.ui.text.TextStyle
    get() = androidx.compose.ui.text.TextStyle(
    fontFamily = webFontFamily,
    // Chromium lays glyphs out with unhinted, fractional advances; Compose's default hints them (about 4% narrower at
    // 11 sp). The animated text motion turns hinting off and positions glyphs at subpixel offsets.
    textMotion = if (webFontFamily != null) androidx.compose.ui.text.style.TextMotion.Animated else null,
    // The phone derives the line box from Chromium's rules per size (PlayarrWebText); the tablet keeps the plain centre.
    lineHeightStyle = if (webFontFamily != null) io.playarr.shared.designsystem.page.WebLineBox else androidx.compose.ui.text.style.LineHeightStyle(androidx.compose.ui.text.style.LineHeightStyle.Alignment.Center, androidx.compose.ui.text.style.LineHeightStyle.Trim.None),
)

/**
 * Web `.tv-episode-art`: the picture is drawn with `filter: grayscale(0.25)` and a 135deg gradient from 5% to 48% black
 * covers the tile (the episode number and progress bar sit above it).
 */
@Composable
internal fun WebEpisodeArt(content: @Composable () -> Unit) {
    val paint = remember {
        androidx.compose.ui.graphics.Paint().apply {
            colorFilter = androidx.compose.ui.graphics.ColorFilter.colorMatrix(
                androidx.compose.ui.graphics.ColorMatrix().apply { setToSaturation(0.75f) },
            )
        }
    }
    Box(
        Modifier
            .fillMaxSize()
            .drawWithContent {
                drawIntoCanvas { canvas ->
                    canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), paint)
                    drawContent()
                    canvas.restore()
                }
                // CSS 135deg: the gradient line has length (w + h) / sqrt(2) through the centre.
                val half = (size.width + size.height) / 4f
                val centre = androidx.compose.ui.geometry.Offset(size.width / 2f, size.height / 2f)
                val d = 0.70710678f
                drawRect(
                    Brush.linearGradient(
                        listOf(Color.Black.copy(alpha = 0.05f), Color.Black.copy(alpha = 0.48f)),
                        start = androidx.compose.ui.geometry.Offset(centre.x - d * half * 1.4142f, centre.y - d * half * 1.4142f),
                        end = androidx.compose.ui.geometry.Offset(centre.x + d * half * 1.4142f, centre.y + d * half * 1.4142f),
                    ),
                )
            },
    ) { content() }
}

private const val PLAYBACK_STATS_TAG = "PlayarrPlaybackStats"
private const val CAPABILITIES_POLL_MS = 60_000L
private val HOME_LIVE_INTEREST = setOf(LiveTarget(LiveArea.Home), LiveTarget(LiveArea.Progress))
private val LIBRARY_LIVE_INTEREST = setOf(LiveTarget(LiveArea.Library))
private val SEARCH_LIVE_INTEREST = setOf(LiveTarget(LiveArea.Search))
private const val SEARCH_DEBOUNCE_MS = 320L
internal const val LIBRARY_PAGE_SIZE = 200L

/** Appends [page] to [loaded], dropping works already present (pages can overlap if the catalogue shifts mid-load). */
internal fun mergeLibraryPage(loaded: List<Work>, page: List<Work>): List<Work> {
    if (loaded.isEmpty()) return page
    val seen = loaded.mapTo(HashSet(loaded.size * 2), Work::id)
    return loaded + page.filter { seen.add(it.id) }
}
private const val SEARCH_LIMIT = 60L
private const val SEARCH_LIBRARY_LIMIT = 500L
private const val SEARCH_AVAILABILITY_PAGE_SIZE = 3000L
private val LocalPlayarrServerAccessResolver = staticCompositionLocalOf<PlayarrServerAccessResolver?> { null }

@Composable
internal fun rememberPlayarrWorkServerAccess(
    workId: String,
    fallbackServerUrl: String,
    fallbackAccessToken: String?,
): PlayarrServerAccess? = rememberPlayarrServerAccess(
    key = workId,
    fallbackServerUrl = fallbackServerUrl,
    fallbackAccessToken = fallbackAccessToken,
) { resolver -> resolver.forWork(workId) }

@Composable
internal fun rememberPlayarrMediaServerAccess(
    mediaFileId: String,
    fallbackServerUrl: String,
    fallbackAccessToken: String?,
): PlayarrServerAccess? = rememberPlayarrServerAccess(
    key = mediaFileId,
    fallbackServerUrl = fallbackServerUrl,
    fallbackAccessToken = fallbackAccessToken,
) { resolver -> resolver.forMedia(mediaFileId) }

@Composable
internal fun rememberPlayarrUrlServerAccess(
    serverUrl: String,
    fallbackAccessToken: String?,
): PlayarrServerAccess? = rememberPlayarrServerAccess(
    key = serverUrl,
    fallbackServerUrl = serverUrl,
    fallbackAccessToken = fallbackAccessToken,
) { resolver -> resolver.forServerUrl(serverUrl) }

@Composable
private fun rememberPlayarrServerAccess(
    key: String,
    fallbackServerUrl: String,
    fallbackAccessToken: String?,
    resolve: suspend (PlayarrServerAccessResolver) -> PlayarrServerAccess,
): PlayarrServerAccess? {
    val resolver = LocalPlayarrServerAccessResolver.current
    val fallback = remember(fallbackServerUrl, fallbackAccessToken) {
        PlayarrServerAccess(fallbackServerUrl, fallbackAccessToken)
    }
    val access by produceState<PlayarrServerAccess?>(
        initialValue = if (resolver == null) fallback else null,
        resolver,
        key,
        fallback,
    ) {
        if (resolver != null) value = runCatching { resolve(resolver) }.getOrNull()
    }
    return access
}

@Composable
internal fun PlayarrExperience(
    serverUrl: String,
    isTelevision: Boolean,
    initialRoute: String = "home",
    onAddProfile: () -> Unit = {},
    onRouteChanged: (String) -> Unit = {},
    viewModel: PlayarrExperienceViewModel = hiltViewModel(),
    playerViewModel: ExperiencePlayerViewModel = hiltViewModel(),
) {
    val navController = rememberNavController()
    LaunchedEffect(Unit) {
        parityPlay?.let { id ->
            parityPlay = null
            viewModel.startPlayback(id, emptyList())
            navController.navigate("experience-player/${Uri.encode(id)}")
        }
    }
    val entry by navController.currentBackStackEntryAsState()
    val currentRoute = entry?.destination?.route.orEmpty().substringBefore('?')
    var detailSectionRoute by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(currentRoute, detailSectionRoute) { parityCurrentRoute = currentRoute; parityLog("route=$currentRoute section=${detailSectionRoute.orEmpty()}") }
    // Detail pages highlight the section they belong to (Series for a series, etc.), as the web rail does.
    val activeNavRoute = if (currentRoute.startsWith("experience-detail")) detailSectionRoute ?: currentRoute else currentRoute
    val token by viewModel.accessToken.collectAsState()
    val currentUserId by viewModel.currentUserId.collectAsState()
    val currentUserName by viewModel.currentUserName.collectAsState()
    val profileAvatar by viewModel.profileAvatar.collectAsState()
    val availableKinds by viewModel.availableKinds.collectAsState()
    val canDownload by viewModel.canDownload.collectAsState()
    val hasFolders by viewModel.hasFolders.collectAsState()
    val playbackQueue by viewModel.playbackQueue.collectAsState()
    val persistentPlayerState by playerViewModel.state.collectAsState()
    val playbackState by playerViewModel.player.state.collectAsState()
    val playerDefaults = LocalPlayarrDisplayPreferences.current.playerDefaults
    val activePlaybackItem = playbackQueue.currentItem
    val isPlayer = currentRoute.startsWith("experience-player")
    val isProfiles = currentRoute == "profiles"
    val online by rememberPlayarrOnlineStatus()
    var profileReturnRoute by remember { mutableStateOf(initialRoute) }
    val libraryHandle = entry?.savedStateHandle
    val libraryState = LibraryUrlState.of(
        libraryHandle?.get<String>(LibraryUrlState.VIEW),
        libraryHandle?.get<String>(LibraryUrlState.SIZE),
        libraryHandle?.get<String>(LibraryUrlState.SORT),
        libraryHandle?.get<String>(LibraryUrlState.ORDER),
        allowCoverFlow = currentRoute == "music",
    )
    val restorableRoute = restorableExperienceRoute(
        route = entry?.destination?.route,
        library = libraryState,
        workId = entry?.arguments?.getString("workId"),
        mediaFileId = entry?.arguments?.getString("mediaFileId"),
        playlistId = entry?.arguments?.getString("playlistId"),
    )

    LaunchedEffect(restorableRoute) {
        restorableRoute?.let {
            profileReturnRoute = it
            onRouteChanged(it)
        }
    }
    LaunchedEffect(currentUserId) {
        currentUserId?.let(viewModel::reloadForProfile)
    }
    val household by viewModel.household.collectAsState()
    val householdBlock = householdBlockState(household)
    var householdTick by remember(currentUserId) { mutableStateOf(0L) }
    // Poll every 30 s, and on every route change, so a spent budget or a
    // closing schedule window is noticed promptly; the server enforces either way.
    LaunchedEffect(currentUserId) {
        viewModel.clearHousehold()
        if (currentUserId == null) return@LaunchedEffect
        while (true) {
            viewModel.refreshHousehold()
            householdTick += 1L
            kotlinx.coroutines.delay(30_000L)
        }
    }
    LaunchedEffect(currentRoute) { if (currentUserId != null) viewModel.refreshHousehold() }
    LaunchedEffect(currentRoute, currentUserId) {
        if (currentUserId != null) viewModel.refreshProfileAvatar()
    }
    LaunchedEffect(activePlaybackItem, playerDefaults) {
        activePlaybackItem?.let {
            playerViewModel.play(it.mediaFileId, playerDefaults, it.startPositionMs, it.launchSettings)
        }
    }
    // Phone remote and playback handoff (docs/architecture/remote-control.md).
    val remoteContext = LocalContext.current
    val remotePlayerControls = remember(viewModel, playerViewModel) {
        ExperienceRemotePlayerControls(
            queue = { viewModel.playbackQueue.value },
            playerViewModel = playerViewModel,
            experience = viewModel,
            onStopped = {
                // Leave the (now empty) player screen so a remote stop does not strand the TV on a dark frame.
                if (navController.currentBackStackEntry?.destination?.route?.startsWith("experience-player") == true) {
                    navController.popBackStack()
                }
            },
        )
    }
    PlayarrRemoteHostEffect(
        controller = viewModel.remoteController,
        playerActive = activePlaybackItem != null,
        signedIn = currentUserId != null,
        activity = { remoteContext as? android.app.Activity ?: (remoteContext as? android.content.ContextWrapper)?.baseContext as? android.app.Activity },
        navController = navController,
        startPlayback = { mediaFileId, positionMs ->
            viewModel.startPlayback(
                mediaFileId,
                listOf(PlayarrPlaybackQueueItem(mediaFileId, "", fallbackTitle = PlayarrString.PlayerNowPlaying)),
                positionMs,
            )
        },
        playerControls = { remotePlayerControls.takeIf { viewModel.playbackQueue.value.currentItem != null } },
    )
    LaunchedEffect(playbackState.hasEnded, activePlaybackItem?.mediaFileId, playbackQueue.canNext) {
        if (shouldAutoAdvancePlayarrMusic(playbackState.hasEnded, activePlaybackItem, playbackQueue.canNext)) {
            viewModel.movePlayback(1)
        }
    }
    // End of playback while minimised: no card is drawn here, but playback must not just stop.
    // Continue with the next video, or expand the player so the ended card (Replay, Back to
    // details, suggestions) appears. The expanded player raises its own card from the ended state.
    val castingMediaFileId by playerViewModel.castingMediaFileId.collectAsState()
    var minimisedEndArmedFor by remember { mutableStateOf<String?>(null) }
    val minimisedNextItem = playbackQueue.items.getOrNull(playbackQueue.currentIndex + 1)
        ?.takeIf { playbackQueue.canNext }
    LaunchedEffect(playbackState.hasEnded, activePlaybackItem?.mediaFileId, isPlayer, castingMediaFileId) {
        val item = activePlaybackItem
        if (!playbackState.hasEnded) {
            minimisedEndArmedFor = item?.mediaFileId
            return@LaunchedEffect
        }
        when (
            playarrMinimisedEndAction(
                hasEnded = true,
                armed = item != null && minimisedEndArmedFor == item.mediaFileId,
                isPlayerRoute = isPlayer,
                item = item,
                nextItem = minimisedNextItem,
                casting = castingMediaFileId != null,
                hasError = playbackState.error != null,
            )
        ) {
            PlayarrMinimisedEndAction.AdvanceToNext -> {
                minimisedEndArmedFor = null
                android.util.Log.i("PlayarrPlaybackStats", playarrEndScreenAutoplayLogLine(item?.mediaFileId))
                viewModel.movePlayback(1)
            }
            PlayarrMinimisedEndAction.ExpandPlayer -> {
                minimisedEndArmedFor = null
                navController.navigate("experience-player/${Uri.encode(item!!.mediaFileId)}")
            }
            PlayarrMinimisedEndAction.None -> Unit
        }
    }
    LaunchedEffect(persistentPlayerState, activePlaybackItem?.mediaFileId) {
        if (persistentPlayerState !is ExperienceLoad.Ready || activePlaybackItem == null) return@LaunchedEffect
        while (true) {
            delay(10_000)
            playerViewModel.checkpoint()
        }
    }

    // HOME / screen off while a video plays (full screen or mini player): pause and save progress. Returning
    // restores it paused with the controls up. Not in Picture-in-Picture (the window keeps playing), music or casting.
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_STOP) {
        if (activePlaybackItem?.music == false && !PlayarrPictureInPicture.inPip.value) playerViewModel.pauseAndSaveForBackground()
    }

    val closePlayback: () -> Unit = {
        viewModel.refreshHomeAfterPlayback(playerViewModel.stopPlayback())
        viewModel.clearPlayback()
        if (isPlayer) navController.popBackStack()
    }

    BackHandler(
        enabled = shouldHandlePlayarrMiniPlayerBack(isPlayer, activePlaybackItem != null),
        onBack = closePlayback,
    )

    val playbackFailed = persistentPlayerState is ExperienceLoad.Failed || playbackState.error != null
    // The mini player must read the same source timeline as the expanded player (engine position plus
    // HLS source offset, duration from the negotiated source), not the raw engine window.
    var miniTimeline by remember { mutableStateOf(PlayarrPlayerTimeline()) }
    val miniPlayerVisible = shouldShowPlayarrMiniPlayer(isPlayer, activePlaybackItem != null, persistentPlayerState is ExperienceLoad.Ready && !playbackFailed)
    LaunchedEffect(miniPlayerVisible, activePlaybackItem?.mediaFileId) {
        if (!miniPlayerVisible) return@LaunchedEffect
        while (true) {
            miniTimeline = playerViewModel.timelineSnapshot()
            kotlinx.coroutines.delay(500)
        }
    }
    LaunchedEffect(playbackFailed, isPlayer, activePlaybackItem?.mediaFileId) {
        if (shouldClearPlayarrFailedPlayback(playbackFailed, isPlayer, activePlaybackItem != null)) {
            closePlayback()
        }
    }

    // A schedule boundary or spent budget stops playback at once instead of
    // letting the player run into a refused segment request.
    LaunchedEffect(householdBlock != null) {
        if (householdBlock != null && activePlaybackItem != null) closePlayback()
    }

    if (activePlaybackItem != null && persistentPlayerState is ExperienceLoad.Ready) {
        PlayarrMediaSession(
            player = playerViewModel.player.rawPlayer,
            title = activePlaybackItem.displayTitle(LocalPlayarrLanguage.current),
            subtitle = activePlaybackItem.subtitle,
            artwork = rememberPlayarrNowPlayingArtwork(activePlaybackItem.artworkWork, serverUrl, token),
            canPrevious = playbackQueue.canPrevious,
            canNext = playbackQueue.canNext,
            onPlay = playerViewModel.player::play,
            onPause = playerViewModel.player::pause,
            onTogglePlayback = playerViewModel::togglePlayback,
            onStop = closePlayback,
            onSeekBackward = { playerViewModel.seekBy(-10_000L) },
            onSeekForward = { playerViewModel.seekBy(10_000L) },
            onPrevious = { viewModel.movePlayback(-1) },
            onNext = { viewModel.movePlayback(1) },
        )
    }

    CompositionLocalProvider(LocalPlayarrServerAccessResolver provides viewModel.serverAccessResolver) {
        val glassBackdrop = rememberGlassBackdrop()
        // The navigation rail's current item: where LEFT from the first card of a rail or grid lands (web `aria-current`).
        val navEntryFocus = remember { FocusRequester() }
        val appFocusState = remember { mutableStateOf(false) }
        val appHasFocusProvider = remember { { appFocusState.value } }
        val navFocusState = remember { mutableStateOf(false) }
        val navHasFocusProvider = remember { { navFocusState.value } }
        CompositionLocalProvider(
            LocalTvHasFocus provides appHasFocusProvider,
            LocalTvNavHasFocus provides navHasFocusProvider,
            LocalGlassBackdrop provides glassBackdrop,
            LocalDetailSection provides { detailSectionRoute = it },
            LocalTvNavEntry provides navEntryFocus,
            LocalTvContentEntry provides remember { TvContentEntry() },
        ) {
        val phoneDrawerHost = remember { PhoneDrawerHostState() }
        LaunchedEffect(activeNavRoute, isTelevision) {
            if (isTelevision) phoneDrawerHost.dismiss() else phoneDrawerHost.routeChanged(activeNavRoute)
        }
        CompositionLocalProvider(
            LocalPhoneDrawerHost provides if (isTelevision) null else phoneDrawerHost,
            LocalPhoneDrawerRoute provides activeNavRoute,
        ) {
        val visibleDestinations = visibleExperienceDestinations(availableKinds, canDownload, hasFolders)
        val phoneDrawerActive = !isTelevision && phoneDrawerHost.activePane?.route == activeNavRoute
        val phoneDrawerNavigationAbovePane = isPhoneDrawerNavigationAbovePane(phoneDrawerHost.activePane, activeNavRoute)
        val drawerBlurRadius = with(LocalDensity.current) { 38.dp.toPx() }
        val backgroundContent: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit = {
            ExperienceNavHost(
                navController,
                serverUrl,
                token,
                isTelevision,
                canDownload,
                online,
                initialRoute,
                profileReturnRoute,
                onAddProfile,
                viewModel,
                playerViewModel,
            )

            val remainingMinutes = remember(household, householdTick) {
                householdRemainingMinutes(household, playarrInstant())
            }
            if (remainingMinutes != null && !isPlayer && !isProfiles && householdBlock == null) {
                HouseholdRemainingBadge(
                    minutes = remainingMinutes,
                    modifier = Modifier.align(Alignment.TopCenter),
                )
            }

            if (!isPlayer && !isProfiles && householdBlock == null) {
                val profileName = currentUserName ?: playarrString(PlayarrString.ProfileViewerFallback)
                val profileDescription = playarrString(PlayarrString.ProfileControl, "name" to profileName)
                if (isTelevision && visibleDestinations.isNotEmpty()) {
                    ExperienceNavigation(
                        destinations = visibleDestinations,
                        currentRoute = activeNavRoute,
                        isTelevision = true,
                        onNavigate = { navController.openExperienceTopLevel(it) },
                        modifier = Modifier.align(Alignment.TopStart).onFocusChanged { navFocusState.value = it.hasFocus },
                        currentEntryFocus = navEntryFocus,
                        tvProfile = TvProfileTile(currentUserId.orEmpty(), profileName, profileAvatar, profileDescription) {
                            navController.openExperienceTopLevel("profiles")
                        },
                    )
                }
                if (!isTelevision && phoneDrawerActive && !phoneDrawerNavigationAbovePane && !isPlayer && !isProfiles && visibleDestinations.isNotEmpty()) {
                    ExperienceNavigation(
                        destinations = visibleDestinations,
                        currentRoute = activeNavRoute,
                        isTelevision = false,
                        onNavigate = { navController.openExperienceTopLevel(it) },
                        modifier = Modifier.align(Alignment.BottomCenter)
                            .focusProperties { canFocus = false }
                            .onFocusChanged { navFocusState.value = it.hasFocus },
                        currentEntryFocus = navEntryFocus,
                        // Web's phone bar starts with the profile avatar.
                        tvProfile = TvProfileTile(currentUserId.orEmpty(), profileName, profileAvatar, profileDescription) {
                            navController.openExperienceTopLevel("profiles")
                        },
                    )
                }
                if (isTelevision && visibleDestinations.isEmpty()) ProfileControl(
                    isTelevision = true,
                    userId = currentUserId.orEmpty(),
                    userName = currentUserName,
                    avatar = profileAvatar,
                    onClick = { navController.openExperienceTopLevel("profiles") },
                    modifier = Modifier.align(Alignment.BottomStart),
                )
                if (isTelevision) {
                    ShellLogo(Modifier.align(Alignment.TopStart))
                    // Web `.app-clock` is right-aligned to x = 710.4 (its left edge moves with the text width).
                    if (LocalStageScale.current == 1f) Box(Modifier.align(Alignment.TopStart).padding(top = 68.2.dp).width(634.dp), contentAlignment = Alignment.TopEnd) { ExperienceClock() }
                    // Web `.app-clock` (page-layout.css): top `--page-header-top`, as tall as the 44 px page controls, its grid centred in that height, gap 0.7 rem.
                    else Box(Modifier.align(Alignment.TopStart).padding(top = webVu(34f, 5.2f, 66f)).height((44f / LocalStageScale.current).dp).width(634.dp), contentAlignment = Alignment.CenterEnd) { ExperienceClock() }
                }
            }
            if (householdBlock != null && !isProfiles) {
                HouseholdBlockedScreen(
                    block = householdBlock,
                    onAskGuardian = viewModel::askGuardian,
                    onSwitchProfile = { navController.openExperienceTopLevel("profiles") },
                    webPhone = !isTelevision,
                    webTv = isTelevision,
                )
            }
        }
        if (isTelevision) {
            // Keep the TV layout tree and its focus order unchanged.
            Box(modifier = Modifier.fillMaxSize().parityBackground("container", WebBackground).onFocusChanged { appFocusState.value = it.hasFocus }) {
                backgroundContent()
                if (shouldShowPlayarrMiniPlayer(isPlayer, activePlaybackItem != null, persistentPlayerState is ExperienceLoad.Ready && !playbackFailed)) {
                    PlayarrMiniPlayer(
                        item = activePlaybackItem!!,
                        timeline = miniTimeline,
                        serverUrl = serverUrl,
                        accessToken = token,
                        isTelevision = true,
                        player = playerViewModel.player.rawPlayer,
                        onMaximise = { navController.navigate("experience-player/${Uri.encode(activePlaybackItem!!.mediaFileId)}") },
                        modifier = Modifier.align(Alignment.BottomEnd),
                    )
                }
            }
        } else {
            Box(modifier = Modifier.fillMaxSize().parityBackground("container", WebBackground).onFocusChanged { appFocusState.value = it.hasFocus }) {
                Box(
                    Modifier.fillMaxSize()
                        .graphicsLayer {
                            renderEffect = if (phoneDrawerActive && android.os.Build.VERSION.SDK_INT >= 31) {
                                BlurEffect(drawerBlurRadius, drawerBlurRadius, TileMode.Decal)
                            } else {
                                null
                            }
                        }
                        // Only while a drawer is open: an unconditional `canFocus = true` here made Down from Back skip every card and pill.
                        .then(if (phoneDrawerActive) Modifier.focusProperties { canFocus = false } else Modifier)
                        .semantics { if (phoneDrawerActive) invisibleToUser() },
                    content = backgroundContent,
                )
                if (phoneDrawerNavigationAbovePane) PhoneDrawerHostPane(phoneDrawerHost, activeNavRoute)
                if (phoneDrawerNavigationAbovePane && !isPlayer && !isProfiles && householdBlock == null) {
                    val profileName = currentUserName ?: playarrString(PlayarrString.ProfileViewerFallback)
                    if (visibleDestinations.isNotEmpty()) {
                        ExperienceNavigation(
                            destinations = visibleDestinations,
                            currentRoute = activeNavRoute,
                            isTelevision = false,
                            onNavigate = { navController.openExperienceTopLevel(it) },
                            modifier = Modifier.align(Alignment.BottomCenter).onFocusChanged { navFocusState.value = it.hasFocus },
                            currentEntryFocus = navEntryFocus,
                            tvProfile = TvProfileTile(
                                currentUserId.orEmpty(), profileName, profileAvatar,
                                playarrString(PlayarrString.ProfileControl, "name" to profileName),
                            ) { navController.openExperienceTopLevel("profiles") },
                        )
                    } else {
                        ProfileControl(
                            isTelevision = false,
                            userId = currentUserId.orEmpty(),
                            userName = profileName,
                            avatar = profileAvatar,
                            onClick = { navController.openExperienceTopLevel("profiles") },
                            modifier = Modifier.align(Alignment.TopEnd),
                        )
                    }
                }
                if (!phoneDrawerNavigationAbovePane) PhoneDrawerHostPane(phoneDrawerHost, activeNavRoute)
                if (shouldShowPlayarrMiniPlayer(isPlayer, activePlaybackItem != null, persistentPlayerState is ExperienceLoad.Ready && !playbackFailed)) {
                    PlayarrMiniPlayer(
                        item = activePlaybackItem!!,
                        timeline = miniTimeline,
                        serverUrl = serverUrl,
                        accessToken = token,
                        isTelevision = false,
                        player = playerViewModel.player.rawPlayer,
                        onMaximise = { navController.navigate("experience-player/${Uri.encode(activePlaybackItem!!.mediaFileId)}") },
                        modifier = Modifier.align(Alignment.BottomCenter),
                    )
                }
            }
        }
        }
        }
    }
}

@Composable
private fun PlayarrMiniPlayer(
    item: PlayarrPlaybackQueueItem,
    timeline: PlayarrPlayerTimeline,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    player: androidx.media3.common.Player?,
    onMaximise: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val displayTitle = item.displayTitle(LocalPlayarrLanguage.current)
    val maximiseDescription = playarrString(PlayarrString.PlayerMaximiseTitle, "title" to displayTitle)
    Surface(
        onClick = onMaximise,
        color = Color.Transparent,
        contentColor = WebInk,
        shape = RoundedCornerShape(18.dp),
        modifier = modifier
            .then(if (isTelevision) Modifier.width(500.dp) else Modifier.fillMaxWidth())
            .padding(
                start = if (isTelevision) 0.dp else 10.dp,
                end = if (isTelevision) 48.dp else 10.dp,
                bottom = if (isTelevision) 42.dp else 78.dp,
            )
            .glass(RoundedCornerShape(18.dp), WebGlass.Panel)
            .semantics { contentDescription = maximiseDescription },
    ) {
        BoxWithConstraints(Modifier.height(if (isTelevision) 118.dp else 82.dp)) {
            val artworkModifier = Modifier
                .fillMaxHeight()
                .fillMaxWidth(0.48f)
                .clip(RoundedCornerShape(topStart = 18.dp, bottomStart = 18.dp))
            if (playarrMiniPlayerShowsVideo(item.music) && player != null) {
                // Live video from the one shared player: re-binding a view does not touch the player,
                // so moving between full screen and mini player neither re-buffers nor restarts.
                androidx.compose.ui.viewinterop.AndroidView(
                    modifier = artworkModifier,
                    factory = { context ->
                        androidx.media3.ui.PlayerView(context).apply {
                            useController = false
                            this.player = player
                        }
                    },
                    update = { view -> if (view.player !== player) view.player = player },
                    onRelease = { view -> view.player = null },
                )
            } else item.artworkWork?.let { work ->
                if (item.music) {
                    AuthenticatedAlbumArtwork(work, item.albumId, serverUrl, accessToken, artworkModifier)
                } else {
                    AuthenticatedArtwork(
                        work = work,
                        kinds = listOf(ImageKind.Thumb, ImageKind.Backdrop, ImageKind.Poster),
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        contentScale = ContentScale.Crop,
                        modifier = artworkModifier,
                    )
                }
            } ?: Box(
                artworkModifier.background(
                    Brush.radialGradient(
                        listOf(WebAccent.copy(alpha = 0.5f), Color(0xFF0D090B)),
                    ),
                ),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    displayTitle.take(1).uppercase(LocalPlayarrLanguage.current.locale),
                    color = Color.White.copy(alpha = 0.78f),
                    fontSize = if (isTelevision) 44.sp else 30.sp,
                    fontWeight = FontWeight.Light,
                )
            }

            Box(
                Modifier
                    .fillMaxSize()
                    .background(
                        Brush.horizontalGradient(
                            0.28f to Color.Transparent,
                            0.43f to Color(0x9E090708),
                            0.58f to Color(0xF5090708),
                        ),
                    ),
            )

            Column(
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .padding(start = maxWidth * 0.43f, end = 42.dp),
                verticalArrangement = Arrangement.spacedBy(if (isTelevision) 7.dp else 5.dp),
            ) {
                Text(
                    displayTitle,
                    color = Color.White,
                    fontSize = if (isTelevision) 14.sp else 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    "${formatPlayarrPlayerTime(timeline.positionMs)} / ${formatPlayarrPlayerTime(timeline.durationMs)}",
                    color = Color.White.copy(alpha = 0.64f),
                    fontSize = if (isTelevision) 10.sp else 9.sp,
                    maxLines = 1,
                )
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(3.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.2f)),
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(playarrPlaybackProgress(timeline.positionMs, timeline.durationMs))
                            .fillMaxHeight()
                            .clip(CircleShape)
                            .background(WebAccent),
                    )
                }
            }

            Surface(
                color = Color.White.copy(alpha = 0.12f),
                contentColor = Color.White.copy(alpha = 0.78f),
                shape = CircleShape,
                modifier = Modifier.align(Alignment.TopEnd).padding(12.dp).size(24.dp),
            ) {
                Icon(
                    Icons.Outlined.PictureInPictureAlt,
                    contentDescription = null,
                    modifier = Modifier.padding(5.dp),
                )
            }
        }
    }
}

internal fun NavHostController.openExperienceTopLevel(route: String) {
    navigate(route) {
        popUpTo("home") { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}

/** Web phone `.app-nav` css: bar height, padding, link gap, link box and icon size. */
private const val NAV_BAR_HEIGHT_CSS = 58f
private const val NAV_PAD_CSS = 5f
private const val NAV_GAP_CSS = 2f
private const val NAV_LINK_CSS = 44f
private const val NAV_LINK_HEIGHT_CSS = 46f
private const val NAV_ICON_CSS = 21f

@Composable
private fun ExperienceNavigation(
    destinations: List<ExperienceDestination>,
    currentRoute: String,
    isTelevision: Boolean,
    onNavigate: (String) -> Unit,
    modifier: Modifier = Modifier,
    currentEntryFocus: FocusRequester? = null,
    tvProfile: TvProfileTile? = null,
) {
    if (isTelevision) {
        TelevisionNavigation(destinations, currentRoute, onNavigate, modifier, currentEntryFocus, tvProfile)
        return
    }
    // Web: `bottom: max(8px, env(safe-area-inset-bottom))`, so the bar sits on the gesture inset or 8 dp up.
    val systemBottom = if (parityNoInsets) 0.dp else WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottomInsets = WindowInsets(0)
    val sideInsets = if (parityNoInsets) PaddingValues(0.dp) else WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal).asPaddingValues()
    val phoneNavShape = RoundedCornerShape(if (isTelevision) 28.dp else 20.dp)
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.material3.LocalMinimumInteractiveComponentSize provides androidx.compose.ui.unit.Dp.Unspecified,
    ) {
    // Phone: web's `.app-nav` box-shadow is a soft 0 14 40 pair that Compose's elevation shadow cannot match, so it is drawn as a web shadow.
    WebShadowedBox(
        shadows = if (isTelevision) emptyList() else listOf(WebShadow(14.dp, 40.dp, Color(0xFF382621).copy(alpha = 0.10f))),
        shape = phoneNavShape,
        modifier = modifier
            .windowInsetsPadding(bottomInsets)
            .then(if (isTelevision) Modifier else Modifier.fillMaxWidth())
            // Phone safe-area spec: the bar's side margin is max(10, side inset), not 10 plus the inset.
            .padding(
                start = if (isTelevision) 0.dp else maxOf(10.dp, sideInsets.calculateLeftPadding(androidx.compose.ui.platform.LocalLayoutDirection.current)),
                end = if (isTelevision) 0.dp else maxOf(10.dp, sideInsets.calculateRightPadding(androidx.compose.ui.platform.LocalLayoutDirection.current)),
            )
            .padding(top = if (isTelevision) 26.dp else 8.dp, bottom = if (isTelevision) 26.dp else maxOf(8.dp, systemBottom)),
        innerFill = false,
        innerWidthFill = !isTelevision,
    ) {
    Surface(
        modifier = Modifier
            .then(if (isTelevision) Modifier else Modifier.fillMaxWidth())
            .glass(phoneNavShape, if (isTelevision) WebGlass.NavGroup else WebGlass.PhoneNav)
            .parityBox("container", radius = if (isTelevision) 0f else 20f),
        color = Color.Transparent,
        shape = phoneNavShape,
        tonalElevation = 0.dp,
    ) {
        // Web `.app-nav` (max-width 760px): left/right `max(10px, safe inset)`, bottom `max(8px, safe inset)`, 58px high, padding 5px, 2px gap,
        // links 44 x 46 (`flex: 0 0 44px`), centred in the 48px content height, icon 21px centred in the link. Every box is placed at its
        // summed css position and snapped once (WebAbsoluteLayout); the row scrolls sideways when the links overflow, else it spreads (`space-around`).
        val density = LocalDensity.current.density
        val heightPx = androidx.compose.ui.platform.LocalContext.current.resources.displayMetrics.heightPixels
        val barLeftCss = maxOf(10.dp, sideInsets.calculateLeftPadding(androidx.compose.ui.platform.LocalLayoutDirection.current)).value
        val barWidthCss = Math.round(androidx.compose.ui.platform.LocalContext.current.resources.displayMetrics.widthPixels / density).toFloat() - barLeftCss - maxOf(10.dp, sideInsets.calculateRightPadding(androidx.compose.ui.platform.LocalLayoutDirection.current)).value
        val barTopCss = Math.round(heightPx / density).toFloat() - maxOf(8.dp, systemBottom).value - NAV_BAR_HEIGHT_CSS
        val vwCss = androidx.compose.ui.platform.LocalContext.current.resources.displayMetrics.widthPixels / density / 100f
        val profileNameCss = (0.46f * vwCss).coerceIn(0.42f * 16f, 0.56f * 16f)
        val slots = (if (tvProfile != null) 1 else 0) + destinations.size
        val linksWidthCss = slots * NAV_LINK_CSS + (slots - 1) * NAV_GAP_CSS
        val innerCss = barWidthCss - 2 * NAV_PAD_CSS
        // `justify-content: space-around`: a negative free space falls back to the start edge.
        val free = innerCss - linksWidthCss
        val around = if (free > 0f) free / slots else 0f
        fun linkLeft(slot: Int) = barLeftCss + NAV_PAD_CSS + around / 2f + slot * (NAV_LINK_CSS + NAV_GAP_CSS + around)
        val linkTop = barTopCss + (NAV_BAR_HEIGHT_CSS - NAV_LINK_HEIGHT_CSS) / 2f
        val contentWidthCss = maxOf(barWidthCss, linksWidthCss + 2 * NAV_PAD_CSS)
        Box(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
            WebAbsoluteLayout(barLeftCss, barTopCss, contentWidthCss, NAV_BAR_HEIGHT_CSS) {
                if (tvProfile != null) {
                    val left = linkLeft(0)
                    Surface(
                        onClick = tvProfile.onClick,
                        color = Color.Transparent,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.webAbs(left, linkTop, NAV_LINK_CSS, NAV_LINK_HEIGHT_CSS).semantics { contentDescription = tvProfile.description }.parityShape(14f),
                    ) {
                        // Web's profile link is a flex column (justify-content: center, gap 0) holding the 21px avatar and the name label (font-size clamp(0.42rem, 0.46vw, 0.56rem), line-height 1, display block by the profile-link rule), so the
                        // avatar sits (46 - 21 - NAV_PROFILE_NAME_CSS) / 2 under the link top; its box is snapped from css edges.
                        WebAbsoluteLayout(left, linkTop, NAV_LINK_CSS, NAV_LINK_HEIGHT_CSS) {
                            PlayarrProfileAvatar(
                                userId = tvProfile.userId, preference = tvProfile.avatar,
                                modifier = Modifier.webAbs(left + (NAV_LINK_CSS - NAV_ICON_CSS) / 2f, linkTop + (NAV_LINK_HEIGHT_CSS - NAV_ICON_CSS - profileNameCss) / 2f, NAV_ICON_CSS, NAV_ICON_CSS).parityBox("container", radius = 999f, cssShortSide = NAV_ICON_CSS),
                                artworkModifier = Modifier.parityBox("image"), glyphSize = 13.sp,
                            )
                        }
                    }
                }
                destinations.forEachIndexed { navIndex, destination ->
                    val selected = currentRoute == destination.route
                    val label = playarrString(destination.label)
                    val left = linkLeft(navIndex + (if (tvProfile != null) 1 else 0))
                    Surface(
                        onClick = { onNavigate(destination.route) },
                        color = if (selected) WebInk else Color.Transparent,
                        contentColor = if (selected) WebBackground else PlayarrWebTheme.palette.webInkMuted,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.webAbs(left, linkTop, NAV_LINK_CSS, NAV_LINK_HEIGHT_CSS).semantics { contentDescription = label }.parityShape(14f),
                    ) {
                        WebAbsoluteLayout(left, linkTop, NAV_LINK_CSS, NAV_LINK_HEIGHT_CSS) {
                            // The icon is decoration (the link is named); web's svg has no name of its own.
                            Icon(
                                destination.icon, contentDescription = null,
                                modifier = Modifier.webAbs(left + (NAV_LINK_CSS - NAV_ICON_CSS) / 2f, linkTop + (NAV_LINK_HEIGHT_CSS - NAV_ICON_CSS) / 2f, NAV_ICON_CSS, NAV_ICON_CSS).parityBox("image"),
                            )
                        }
                    }
                }
            }
        }
    }
    }
    }
}

@Composable
private fun TelevisionNavigation(
    destinations: List<ExperienceDestination>,
    currentRoute: String,
    onNavigate: (String) -> Unit,
    modifier: Modifier,
    currentEntryFocus: FocusRequester?,
    profile: TvProfileTile?,
) {
    val scale = LocalStageScale.current
    if (scale != 1f) {
        // The rail is css px in web (a 64 px tile, 20 px icon), not a fraction of the viewport, so a tablet draws it unscaled.
        val density = androidx.compose.ui.platform.LocalDensity.current
        val heightCss = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp * scale
        val widthCss = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp * scale
        CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides Density(density.density / scale, density.fontScale)) {
            TelevisionNavigationContent(destinations, currentRoute, onNavigate, modifier, currentEntryFocus, profile, TvNavMetrics.web(widthCss, heightCss))
        }
        return
    }
    TelevisionNavigationContent(destinations, currentRoute, onNavigate, modifier, currentEntryFocus, profile, null)
}

/** Web `.app-nav` measurements for a viewport (css px), where they differ from the 1080 rail. */
private class TvNavMetrics(
    val left: Dp, val top: Dp, val bottom: Dp, val groupGap: Dp, val groupPadding: PaddingValues,
    val linkGap: Dp, val linkHeight: Dp, val labelSize: TextUnit, val iconTop: Dp, val labelGap: Dp,
) {
    companion object {
        fun web(widthCss: Float, heightCss: Float): TvNavMetrics {
            val vw = widthCss / 100f
            val vu = heightCss / 100f
            val linkHeight = (5.926f * vu).coerceIn(44f, 64f)
            val iconGap = (0.44f * vu).coerceIn(1.6f, 4.8f)
            val labelSize = (0.46f * vw).coerceIn(6.72f, 8.96f)
            val padding = (0.5f * vu).coerceIn(0.8f, 5.6f)
            // The icon, its gap and the one-line label are centred in the link; padding only matters below 44 px.
            val content = 20f + iconGap + labelSize
            val iconTop = maxOf((linkHeight - content) / 2f, padding)
            // Short viewports (max-height 800 px) tighten the gap and the group padding.
            val short = heightCss <= 800f
            return TvNavMetrics(
                left = (2.2f * vw).coerceIn(18f, 44f).dp,
                top = ((5.2f * vu).coerceIn(34f, 66f) + 44f + (1.2f * vu).coerceIn(6.4f, 14.4f)).dp,
                bottom = ((3.2f * vu).coerceIn(22f, 46f) - 2.3f).dp, // the version label ends 2.3 css px lower in web
                groupGap = (1.26f * vu).coerceIn(4f, 13.6f).dp,
                groupPadding = PaddingValues(horizontal = 6.76.dp, vertical = ((if (short) 4.48f else 6.72f) + 1f).dp),
                linkGap = (if (short) 4f else (0.889f * vu).coerceIn(2.4f, 9.6f)).dp,
                linkHeight = linkHeight.dp,
                labelSize = labelSize.sp,
                iconTop = iconTop.dp,
                labelGap = (iconGap - 2.3f).coerceAtLeast(0f).dp, // measured: the web label sits 2.3 css px higher than the icon gap alone puts it
            )
        }
    }
}

@Composable
private fun TelevisionNavigationContent(
    destinations: List<ExperienceDestination>,
    currentRoute: String,
    onNavigate: (String) -> Unit,
    modifier: Modifier,
    currentEntryFocus: FocusRequester?,
    profile: TvProfileTile?,
    web: TvNavMetrics?,
) {
    val groups = televisionDestinationGroups(destinations)
    // On a tablet the rail is drawn in css px: web puts the profile group 6.9 px lower, closer to the version label.
    val tabletStage = LocalStageScale.current
    val tabletPull = if (web != null && tabletStage != 1f) 6.9f else 0f
    // Web `.app-nav`: the groups start at y 119.1 under the logo; the profile group and the version sit at its foot.
    Column(
        modifier = modifier.fillMaxHeight().padding(
            start = web?.left ?: 42.2.dp, top = web?.top ?: 119.1.dp, bottom = web?.bottom ?: 34.5.dp,
        ),
    ) {
        groups.forEachIndexed { groupIndex, group ->
            // Whole-pixel gaps that reproduce the web's 13.6 px between groups and 9.6 px between links.
            if (groupIndex > 0) Spacer(Modifier.height(web?.groupGap ?: if (groupIndex == 1) 13.dp else 14.dp))
            TvNavGroup(web?.groupPadding ?: PaddingValues(start = 6.75.dp, end = 6.75.dp, top = 8.dp, bottom = 7.dp)) {
                group.forEachIndexed { destinationIndex, destination ->
                    if (destinationIndex > 0) Spacer(Modifier.height(web?.linkGap ?: (if (group.size == 3) listOf(9, 10) else listOf(10, 9, 10))[(destinationIndex - 1) % (if (group.size == 3) 2 else 3)].dp))
                    val selected = currentRoute == destination.route
                    TvNavTile(
                        selected = selected,
                        label = playarrString(destination.label),
                        onClick = { onNavigate(destination.route) },
                        entryFocus = if (selected) currentEntryFocus else null,
                        web = web,
                    ) { Icon(destination.icon, contentDescription = null, modifier = Modifier.size(20.dp)) }
                }
            }
        }
        if (profile != null) {
            Spacer(Modifier.weight(1f))
            // Web `.app-nav-group-profile`: the last tile of the rail in its own group, the avatar in the icon slot
            // and the first name as its label (`shortProfileName`), the version 5.6 px under the group.
            TvNavGroup(web?.groupPadding ?: PaddingValues(horizontal = 6.75.dp, vertical = 7.7.dp)) {
                TvNavTile(
                    web = web,
                    selected = currentRoute == "profiles",
                    label = tvProfileTileLabel(profile.name),
                    onClick = profile.onClick,
                    entryFocus = null,
                    description = profile.description,
                    slotIsImage = false,
                ) {
                    PlayarrProfileAvatar(userId = profile.userId, preference = profile.avatar, modifier = Modifier.size(20.dp).parityBox("container", radius = 999f), artworkModifier = Modifier.parityBox("image"), glyphSize = 10.sp, artworkFraction = 1f)
                }
            }
            Text(
                profileVersionLabel(BuildConfig.VERSION_NAME),
                color = WebInk,
                fontSize = if (web == null) 8.sp else 6.08.sp,
                lineHeight = if (web == null) 8.sp else 6.08.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = if (web == null) 0.32.sp else 0.2432.sp,
                fontFamily = webMonoFamily,
                softWrap = false,
                maxLines = 1,
                modifier = Modifier.padding(top = if (web == null) 2.6.dp else (8.4f - minOf(8.4f, tabletPull)).dp)
                    .layout { measurable, constraints ->
                        // Tablet web: the profile group ends 1.4 css px above the version, the rail drew it 8.3 px above (see tabletPull).
                        val cut = (tabletPull - 8.4f).coerceAtLeast(0f).dp.roundToPx()
                        val placeable = measurable.measure(constraints)
                        layout(placeable.width, (placeable.height - cut).coerceAtLeast(0)) { placeable.place(0, -cut) }
                    }
                    .width(77.5.dp).wrapContentWidth(unbounded = true),
            )
        }
    }
}

/** The signed-in profile shown as the rail's last tile on television. */
internal class TvProfileTile(
    val userId: String,
    val name: String,
    val avatar: ProfileAvatarPreference?,
    val description: String,
    val onClick: () -> Unit,
)

/** Web `shortProfileName`: the first word of the display name. */
internal fun tvProfileTileLabel(displayName: String): String =
    displayName.trim().split(Regex("\\s+")).first().ifEmpty { displayName }

@Composable
private fun TvNavGroup(padding: PaddingValues, content: @Composable ColumnScope.() -> Unit) {
    val groupShape = RoundedCornerShape(22.dp)
    Surface(
        modifier = Modifier.glass(groupShape, WebGlass.NavGroup).parityBox("container", radius = 22f),
        color = Color.Transparent,
        shape = groupShape,
    ) {
        Column(Modifier.padding(padding), content = content)
    }
}

@Composable
private fun TvNavTile(
    selected: Boolean,
    label: String,
    onClick: () -> Unit,
    entryFocus: FocusRequester?,
    description: String? = null,
    web: TvNavMetrics? = null,
    /** The icon slot is a measured image; an avatar slot hooks its own preset artwork instead. */
    slotIsImage: Boolean = true,
    icon: @Composable () -> Unit,
) {
    val contentEntry = LocalTvContentEntry.current
    var focused by remember { mutableStateOf(false) }
    val tabletNav = LocalStageScale.current != 1f
    val navScale = rememberPlayarrFocusScale(
        focused = focused,
        focusedScale = if (tabletNav) 1.1f else FocusMotion.navFocusScale,
        unfocusedScale = if (selected) FocusMotion.navSelectedScale else FocusMotion.restScale, // static web refs: the current link is 1.05 on TV too (67.2 px)
        label = "tvNavFocus",
    )
    Surface(
        onClick = onClick,
        // Focus is a ring, never a fill: only the current page keeps the soft fill.
        // Web (width > 760, global.css `.app-nav-link:focus-visible`): no outline, a 14% ink fill and a 1.1 scale; a tablet draws that.
        color = if (tabletNav && focused) WebInk.copy(alpha = 0.14f) else if (selected) WebInk.copy(alpha = 0.09f) else Color.Transparent,
        contentColor = if (selected || focused) WebInk else PlayarrWebTheme.palette.webInkMuted,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier
            .size(width = 64.dp, height = web?.linkHeight ?: 64.dp)
            .scale(navScale)
            .parityShape(16f)
            .webFocusRing(focused && !tabletNav, radius = 16.dp, offset = 2.dp)
            .then(if (entryFocus != null) Modifier.focusRequester(entryFocus) else Modifier)
            .onFocusChanged { focused = it.isFocused }
            .then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier)
            // RIGHT lands directly in the page's default target, as on web.
            .onPreviewKeyEvent { event ->
                val target = contentEntry.requester
                val enter = contentEntry.enter
                if (event.key == Key.DirectionRight && event.type == KeyEventType.KeyDown && enter != null) {
                    enter()
                    true
                } else if (event.key == Key.DirectionRight && event.type == KeyEventType.KeyDown && target != null) {
                    runCatching { target.requestFocus() }.isSuccess
                } else {
                    false
                }
            },
    ) {
        // Web `.app-nav-link`: the 20 px icon 15.2 px down, the 8.832 px label 4.8 px under it.
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Top) {
            Spacer(Modifier.height(web?.iconTop ?: 15.2.dp))
            Box(Modifier.size(20.dp).then(if (slotIsImage) Modifier.parityBox("image") else Modifier), contentAlignment = Alignment.Center) { icon() }
            Text(
                label,
                fontSize = web?.labelSize ?: 8.832.sp,
                lineHeight = web?.labelSize ?: 8.832.sp,
                fontWeight = FontWeight(680),
                letterSpacing = 0.309.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = androidx.compose.material3.LocalTextStyle.current.merge(
                    androidx.compose.ui.text.TextStyle(
                        lineHeightStyle = androidx.compose.ui.text.style.LineHeightStyle(
                            androidx.compose.ui.text.style.LineHeightStyle.Alignment.Center,
                            androidx.compose.ui.text.style.LineHeightStyle.Trim.None,
                        ),
                    ),
                ),
                modifier = Modifier.padding(top = (web?.labelGap ?: 3.3.dp), start = 4.dp, end = 4.dp),
            )
        }
    }
}

@Composable
private fun ExperienceClock(modifier: Modifier = Modifier) {
    var now by remember { mutableStateOf(playarrNow()) }
    val locale = LocalPlayarrLanguage.current.locale
    val dateFormatter = remember(locale) { PlayarrDateFormat("MMMMEEEd", locale) }
    LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(30_000)
            now = playarrNow()
        }
    }
    Row(modifier.offset(1.dp, 0.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(if (LocalStageScale.current != 1f) (9.2f + 4.7f / LocalStageScale.current).dp else 9.2.dp)) {
        Text(
            now.format(DateTimeFormatter.ofPattern("HH:mm")),
            color = WebInk,
            // Web `.app-clock-time` clamp(13.12, 0.9 vw, 17.6) css px; the date clamp(8.32, 0.58 vw, 11.52), both in --ink.
            fontSize = webVw(13.12f, 0.9f, 17.6f).value.sp,
            fontWeight = FontWeight(760),
            letterSpacing = (-0.03f * webVw(13.12f, 0.9f, 17.6f).value).sp,
            lineHeight = (1.5f * webVw(13.12f, 0.9f, 17.6f).value).sp,
            modifier = Modifier,
        )
        Text(
            dateFormatter.format(now.toLocalDate()).uppercase(locale),
            color = WebInk,
            fontSize = webVw(8.32f, 0.58f, 11.52f).value.sp,
            fontWeight = FontWeight(640),
            letterSpacing = (0.04f * webVw(8.32f, 0.58f, 11.52f).value).sp,
            lineHeight = (1.1f * webVw(8.32f, 0.58f, 11.52f).value).sp,
            modifier = Modifier.offset(y = (-0.4).dp),
        )
    }
}

@Composable
private fun ProfileControl(
    isTelevision: Boolean,
    userId: String,
    userName: String?,
    avatar: ProfileAvatarPreference?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val viewer = playarrString(PlayarrString.ProfileViewerFallback)
    val profileDescription = playarrString(
        PlayarrString.ProfileControl,
        "name" to (userName ?: viewer),
    )
    var focused by remember { mutableStateOf(false) }
    val focusScale = rememberPlayarrFocusScale(
        focused = focused,
        focusedScale = FocusMotion.navFocusScale,
        unfocusedScale = FocusMotion.restScale,
        label = "profileControlFocus",
    )
    Column(
        modifier = modifier
            .windowInsetsPadding(if (isTelevision) WindowInsets(0) else webPhoneInsets())
            .then(
                if (isTelevision) Modifier.padding(start = 58.5.dp, bottom = 20.5.dp) else Modifier.padding(end = 16.dp),
            ),
        horizontalAlignment = Alignment.Start,
    ) {
        Surface(
            onClick = onClick,
            modifier = (if (isTelevision) Modifier.height(48.2.dp) else Modifier.size(42.dp))
                .scale(focusScale)
                .glass(CircleShape, WebGlass.Identity)
                .webFocusRing(focused, offset = 2.dp)
                .onFocusChanged { focused = it.isFocused }
                .semantics { contentDescription = profileDescription },
            shape = CircleShape,
            color = Color.Transparent,
            contentColor = if (focused) WebInk else WebInkSoft,
        ) {
            Row(
                modifier = Modifier.padding(start = if (isTelevision) 7.1.dp else 0.dp, end = if (isTelevision) 13.dp else 0.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) {
                PlayarrProfileAvatar(
                    userId = userId,
                    preference = avatar,
                    modifier = Modifier.size(if (isTelevision) 34.dp else 32.dp),
                    glyphSize = if (isTelevision) 18.sp else 16.sp,
                )
                if (isTelevision) {
                    Text(
                        userName ?: playarrString(PlayarrString.ProfileViewerFallback),
                        fontSize = 11.136.sp,
                        fontWeight = FontWeight(690),
                        letterSpacing = 0.223.sp,
                        modifier = Modifier.padding(start = 10.4.dp),
                    )
                }
            }
        }
        Box(
            modifier = Modifier.width(if (isTelevision) 36.dp else 42.dp).padding(top = if (isTelevision) 4.61.dp else 3.8.dp, start = if (isTelevision) 7.8.dp else 0.dp),
            contentAlignment = if (isTelevision) Alignment.CenterStart else Alignment.Center,
        ) {
            Text(
                profileVersionLabel(BuildConfig.VERSION_NAME),
                color = WebInkMuted,
                fontSize = if (isTelevision) 8.sp else 6.08.sp,
                lineHeight = if (isTelevision) 11.sp else 6.08.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = if (isTelevision) 0.32.sp else 0.2432.sp,
                fontFamily = webMonoFamily,
                softWrap = false,
                maxLines = 1,
                modifier = Modifier.wrapContentWidth(align = Alignment.Start, unbounded = true).clearAndSetSemantics { },
            )
        }
    }
}

internal fun profileVersionLabel(versionName: String): String = "v$versionName"

/** Web `.tv-stage-chrome-logo` (global.css): 60.6 / 60.2 dp on the 1920 television; on a tablet size clamp(30, 2.35 vw, 42), centred on the nav tile column and in the 44 px control row, in css px. */
@Composable
internal fun ShellLogo(modifier: Modifier = Modifier) {
    val st = LocalStageScale.current
    if (st == 1f) { PlayarrLogo(modifier.padding(start = 60.6.dp, top = 60.2.dp)); return }
    val config = androidx.compose.ui.platform.LocalConfiguration.current
    val widthCss = config.screenWidthDp * st
    val logoCss = (2.35f * widthCss / 100f).coerceIn(30f, 42f)
    val navEdgeCss = (2.2f * widthCss / 100f).coerceIn(18f, 44f)
    val topCss = (5.2f * (config.screenHeightDp * st) / 100f).coerceIn(34f, 66f)
    PlayarrLogo(
        modifier = modifier.padding(start = ((navEdgeCss + 6.4f + 32f + 1f - logoCss / 2f) / st).dp, top = ((topCss + (44f - logoCss) / 2f) / st).dp),
        iconSize = (logoCss / st).dp,
    )
}

@Composable
internal fun PlayarrLogo(modifier: Modifier = Modifier, iconSize: Dp = 42.dp) {
    Icon(
        painter = painterResource(R.drawable.playarr_mark),
        contentDescription = null,
        tint = Color.Unspecified,
        modifier = modifier.size(iconSize).parityBox("image"),
    )
}

@Composable
private fun ExperienceNavHost(
    navController: NavHostController,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean?,
    isOnline: Boolean,
    initialRoute: String,
    profileReturnRoute: String,
    onAddProfile: () -> Unit,
    viewModel: PlayarrExperienceViewModel,
    playerViewModel: ExperiencePlayerViewModel,
) {
    val playbackQueue by viewModel.playbackQueue.collectAsState()
    // Debug parity launches on a detail route sit on top of Movies (on Home), as web's Back from a deep-linked film does.
    val detailOnHome = parityRoute != null && initialRoute.startsWith("experience-detail")
    if (detailOnHome) LaunchedEffect(Unit) { navController.navigate("movies"); navController.navigate(initialRoute) }
    val playerDefaultsForPrewarm = LocalPlayarrDisplayPreferences.current.playerDefaults
    val playPrewarm = remember(playerViewModel, playerDefaultsForPrewarm) {
        PlayarrPlayPrewarm(
            prewarm = { id, settings -> playerViewModel.prewarmNext(id, playerDefaultsForPrewarm, settings) },
            release = playerViewModel::releasePrewarmLater,
        )
    }
    CompositionLocalProvider(LocalPlayPrewarm provides playPrewarm) {
    NavHost(navController, startDestination = if (detailOnHome) "home" else initialRoute, modifier = Modifier.fillMaxSize()) {
        composable("home") {
            ExperienceOnlineGate(isOnline, isTelevision, "home") {
                ExperienceHomeScreen(serverUrl, accessToken, isTelevision, canDownload == true, navController, viewModel)
            }
        }
        composable("search") {
            ExperienceOnlineGate(isOnline, isTelevision, "search") {
                ExperienceSearchScreen(serverUrl, accessToken, isTelevision, canDownload == true, navController, viewModel)
            }
        }
        listOf(
            "series" to WorkKind.Series,
            "movies" to WorkKind.Movie,
            "sites" to WorkKind.Site,
            "music" to WorkKind.Artist,
        ).forEach { (route, kind) ->
            // View, size and sort travel as the web query params (`series?view=cover&size=large&sort=date_added&order=desc`):
            // they seed the entry's SavedStateHandle, so deep links, rotation, process death and the saved back stack agree.
            composable(
                route = libraryRoutePattern(route),
                arguments = listOf(LibraryUrlState.VIEW, LibraryUrlState.SIZE, LibraryUrlState.SORT, LibraryUrlState.ORDER).map { name ->
                    navArgument(name) {
                        type = NavType.StringType
                        nullable = true
                        defaultValue = null
                    }
                },
                deepLinks = listOf(navDeepLink { uriPattern = "playarr://app/$route$LIBRARY_ROUTE_QUERY" }),
            ) { entry ->
                ExperienceOnlineGate(isOnline, isTelevision, route) {
                    ExperienceLibraryScreen(kind, serverUrl, accessToken, isTelevision, canDownload == true, navController, viewModel, entry.savedStateHandle)
                }
            }
        }
        composable(
            route = "experience-detail/{workId}?mediaFileId={mediaFileId}",
            arguments = listOf(
                navArgument("mediaFileId") {
                    type = NavType.StringType
                    nullable = true
                    defaultValue = null
                },
            ),
        ) { entry ->
            var detailMusicVisible by remember(entry) { mutableStateOf(false) }
            val currentPlaybackState by playerViewModel.player.state.collectAsState()
            val activeItem = playbackQueue.currentItem
            var detailMusicTimeline by remember { mutableStateOf(PlayarrPlayerTimeline()) }
            val musicDetailRoute = activeItem?.music == true && detailMusicVisible
            LaunchedEffect(activeItem?.mediaFileId, activeItem?.music, musicDetailRoute) {
                if (!musicDetailRoute) {
                    detailMusicTimeline = PlayarrPlayerTimeline()
                    return@LaunchedEffect
                }
                while (true) {
                    detailMusicTimeline = playerViewModel.timelineSnapshot()
                    delay(500)
                }
            }
            val musicTransport = if (activeItem?.music == true) {
                MusicInlineTransportState(
                    activeMediaFileId = activeItem.mediaFileId,
                    activeTitle = activeItem.displayTitle(LocalPlayarrLanguage.current),
                    activeAlbumId = activeItem.albumId,
                    isPlaying = currentPlaybackState.playWhenReady,
                    positionMs = detailMusicTimeline.positionMs,
                    durationMs = detailMusicTimeline.durationMs,
                    canPrevious = playbackQueue.canPrevious,
                    canNext = playbackQueue.canNext,
                    onTogglePlayback = playerViewModel::togglePlayback,
                    onSeekTo = playerViewModel::seekToSourcePosition,
                    onPrevious = { viewModel.movePlayback(-1) },
                    onNext = { viewModel.movePlayback(1) },
                )
            } else {
                null
            }
            ExperienceOnlineGate(isOnline, isTelevision, "experience-detail") {
                ExperienceDetailScreen(
                    workId = entry.arguments?.getString("workId").orEmpty(),
                    initialMediaFileId = entry.arguments?.getString("mediaFileId"),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = isTelevision,
                    canDownload = canDownload == true,
                    onBack = navController::popBackStack,
                    onOpenWork = { navController.navigate("experience-detail/$it") },
                    onPlay = { mediaFileId, orderedItems, startPositionMs, launchSettings ->
                        viewModel.startPlayback(mediaFileId, orderedItems, startPositionMs, launchSettings)
                        if (orderedItems.none { it.music }) {
                            navController.navigate("experience-player/${Uri.encode(mediaFileId)}")
                        }
                    },
                    musicTransport = musicTransport,
                    onIsMusicDetailChanged = { detailMusicVisible = it },
                )
            }
        }
        composable("experience-player/{mediaFileId}") { entry ->
            // Debug parity runs open the player on a media file id directly: seed the queue the detail page would have built.
            val routedId = entry.arguments?.getString("mediaFileId").orEmpty()
            LaunchedEffect(routedId) {
                if (parityRoute != null && playbackQueue.currentItem == null && routedId.isNotBlank()) viewModel.startPlayback(routedId, emptyList())
            }
            UnstagedForWebCssPx {
            ExperiencePlayerScreen(
                mediaFileId = entry.arguments?.getString("mediaFileId").orEmpty(),
                serverUrl = serverUrl,
                accessToken = accessToken,
                isTelevision = isTelevision,
                playbackQueue = playbackQueue,
                onMovePlayback = viewModel::movePlayback,
                onSelectPlayback = viewModel::selectPlayback,
                onBack = {
                    viewModel.refreshHomeAfterPlayback(playerViewModel.stopPlayback())
                    viewModel.clearPlayback()
                    navController.popBackStack()
                },
                onMinimise = navController::popBackStack,
                onClosePictureInPicture = {
                    viewModel.refreshHomeAfterPlayback(playerViewModel.stopPlayback())
                    viewModel.clearPlayback()
                    navController.popBackStack()
                },
                onOpenWork = { workId ->
                    playerViewModel.stopPlayback()
                    viewModel.clearPlayback()
                    navController.popBackStack()
                    navController.navigate("experience-detail/$workId")
                },
                viewModel = playerViewModel,
            )
            }
        }
        // `calendar?query=view%3Dagenda%26date%3D2026-10-04` seeds the calendar's SavedStateHandle (the nav arg name is
        // the handle key), carrying the exact query string the web calendar puts in its URL.
        composable(
            route = "calendar?query={query}",
            arguments = listOf(
                navArgument("query") {
                    type = NavType.StringType
                    nullable = true
                    defaultValue = null
                },
            ),
            deepLinks = listOf(navDeepLink { uriPattern = "playarr://app/calendar?query={query}" }),
        ) {
            ExperienceOnlineGate(isOnline, isTelevision, "calendar") {
                val calendarFirstEntry = remember { CalendarFirstEntry() }
                androidx.compose.runtime.CompositionLocalProvider(
                    io.playarr.shared.designsystem.component.LocalPlayarrRingKeyboardOnly provides (LocalStageScale.current != 1f),
                    LocalCalendarFirstEntry provides calendarFirstEntry,
                    io.playarr.shared.designsystem.page.LocalPlayarrNavRightExit provides (if (LocalStageScale.current != 1f) ({ calendarFirstEntry.requester?.let { runCatching { it.requestFocus() }.getOrDefault(false) } ?: false }) else null),
                ) {
                ExperienceCalendarRoute(
                    isTelevision = isTelevision,
                    onBack = { navController.openExperienceTopLevel("home") },
                    onOpenWork = { navController.navigate("experience-detail/$it") },
                    onPlay = { navController.navigate("experience-player/$it") },
                )
                }
            }
        }
        // `folders?query=root%3D<id>%26path%3DSeason%2520A` seeds the folder view's SavedStateHandle with the exact
        // query string the web Folders page puts in its URL.
        composable(
            route = "folders?query={query}",
            arguments = listOf(
                navArgument("query") {
                    type = NavType.StringType
                    nullable = true
                    defaultValue = null
                },
            ),
            deepLinks = listOf(navDeepLink { uriPattern = "playarr://app/folders?query={query}" }),
        ) {
            ExperienceOnlineGate(isOnline, isTelevision, "folders") {
                ExperienceFoldersScreen(
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = isTelevision,
                    onBack = { navController.openExperienceTopLevel("home") },
                    onPlay = { entry, queue ->
                        val mediaFileId = entry.mediaFileId ?: return@ExperienceFoldersScreen
                        viewModel.startPlayback(mediaFileId, queue)
                        navController.navigate("experience-player/${Uri.encode(mediaFileId)}")
                    },
                )
            }
        }
        composable("watchlist") {
            ExperienceOnlineGate(isOnline, isTelevision, "watchlist") {
                ExperienceWatchlistScreen(
                    isTelevision = isTelevision,
                    onBack = { navController.openExperienceTopLevel("home") },
                    navController = navController,
                    onPlay = { mediaFileId, title ->
                        viewModel.startPlayback(
                            mediaFileId,
                            listOf(PlayarrPlaybackQueueItem(mediaFileId = mediaFileId, title = title)),
                        )
                        navController.navigate("experience-player/${Uri.encode(mediaFileId)}")
                    },
                )
            }
        }
        composable("requests") {
            ExperienceOnlineGate(isOnline, isTelevision, "requests") {
                ExperienceRequestsScreen(
                    isTelevision = isTelevision,
                    onBack = { navController.openExperienceTopLevel("home") },
                )
            }
        }
        composable("playlists") {
            ExperienceOnlineGate(isOnline, isTelevision, "playlists") {
                ExperiencePlaylistsScreen(serverUrl, accessToken, isTelevision, navController)
            }
        }
        composable("playlists/{playlistId}") { entry ->
            ExperienceOnlineGate(isOnline, isTelevision, "playlists/{playlistId}") {
                ExperiencePlaylistDetailScreen(
                    playlistId = entry.arguments?.getString("playlistId").orEmpty(),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = isTelevision,
                    onBack = navController::popBackStack,
                    onOpenWork = { navController.navigate("experience-detail/$it") },
                    onPlay = { mediaFileId, orderedItems, startPositionMs, launchSettings ->
                        viewModel.startPlayback(mediaFileId, orderedItems, startPositionMs, launchSettings)
                        if (orderedItems.none { it.music }) {
                            navController.navigate("experience-player/${Uri.encode(mediaFileId)}")
                        }
                    },
                )
            }
        }
        composable("profiles") {
            val profileAvatar by viewModel.profileAvatar.collectAsState()
            val currentUserId by viewModel.currentUserId.collectAsState()
            val householdStatus by viewModel.household.collectAsState()
            val guardianFor = householdStatus?.guardianFor.orEmpty().toSet()
            ExperienceProfilesScreen(
                isTelevision = isTelevision,
                currentUserId = currentUserId.orEmpty(),
                currentAvatar = profileAvatar,
                onHome = { navController.openExperienceTopLevel(profileReturnRoute) },
                onSettings = { navController.openExperienceTopLevel("settings") },
                onAddProfile = onAddProfile,
                canApproveRequests = guardianFor.isNotEmpty(),
                onApproveRequests = { navController.navigate("guardian-approvals") },
            )
        }
        composable("guardian-approvals") {
            val currentUserId by viewModel.currentUserId.collectAsState()
            val householdStatus by viewModel.household.collectAsState()
            val guardianFor = householdStatus?.guardianFor.orEmpty().toSet()
            ExperienceOnlineGate(isOnline, isTelevision, "guardian-approvals") {
                ExperienceGuardianApprovalsScreen(
                    isTelevision = isTelevision,
                    selfId = currentUserId.orEmpty(),
                    guardianFor = guardianFor,
                    onBack = navController::popBackStack,
                )
            }
        }
        composable("settings") {
            ExperienceOnlineGate(isOnline, isTelevision, "settings") {
                ExperienceParitySettingsScreen(serverUrl, isTelevision, onBack = { navController.openExperienceTopLevel("home") })
            }
        }
        composable("downloads") {
            when (canDownload) {
                null -> PlayarrLoadingState(playarrString(PlayarrString.DownloadsLoading))
                false -> ExperienceNotFoundScreen()
                true -> ExperienceDownloadsScreen(
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = isTelevision,
                    isOnline = isOnline,
                    onBack = { navController.openExperienceTopLevel("home") },
                    onOpen = { download ->
                        if (download.state == io.playarr.shared.download.DownloadState.Completed) {
                            // A finished download plays straight from the device (no connection needed).
                            viewModel.startPlayback(download.mediaFileId, emptyList())
                            navController.navigate("experience-player/${Uri.encode(download.mediaFileId)}")
                        } else {
                            navController.navigate(
                                "experience-detail/${download.workId}?mediaFileId=${Uri.encode(download.mediaFileId)}",
                            )
                        }
                    },
                )
            }
        }
    }
    }
}

internal fun restorableExperienceRoute(
    route: String?,
    workId: String? = null,
    mediaFileId: String? = null,
    playlistId: String? = null,
    library: LibraryUrlState = LibraryUrlState(),
): String? {
    val base = route?.substringBefore('?')
    return when {
        base in libraryRoutes -> libraryRouteFor(base!!, library)
        base in setOf("home", "search", "calendar", "folders", "playlists", "watchlist", "requests", "settings", "downloads") -> base
        route == "experience-detail/{workId}?mediaFileId={mediaFileId}" -> workId?.takeIf(String::isNotBlank)?.let { id ->
            buildString {
                append("experience-detail/")
                append(id.asUrlPathSegment())
                mediaFileId?.takeIf(String::isNotBlank)?.let {
                    append("?mediaFileId=")
                    append(it.asUrlPathSegment())
                }
            }
        }
        route == "playlists/{playlistId}" -> playlistId?.takeIf(String::isNotBlank)?.let { "playlists/${it.asUrlPathSegment()}" }
        else -> null
    }
}

@Composable
private fun ExperienceOnlineGate(
    isOnline: Boolean,
    isTelevision: Boolean,
    route: String,
    content: @Composable () -> Unit,
) {
    if (shouldShowPlayarrOfflineState(isOnline, route)) {
        ExperienceOfflineScreen(isTelevision)
    } else {
        content()
    }
}

@Composable
private fun ExperienceOfflineScreen(isTelevision: Boolean) {
    BoxWithConstraints(
        modifier = Modifier.fillMaxSize().background(WebSurface),
        contentAlignment = Alignment.Center,
    ) {
        val wide = isTelevision || maxWidth >= 760.dp
        val artwork: @Composable () -> Unit = {
            Box(
                modifier = Modifier
                    .size(if (wide) 164.dp else 116.dp)
                    .clip(CircleShape)
                    .background(WebAccent.copy(alpha = 0.12f))
                    .border(2.dp, WebInk.copy(alpha = 0.82f), CircleShape)
                    .padding(if (wide) 34.dp else 24.dp),
                contentAlignment = Alignment.Center,
            ) {
                Canvas(Modifier.fillMaxSize()) {
                    val stroke = Stroke(width = size.minDimension * 0.055f)
                    val panelTopLeft = Offset(size.width * 0.08f, size.height * 0.2f)
                    val panelSize = Size(size.width * 0.72f, size.height * 0.58f)
                    drawRoundRect(
                        color = WebInk,
                        topLeft = panelTopLeft,
                        size = panelSize,
                        cornerRadius = CornerRadius(size.minDimension * 0.08f),
                        style = stroke,
                    )
                    listOf(0.36f, 0.49f, 0.62f).forEachIndexed { index, y ->
                        drawLine(
                            color = WebInk,
                            start = Offset(size.width * 0.2f, size.height * y),
                            end = Offset(size.width * (if (index == 2) 0.55f else 0.67f), size.height * y),
                            strokeWidth = size.minDimension * 0.045f,
                        )
                    }
                    drawCircle(
                        color = WebAccent,
                        radius = size.minDimension * 0.14f,
                        center = Offset(size.width * 0.79f, size.height * 0.24f),
                    )
                    drawCircle(
                        color = WebInk,
                        radius = size.minDimension * 0.14f,
                        center = Offset(size.width * 0.79f, size.height * 0.24f),
                        style = stroke,
                    )
                }
            }
        }
        val copy: @Composable () -> Unit = {
            Column(
                modifier = Modifier.widthIn(max = 480.dp),
                horizontalAlignment = if (wide) Alignment.Start else Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    playarrString(PlayarrString.OfflineTitle),
                    color = WebInk,
                    fontSize = if (wide) 28.sp else 22.sp,
                    fontWeight = FontWeight.ExtraBold,
                    textAlign = if (wide) androidx.compose.ui.text.style.TextAlign.Start else androidx.compose.ui.text.style.TextAlign.Center,
                )
                Text(
                    playarrString(PlayarrString.OfflineDescription),
                    color = WebInkMuted,
                    fontSize = if (wide) 14.sp else 12.sp,
                    lineHeight = if (wide) 21.sp else 18.sp,
                    textAlign = if (wide) androidx.compose.ui.text.style.TextAlign.Start else androidx.compose.ui.text.style.TextAlign.Center,
                )
            }
        }
        if (wide) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 176.dp, end = 96.dp, top = 96.dp, bottom = 120.dp),
                horizontalArrangement = Arrangement.spacedBy(42.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                artwork()
                copy()
            }
        } else {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 32.dp, end = 32.dp, top = 86.dp, bottom = 116.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(28.dp, Alignment.CenterVertically),
            ) {
                artwork()
                copy()
            }
        }
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun ExperienceHomeScreen(
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    navController: NavHostController,
    viewModel: PlayarrExperienceViewModel,
) {
    val homeView = LocalPlayarrDisplayPreferences.current.homeView
    val railLanguageCode = LocalPlayarrLanguage.current.resolved.code
    LaunchedEffect(railLanguageCode) { viewModel.setRailLanguage(railLanguageCode) }
    // Customise Home lives in Settings now; pick up any change made there each time Home opens.
    LaunchedEffect(Unit) { viewModel.refreshHomeRails() }
    // Survives leaving Home for a detail page: the card (and its rail) that last had focus gets it back on return.
    var savedSelectedId by rememberSaveable { mutableStateOf<String?>(null) }
    var savedRailKey by rememberSaveable { mutableStateOf<String?>(null) }
    val state by viewModel.home.collectAsState()
    val progress by viewModel.progress.collectAsState()
    val progressByWork = remember(progress) { progress.associateBy(WatchProgress::workId) }
    LiveRefreshEffect(viewModel.liveBus, HOME_LIVE_INTEREST, { viewModel.homeFetchStartedMs }, viewModel::refreshHome)
    when (val current = state) {
        ExperienceLoad.Loading -> PlayarrLoadingState(playarrString(PlayarrString.HomePreparing))
        is ExperienceLoad.Failed -> PlayarrErrorState(current.message, viewModel::loadHome)
        is ExperienceLoad.Ready -> {
            if (current.value.isEmpty()) {
                PlayarrEmptyState(
                    playarrString(PlayarrString.HomeEmptyTitle),
                    playarrString(PlayarrString.HomeEmptyDescription),
                )
                return
            }
            val allWorks = current.value.flatMap(HomeRail::works)
            // Marker for the device performance A/B (scripts/parity/android-tv/perf-ab.sh): Home content is on screen.
            LaunchedEffect(Unit) {
                withFrameNanos { }
                withFrameNanos { }
                android.os.Trace.beginSection("pl:home_ready"); android.os.Trace.endSection()
                android.util.Log.i("PlayarrPerf", "home_ready")
            }
            val selectedId = savedSelectedId?.takeIf { id -> allWorks.any { it.id == id } } ?: allWorks.first().id
            val activeRailKey = savedRailKey?.takeIf { key -> current.value.any { it.key == key } } ?: current.value.first().key
            var contextWork by remember { mutableStateOf<Work?>(null) }
            var resumeChooser by remember { mutableStateOf<PlayarrOnDeckEntry?>(null) }
            val homeScope = rememberCoroutineScope()
            val selected = allWorks.firstOrNull { it.id == selectedId } ?: allWorks.first()
            resumeChooser?.let { entry ->
                val plan = entry.resumePlan
                if (plan != null) {
                    PlayarrResumeChooserDialog(
                        plan = plan,
                        seriesTitle = entry.work.title,
                        onDismiss = { resumeChooser = null },
                        onSelect = { option ->
                            resumeChooser = null
                            homeScope.launch {
                                val queue = viewModel.resumeQueueFor(entry.work.id, option)
                                if (queue == null) {
                                    navController.navigate("experience-detail/${Uri.encode(entry.work.id)}")
                                } else {
                                    viewModel.startPlayback(option.mediaFileId, queue)
                                    navController.navigate("experience-player/${Uri.encode(option.mediaFileId)}")
                                }
                            }
                        },
                    )
                }
            }
            ExperienceStage(
                selected = selected,
                serverUrl = serverUrl,
                accessToken = accessToken,
                isTelevision = isTelevision,
                feature = {
                    val runtimes by viewModel.runtimes.collectAsState()
                    // Web fetches the focused title's detail after a short dwell; only films carry a runtime.
                    LaunchedEffect(selected.id) {
                        if (selected.kind == WorkKind.Movie) { kotlinx.coroutines.delay(250); viewModel.loadRuntime(selected.id) }
                    }
                    FeatureCopy(selected, true, FeatureCopyStyle.Home, runtimes[selected.id])
                },
                rails = {
                    val railsState = androidx.compose.foundation.lazy.rememberLazyListState()
                    var focusedRailKey by remember { mutableStateOf<String?>(null) }
                    // Web Home rules: see PlayarrTvNavigation.kt. Rails are indexed so UP/DOWN keep the card column.
                    val tvRails = remember { TvRails(homeScope, TvRails.Vertical.ClosestX) }
                    tvRails.sizes = current.value.map { it.works.size }
                    tvRails.columnState = railsState
                    // Web: LEFT from the first card reaches the rail item nearest the card (geometric), not the current page's item.
                    tvRails.onLeftEdge = { false }
                    // Nothing sits above the first rail (Customise Home now lives in Settings), so UP at the top edge stays put.
                    tvRails.onUpEdge = { false }
                    // Web `data-tv-focus-default`: RIGHT from the nav rail lands on the first card of the first rail.
                    val homeEntry = LocalTvContentEntry.current
                    DisposableEffect(tvRails) {
                        homeEntry.enter = { homeScope.launch { tvRails.focus(0, 0) } }
                        onDispose { homeEntry.enter = null }
                    }
                    if (isTelevision) {
                        // Web's default focus: the last focused card, else the first card of the first rail.
                        TvDefaultFocusEffect(Unit) {
                            // After playback or a detail page: the card just opened or watched, wherever its rail is now
                            // (On deck reorders), else the first card of the first rail.
                            val rails = current.value
                            val rail = rails.indexOfFirst { rail -> rail.key == activeRailKey && rail.works.any { it.id == selectedId } }
                                .takeIf { it >= 0 }
                                ?: rails.indexOfFirst { rail -> rail.works.any { it.id == selectedId } }.takeIf { it >= 0 }
                                ?: 0
                            val card = rails[rail].works.indexOfFirst { it.id == selectedId }.coerceAtLeast(0)
                            tvRails.focus(rail, card)
                        }
                    }
                    // D-pad Up/Down glides the focused rail to the same anchor (the top
                    // of the content padding) instead of nudging by whatever bring-into-view
                    // needs. animateScrollToItem is cancelled and restarted by the next
                    // focused rail, so a held key coalesces to the latest target.
                    // Web opens Home with the first rail at the Library grid's first-row top (--library-rail-top) and cannot centre it
                    // higher; later rails still centre on the viewport, so they sit this far below the first rail's anchor.
                    val homeTvStage = LocalStageScale.current == 1f
                    val homeCardWidth = tvPosterCardWidthHere(LocalPlayarrDisplayPreferences.current.artworkSize, cover = homeView == PlayarrHomeViewPreference.Cover)
                    val homeCardHeight = if (homeView == PlayarrHomeViewPreference.Cover) homeCardWidth * 1.5f else homeCardWidth * 9f / 16f
                    // Web centres the focused rail on the viewport, so a taller card (portrait posters, small thumbnails) lifts the row by half
                    // the extra height: measured on web at all three sizes in both modes, 389.9 dp at the 327.2 x 184 dp medium thumbnail.
                    val homeCentredTop = (389.9.dp - (homeCardHeight - 184.05.dp) / 2f) * homeStageVerticalScale()
                    // The rail heading is drawn 12.1 dp below the list's content top (see the heading offset in ExperienceMediaRail), so the list
                    // starts that much above web's --library-rail-top for the heading box to open on it.
                    val homeFirstTop = homeFirstRailTop(homeTvStage, homeCentredTop, webVu(128f, 15f, 174f))
                    val homeLiftPx = if (homeTvStage) with(LocalDensity.current) { (homeCentredTop - homeFirstTop).toPx().toInt() } else 0
                    LaunchedEffect(focusedRailKey) {
                        val index = current.value.indexOfFirst { it.key == focusedRailKey }
                        if (isTelevision && index >= 0) railsState.animateScrollToItem(index, if (index == 0) 0 else -homeLiftPx)
                    }
                    Box(Modifier.fillMaxSize()) {
                    // Phone: a focused rail scrolls clear of the bottom nav (98 dp of list padding) instead of settling under it.
                    val homeDensity = LocalDensity.current
                    val homeSpec = remember(homeDensity) { MinimalBringIntoViewSpec(0f, with(homeDensity) { 112.dp.toPx() }) }
                    androidx.compose.runtime.CompositionLocalProvider(
                        androidx.compose.foundation.gestures.LocalBringIntoViewSpec provides (if (isTelevision) androidx.compose.foundation.gestures.LocalBringIntoViewSpec.current else homeSpec),
                    ) {
                    // Television: the list reaches left over the rail gutter so each rail's viewport can (see ExperienceMediaRail).
                    // Web `--tv-track-left-fade` is now the Library grid's own left padding (--card-pad-left, 53.8 px at 1920): the cards
                    // start that far inside the panel, and nothing fades inside the aligned edge.
                    val railGutter = if (!isTelevision) 0.dp else if (homeTvStage) webVw(28f, 2.8f, 54f) else tvTrackGutter()
                    LazyColumn(
                        state = railsState,
                        // Web `.tv-home-rails` is a `[data-tv-scroll-container]`: the same vertical edge fade as every scroller (0.3 floor, eased).
                        modifier = if (isTelevision) Modifier.fillMaxSize().then(if (homeTvStage) Modifier else Modifier.extendStart(railGutter))
                            .playarrEdgeFades(railsState.canScrollBackward, railsState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical,
                                // The page behind the rails (measured: 26 luma in dark); the library panel colour is lighter.
                                panel = PlayarrWebTheme.palette.let { if (it.dark) Color(0xFF1A171A) else Color(0xFFF2F0F0) })
                        else Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(
                            start = railGutter,
                            top = if (isTelevision) homeFirstTop else 78.dp + webPhoneInsets().asPaddingValues().calculateTopPadding(),
                            // Web `.tv-home-rails` padding-block is half the viewport on both ends, so the last rail can reach the same anchor as the first.
                            bottom = if (isTelevision) 540.dp * homeStageVerticalScale() else 98.dp,
                        ),
                        verticalArrangement = Arrangement.spacedBy(if (!isTelevision) 54.7.dp else if (LocalStageScale.current == 1f) 52.8.dp else webVu(38f, 5f, 64f) - 6.5.dp),
                    ) {
                        itemsIndexed(current.value, key = { _, rail -> rail.key }) { railIndex, rail ->
                            ExperienceMediaRail(
                                rail = rail,
                                rails = if (isTelevision) tvRails else null,
                                railIndex = railIndex,
                                serverUrl = serverUrl,
                                accessToken = accessToken,
                                isTelevision = isTelevision,
                                homeView = homeView,
                                selectedId = selectedId,
                                active = rail.key == activeRailKey && (isTelevision || savedSelectedId != null),
                                // Web touch Home refs (republished 2026-10-19) blur the default focus: no card is selected until one is touched.
                                progressByWork = progressByWork,
                                onSelected = { savedSelectedId = it.id; savedRailKey = rail.key },
                                onClick = { work, onDeck ->
                                    if (onDeck?.resumePlan?.isStacked == true) {
                                        // Several ways to continue: ask here instead of opening the series.
                                        resumeChooser = onDeck
                                        return@ExperienceMediaRail
                                    }
                                    val mediaFileId = onDeck?.episode?.mediaFileId
                                        ?: onDeck?.progress?.mediaFileId
                                    val route = "experience-detail/${Uri.encode(work.id)}"
                                    navController.navigate(
                                        if (mediaFileId == null) route
                                        else "$route?mediaFileId=${Uri.encode(mediaFileId)}",
                                    )
                                },
                                onContext = { contextWork = it },
                                onRailFocused = { focusedRailKey = rail.key },
                            )
                        }
                    }
                    }
                    }
                },
            )
            contextWork?.let { work ->
                MediaContextDialog(
                    work = work,
                    onDismiss = { contextWork = null },
                    onOpen = { contextWork = null; navController.navigate("experience-detail/${work.id}") },
                    onMark = { watched -> viewModel.markWork(work, watched); contextWork = null },
                    canDownload = canDownload,
                    preferredMediaFileId = viewModel.progress.collectAsState().value.firstOrNull { it.workId == work.id }?.mediaFileId,
                    onPlay = { id -> contextWork = null; navController.navigate("experience-player/${Uri.encode(id)}") },
                )
            }
        }
    }
}

/**
 * Top of the Home rails list. Television opens the first rail at web's `--library-rail-top`, less the 12.1 dp the heading is
 * drawn below the list top; a tablet keeps its own anchor, the centred one less 255 dp.
 */
internal fun homeFirstRailTop(tvStage: Boolean, centredTop: Dp, libraryRailTop: Dp): Dp =
    if (tvStage) libraryRailTop - 12.1.dp else centredTop - 255.dp

@Composable
private fun ExperienceStage(
    selected: Work,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    feature: @Composable () -> Unit,
    rails: @Composable () -> Unit,
) {
    Box(modifier = Modifier.fillMaxSize().parityBackground("container", WebSurface)) {
        HeroBackdropStack {
        if (!isTelevision) {
            PhoneKeyArt(selected, serverUrl, accessToken, Modifier.fillMaxSize())
            PhoneStageWash(Modifier.fillMaxSize())
        } else {
        AuthenticatedArtwork(
            work = selected,
            kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
            serverUrl = serverUrl,
            accessToken = accessToken,
            contentScale = ContentScale.Crop,
            modifier = Modifier.heroBackdrop(isTelevision, 0.53f, 0.55f),
            heroStyle = true,
        )
        Box(
            Modifier.fillMaxSize().heroScrim(isTelevision),
        )
        }
        }
        if (isTelevision) {
            Box(Modifier.fillMaxWidth(0.38f).fillMaxHeight().padding(start = playarrPageMetrics(true).start, top = tvHeroTop(), end = 28.dp), contentAlignment = Alignment.TopStart) {
                feature()
            }
            Box(
                // Television: web `.tv-home-rails` starts where the Library grid panel starts (--card-rail-vw, 62%).
                // At 1280 x 800 it starts where the Library rail does (522 css px, 40.8% of the width).
                Modifier.fillMaxHeight().fillMaxWidth(0.62f).align(Alignment.CenterEnd).parityBox("container").background(
                    webRailSurfaceBrush(),
                ),
            ) {
                // Tablet web: the panel starts at 486.4 css px (62%) but its rails start 35.6 css px in, at the Library rail's 522.
                Box(Modifier.fillMaxSize().padding(start = if (LocalStageScale.current != 1f) (35.61f / LocalStageScale.current).dp else 0.dp)) { rails() }
            }
        } else {
            Box(Modifier.fillMaxSize()) {
                Box(Modifier.padding(top = 58.dp + webPhoneInsets().asPaddingValues().calculateTopPadding()).fillMaxSize().parityBox("container").background(phoneHomePanelBrush()))
                rails()
            }
        }
    }
}

/** Web `.tv-rail-surface` gradient (frost = surface-soft 44-48% into surface-strong) for the right-hand content column. */
@Composable
internal fun webRailSurfaceBrush(): Brush {
    val frost = androidx.compose.ui.graphics.lerp(WebSurfaceStrong, WebSurfaceSoft, if (webIsDark) 0.44f else 0.48f)
    val soft = if (webIsDark) floatArrayOf(0.72f, 0.90f, 0.97f) else floatArrayOf(0.68f, 0.88f, 0.96f)
    return Brush.horizontalGradient(
        0f to Color.Transparent,
        0.12f to frost.copy(alpha = soft[0]),
        0.34f to frost.copy(alpha = soft[1]),
        0.62f to frost.copy(alpha = soft[2]),
        1f to frost,
    )
}

/**
 * Web `-webkit-line-clamp` ends the last line at a word boundary with a joined ellipsis ("heavy…"), where Compose's
 * `TextOverflow.Ellipsis` cuts mid-word ("sta…"). Drop whole words until the text plus the ellipsis fits `maxLines`.
 */
@Composable
internal fun WebClampedText(
    text: String,
    color: Color,
    fontSize: androidx.compose.ui.unit.TextUnit,
    lineHeight: androidx.compose.ui.unit.TextUnit,
    fontWeight: FontWeight,
    style: androidx.compose.ui.text.TextStyle,
    maxLines: Int,
    modifier: Modifier = Modifier,
    minLines: Int = 1,
) {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val resolved = androidx.compose.material3.LocalTextStyle.current.merge(style)
        .merge(androidx.compose.ui.text.TextStyle(color = color, fontSize = fontSize, lineHeight = lineHeight, fontWeight = fontWeight))
    androidx.compose.foundation.layout.BoxWithConstraints(modifier) {
        val width = constraints.maxWidth
        val shown = remember(text, width, resolved, maxLines) {
            fun fits(candidate: String) = !measurer.measure(
                candidate, resolved, constraints = androidx.compose.ui.unit.Constraints(maxWidth = width), maxLines = maxLines,
            ).didOverflowHeight
            if (fits(text)) return@remember text
            val words = text.trim().split(' ')
            var lo = 1
            var hi = words.size - 1
            while (lo < hi) {
                val mid = (lo + hi + 1) / 2
                if (fits(words.take(mid).joinToString(" ") + "\u2026")) lo = mid else hi = mid - 1
            }
            words.take(lo).joinToString(" ") + "\u2026"
        }
        Text(shown, color = color, fontSize = fontSize, lineHeight = lineHeight, fontWeight = fontWeight, style = style, maxLines = maxLines, minLines = minLines)
    }
}

/** [text] cut at every place a line may break (Unicode line breaking), each piece with its trailing space. */
internal fun webLineBreakPieces(text: String, locale: java.util.Locale = java.util.Locale.ROOT): List<String> {
    val breaks = java.text.BreakIterator.getLineInstance(locale).apply { setText(text) }
    val pieces = ArrayList<String>()
    var from = breaks.first()
    while (true) {
        val to = breaks.next()
        if (to == java.text.BreakIterator.DONE) return pieces
        pieces += text.substring(from, to)
        from = to
    }
}

/** Lines that greedy wrapping of [count] pieces needs when [fits] (from, to) tells whether a run fits; one piece always takes a line. */
internal fun greedyLineCount(count: Int, fits: (Int, Int) -> Boolean): Int {
    var lines = 0
    var at = 0
    while (at < count) {
        var end = at + 1
        while (end < count && fits(at, end + 1)) end++
        at = end
        lines++
    }
    return lines
}

/**
 * Web hero title (`h2`: 69.12 px / 560, tracking -0.072em, line-height 0.9, max-width 9ch, as many lines as the title needs).
 * Compose will not compress a line box below the font's own metrics, so each wrapped line is drawn in its own
 * 62.208 dp box with the glyphs centred, which is where CSS puts them.
 */
@Composable
internal fun WebHeroTitle(title: String, modifier: Modifier = Modifier, exportRole: String = "heading") {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val density = LocalDensity.current
    val style = androidx.compose.ui.text.TextStyle(
        color = WebInk,
        fontSize = 69.12.sp,
        fontWeight = FontWeight(560),
        // Web -0.072em is -4.977 px; Android lays this size 0.067 px per glyph wider than the browser (measured against HarfBuzz and the web run widths).
        letterSpacing = (-5.044).sp,
        fontFamily = webFontFamily,
        textMotion = if (webFontFamily != null) androidx.compose.ui.text.style.TextMotion.Animated else null,
    )
    val lines = remember(title, density, webFontFamily) {
        // CSS `max-width: 9ch`: nine advances of the "0" glyph in the title font, without the letter spacing.
        // Exact (float) advance, floored once: nine rounded-up single advances made the box ~4 px wider than web's.
        val nineCh = measurer.measure("0".repeat(9), style.copy(letterSpacing = 0.sp)).getLineRight(0).toInt()
        fun measureAt(width: Int) = measurer.measure(
            text = title,
            style = style,
            constraints = androidx.compose.ui.unit.Constraints(maxWidth = width),
        )
        // CSS `text-wrap: balance` as Chrome does it: keep the greedy line count, then choose the break set with the smallest
        // sum of squared line widths plus a one-word-last-line penalty (checked against Chrome on 400 random titles: 97% of titles). Breaks fall after spaces and hyphens.
        val greedy = measureAt(nineCh)
        var tokens = title.split(Regex("(?<=\\s)|(?<=-)")).filter { it.isNotEmpty() }
        fun lineText(from: Int, to: Int) = tokens.subList(from, to).joinToString("").trimEnd()
        val widthMemo = HashMap<Long, Float>()
        fun lineWidth(from: Int, to: Int) = widthMemo.getOrPut(from.toLong() * 1000 + to) {
            measurer.measure(lineText(from, to), style, softWrap = false, maxLines = 1).size.width.toFloat()
        }
        // Compose breaks a word wider than the box between letters; CSS keeps it whole and lets it overflow. ICU gives the real break
        // opportunities (Thai and CJK have some without a space), and each over-wide piece takes a line of its own.
        val pieces = webLineBreakPieces(title)
        val overWide = pieces.any { measurer.measure(it.trimEnd(), style, softWrap = false, maxLines = 1).size.width > nineCh }
        if (overWide) tokens = pieces
        if (overWide && tokens.size < 2) return@remember listOf(title)
        if (greedy.lineCount < 2 || tokens.size < 2) {
            return@remember (0 until greedy.lineCount).map { title.substring(greedy.getLineStart(it), greedy.getLineEnd(it, visibleEnd = true)).trimEnd() }
        }
        val lineCount = if (overWide) greedyLineCount(tokens.size) { from, to -> lineWidth(from, to) <= nineCh } else greedy.lineCount
        // best[k][i]: least sum of squared widths for tokens i.. in exactly k lines (each line fits, or is one token).
        val best = HashMap<Long, Pair<Float, Int>?>()
        fun solve(i: Int, k: Int): Pair<Float, Int>? = best.getOrPut(i.toLong() * 100 + k) {
            if (i == tokens.size) return@getOrPut if (k == 0) 0f to tokens.size else null
            if (k == 0) return@getOrPut null
            var pick: Pair<Float, Int>? = null
            for (j in i + 1..tokens.size) {
                val w = lineWidth(i, j)
                if (w > nineCh && j > i + 1) break
                val rest = solve(j, k - 1) ?: continue
                // Chrome avoids a one-word last line when the cost is close ("2 Cold 2 Stormy" breaks after "Cold").
                val orphan = if (j == tokens.size && !lineText(i, j).contains(' ')) 5000f else 0f
                val cost = w * w + rest.first + orphan
                if (pick == null || cost < pick.first) pick = cost to j
            }
            pick
        }
        val plan = solve(0, lineCount)
        if (plan == null) {
            return@remember (0 until greedy.lineCount).map { title.substring(greedy.getLineStart(it), greedy.getLineEnd(it, visibleEnd = true)).trimEnd() }
        }
        val out = ArrayList<String>()
        var at = 0
        var left = lineCount
        while (at < tokens.size && left > 0) { val end = solve(at, left)!!.second; out += lineText(at, end); at = end; left-- }
        return@remember out
    }
    val widest = remember(lines, style) { lines.maxOfOrNull { measurer.measure(it, style, softWrap = false, maxLines = 1).let { m -> m.getLineRight(0) - m.getLineLeft(0) } + style.letterSpacing.value } ?: 0f }
    // Web run bounds: the glyph box of the first to the last line (the 62.2 px line boxes are shorter than the 94 px glyph box).
    Column(modifier.semantics(mergeDescendants = true) { contentDescription = title }) {
        lines.forEach { line ->
            Box(Modifier.height(62.208.dp)) {
                Text(
                    line,
                    style = style,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Visible,
                    modifier = Modifier.wrapContentHeight(Alignment.CenterVertically, unbounded = true).then(if (exportRole == "heading") Modifier.semantics { heading() } else Modifier),
                )
            }
        }
    }
}

/** Which web hero block a television [FeatureCopy] mirrors. */
private enum class FeatureCopyStyle { Home, Library, Detail }

@Composable
private fun FeatureCopy(work: Work, isTelevision: Boolean = false, style: FeatureCopyStyle = FeatureCopyStyle.Detail, runtimeMs: Long? = null) {
    val language = LocalPlayarrLanguage.current
    val kind = work.kind.playarrSingularLabel()
    val genre = work.genres.firstOrNull() ?: playarrString(PlayarrString.HomeDefaultGenre)
    if (isTelevision && style != FeatureCopyStyle.Detail) {
        // Web `DetailsPanel` (`.details-panel.is-stage`): eyebrow, title, meta and overview in a 455 dp column from y 259.2,
        // `--dp-soft` text with a 14 px surface glow, over its own surface band (`.details-panel::before`).
        val library = style == FeatureCopyStyle.Library
        val palette = PlayarrWebTheme.palette
        val soft = palette.detailsSoft
        val glow = WebTextStyle.copy(shadow = androidx.compose.ui.graphics.Shadow(WebSurface.copy(alpha = 0.9f), blurRadius = 14f * LocalDensity.current.density))
        // Tablet web at 1280 x 800: the clamp minimums bite, so the eyebrow, meta and overview are larger than at 1920 and sit lower.
        val tabletHero = LocalStageScale.current != 1f
        val homeOverviewFont = webVw(9.28f, 0.67f, 13.44f).value
        val metaFont = webVw(9.92f, 0.68f, 13.76f).value
        val overviewFont = webVw(10.24f, 0.72f, 14.72f).value
        Column(Modifier.width(455.dp).detailsPanelBand()) {
            Text(
                if (library) {
                    (work.genres.firstOrNull() ?: kind).uppercase(language.locale)
                } else {
                    playarrString(PlayarrString.HomeKindGenre, "kind" to kind, "genre" to genre).uppercase(language.locale)
                },
                color = palette.brandInk,
                fontSize = webVw(9.28f, 0.64f, 13f).value.sp,
                fontWeight = FontWeight(860),
                letterSpacing = 0.983.sp,
                lineHeight = 18.432.sp,
                style = glow,
                modifier = Modifier.offset(y = 1.dp),
            )
            WebHeroTitle(work.title, Modifier.padding(top = 25.9.dp + (if (tabletHero) 3.7.dp else 0.dp)))
            val runtime = runtimeMs?.let { formatPlayarrVideoRuntime(it, language) }
            if (library) {
                // The release year, never the library added date (ruling 2026-10-08); web adds the runtime last. Series show their run ("2011\u20132017") as web does.
                val metaStyle = glow.merge(androidx.compose.ui.text.TextStyle(fontSize = metaFont.sp, lineHeight = (metaFont * 1.5f).sp, fontWeight = FontWeight(600)))
                WebInlineRow(
                    listOfNotNull(
                        playarrYearRange(work.releaseDate, work.endDate),
                        work.genres.take(2).joinToString(" \u00B7 ").ifBlank { kind },
                        runtime,
                    ),
                    gap = 12.8.dp + (if (tabletHero) 6.dp else 0.dp), style = metaStyle,
                    modifier = Modifier.padding(top = 27.dp + (if (tabletHero) 4.5.dp else 0.dp)),
                ) {
                    Text(it, color = soft, fontSize = metaFont.sp, lineHeight = (metaFont * 1.5f).sp, fontWeight = FontWeight(600), style = glow)
                }
            } else if (runtime != null) {
                // Web Home `DetailsPanel` meta: the runtime alone.
                Text(runtime, color = soft, fontSize = homeOverviewFont.sp, lineHeight = (homeOverviewFont * 1.58f).sp, fontWeight = FontWeight(600), style = glow, modifier = Modifier.padding(top = 21.6.dp + (if (tabletHero) 3.dp else 0.dp)))
            }
            WebClampedText(
                work.overview?.takeIf(String::isNotBlank) ?: playarrString(PlayarrString.HomeNoSynopsis),
                color = soft,
                fontSize = if (library) overviewFont.sp else homeOverviewFont.sp,
                lineHeight = if (library) (overviewFont * 1.58f).sp else (homeOverviewFont * 1.58f).sp,
                fontWeight = FontWeight(600),
                style = glow,
                maxLines = 5,
                // Web `max-width: 42ch` of the overview font: 324 dp on Home, 348 dp in the library.
                modifier = Modifier.padding(top = 21.7.dp + (if (tabletHero) 2.dp else 0.dp)).widthIn(max = if (library) (if (tabletHero) 387.dp else 348.dp) else if (tabletHero) 350.dp else 324.dp),
            )
        }
        return
    }
    Column {
        Text(
            playarrString(PlayarrString.HomeKindGenre, "kind" to kind, "genre" to genre).uppercase(language.locale),
            color = WebKicker,
            fontSize = 12.sp,
            fontWeight = FontWeight(820),
            letterSpacing = 1.2.sp,
        )
        Text(
            work.title,
            color = WebInk,
            fontSize = if (isTelevision) 69.sp else 42.sp,
            fontWeight = FontWeight.Medium,
            letterSpacing = (-2).sp,
            lineHeight = if (isTelevision) 62.sp else 38.sp,
            modifier = Modifier.padding(top = 20.dp),
        )
        Text(
            work.overview?.takeIf(String::isNotBlank) ?: playarrString(PlayarrString.HomeNoSynopsis),
            color = WebInkSoft,
            fontSize = 14.sp,
            lineHeight = 21.sp,
            maxLines = 5,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 20.dp),
        )
    }
}

@Composable
internal fun ExperienceMediaRail(
    rail: HomeRail,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    homeView: PlayarrHomeViewPreference,
    selectedId: String,
    progressByWork: Map<String, WatchProgress>,
    onSelected: (Work) -> Unit,
    onClick: (Work, PlayarrOnDeckEntry?) -> Unit,
    onContext: (Work) -> Unit,
    onRailFocused: () -> Unit = {},
    /** The rail that holds the selection; only its card (and heading) draw the selected state. */
    active: Boolean = true,
    /** Draw the selected card's ring even while [active] (the heading scale) is off. */
    markSelected: Boolean = active,
    /** Television: the D-pad navigator this rail belongs to, and the rail's position in it. */
    rails: TvRails? = null,
    railIndex: Int = 0,
) {
    val density = LocalDensity.current
    val collection = playarrString(PlayarrString.LibraryCollectionTitles)
    val railTitle = rail.literalTitle ?: rail.title?.let { playarrString(it) }.orEmpty()
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .onFocusChanged { if (it.hasFocus) onRailFocused() }
    ) {
        if (isTelevision) {
            // Web `.tv-home-rail h2`: 17.664 px / 610, no count line; cards start 58.9 px below the heading top.
            // Guarded TV geometry places the web h2 box at y=402px; the native rail Text starts at the
            // LazyColumn content top y=389.9dp. The TV context maps dp 1:1 to pixels, so translate the
            // heading's drawing by that measured difference without changing its line box or card origin.
            val headingInkOffset = 402.dp - 389.9.dp
            // Web clamp(0.76rem, 0.92 vw, 1.18rem): 17.664 px at 1920, 12.16 css px on a 1280 tablet (stage units).
            val headingSize = webVw(12.16f, 0.92f, 18.88f).value
            Text(
                railTitle,
                color = WebInk,
                fontSize = headingSize.sp,
                fontWeight = FontWeight(610),
                letterSpacing = (-0.03f * headingSize).sp,
                lineHeight = (if (LocalStageScale.current != 1f) headingSize * 1.316f else headingSize * 1.5f).sp,
                modifier = Modifier.graphicsLayer { translationY = headingInkOffset.toPx() - (if (railIndex > 0) 2.2.dp.toPx() else 0f) }.semantics { heading() },
            )
        } else {
            // Web phone rail heading: 24 px tall, 16 px / 610; the active rail's title is drawn 1.16x, lifted 1 px.
            Box(Modifier.fillMaxWidth().height(24.dp).padding(start = 16.dp), contentAlignment = Alignment.CenterStart) {
                Text(
                    railTitle, color = WebInk, fontSize = 16.sp, lineHeight = 24.sp, fontWeight = FontWeight(610), letterSpacing = (-0.48).sp,
                    style = WebTextStyle, maxLines = 1,
                    modifier = Modifier.semantics { heading() }.graphicsLayer {
                        transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f)
                        if (active) { scaleX = 1.16f; scaleY = 1.16f; translationY = -1.dp.toPx() }
                    },
                )
            }
            Spacer(Modifier.height(8.dp))
        }
        val railState = rails?.rowState(railIndex) ?: androidx.compose.foundation.lazy.rememberLazyListState()
        Box {
        // Web `.tv-media-track`: the rail's scroll viewport reaches left into a gutter (`--tv-track-left-fade`, 88 to 152 px on
        // television, the 16 dp page gutter on a phone) ahead of the content start line. A card at rest sits on that line;
        // scrolled-past cards fade away over the gutter only.
        val trackGutter = if (!isTelevision) 16.dp else if (LocalStageScale.current == 1f) webVw(28f, 2.8f, 54f) else tvTrackGutter()
        // Web `.tv-media-track-scroll` reserves 18px of normal spacing plus 24px for focused-card shadow above its
        // viewport. Move the extra 36px from the outer spacing into LazyRow content padding, keeping the resting card
        // origin fixed while giving the focus lift, scale and shadow the same unclipped headroom.
        // These are css px in web: a tablet draws them at 1 / stage scale dp, as every other fixed web length.
        val cssDp = 1f / LocalStageScale.current
        val tvTrackHeadroom = (42f * cssDp).dp
        val tvHeadroomAdjustment = tvTrackHeadroom - (6f * cssDp).dp
        // Matched 1920x1080 captures put focused artwork 2px below the web reference in both themes; trim the TV
        // track's outer top offset without changing its content headroom or artwork transform.
        val tvOuterTopPadding = ((if (railIndex == 0) 43.2f else 41.2f) * cssDp).dp - tvHeadroomAdjustment - (2f * cssDp).dp
        // Keep the pre-existing 10dp card origin exact: integer-pixel headroom avoids a fractional-density rounding drift.
        val phoneFocusTopHeadroomPx = with(density) { 24.dp.roundToPx() }
        val phoneFocusBottomHeadroomPx = with(density) { 80.dp.roundToPx() }
        val phoneFocusTopHeadroom = with(density) { phoneFocusTopHeadroomPx.toDp() }
        val phoneFocusBottomHeadroom = with(density) { phoneFocusBottomHeadroomPx.toDp() }
        val trackModifier = if (isTelevision) {
            Modifier.fillMaxWidth().extendStart(trackGutter).padding(top = tvOuterTopPadding)
                // Tablet static refs (1280 x 800): the cards sit 6.4 css px higher than the 1080 tuning gives.
                .then(if (LocalStageScale.current != 1f) Modifier.offset(y = -(7.4f * cssDp).dp) else Modifier)
        } else {
            Modifier.fillMaxWidth().layout { measurable, constraints ->
                // Web `.tv-media-track-scroll` adds 24px above and 80px below the card for focus shadows, then uses
                // matching negative margins so the card origin and following-rail position do not move. Give the
                // LazyRow that paint headroom while reporting the original outer height to its parent.
                val top = phoneFocusTopHeadroom.roundToPx()
                val bottom = phoneFocusBottomHeadroom.roundToPx()
                val extra = top + bottom
                val expandedMaxHeight = if (constraints.hasBoundedHeight) {
                    if (constraints.maxHeight > Int.MAX_VALUE - extra) Int.MAX_VALUE else constraints.maxHeight + extra
                } else {
                    constraints.maxHeight
                }
                val placeable = measurable.measure(constraints.copy(maxHeight = expandedMaxHeight))
                val reportedHeight = (placeable.height - extra).coerceAtLeast(constraints.minHeight).coerceAtMost(constraints.maxHeight)
                layout(placeable.width, reportedHeight) {
                    placeable.placeRelative(0, -top)
                }
            }
        }
        PlayarrLazyRow(
            state = railState,
            fade = if (isTelevision) PlayarrFadeKind.Rail else PlayarrFadeKind.PhoneRail,
            startGutter = trackGutter,
            // Phone: web `--tv-track-shadow-end` (48 px) after the last card, so its ring and glow are not cut at the screen edge.
            endInset = if (isTelevision) 0.dp else 48.dp,
            fadeCrossAxisStartInset = if (isTelevision) 0.dp else phoneFocusTopHeadroom,
            fadeCrossAxisEndInset = if (isTelevision) 0.dp else phoneFocusBottomHeadroom,
            modifier = trackModifier,
            contentPadding = if (isTelevision) PaddingValues(start = trackGutter, end = tabletTrackEnd(20.dp), top = tvTrackHeadroom, bottom = (12f * cssDp).dp) else PaddingValues(
                start = 16.dp,
                end = 48.dp,
                top = 10.dp + phoneFocusTopHeadroom,
                bottom = phoneFocusBottomHeadroom,
            ),
            horizontalArrangement = Arrangement.spacedBy(if (isTelevision) 25.dp else 12.dp),
        ) {
            itemsIndexed(rail.works, key = { _, work -> work.id }) { itemIndex, work ->
                val onDeck = rail.onDeckByWork[work.id]
                val episode = onDeck?.episode
                ExperienceLandscapeCard(
                    modifier = (if (rails != null) Modifier.tvRailItem(rails, railIndex, itemIndex) else Modifier)
                        // `.tv-home-card > small { height: 1.3em; margin: 0.16rem 0 calc(-1.3em - 0.16rem) }` hangs below the card box, but the flex row still
                        // lays the card out with it: the rail is taller than the card rect by the small's margin-top plus its line (6.88 px * 1.3).
                        .then(if (!isTelevision && homeView == PlayarrHomeViewPreference.Thumbnail) Modifier.layout { measurable, constraints ->
                            val placeable = measurable.measure(constraints)
                            layout(placeable.width, placeable.height + (webLayoutUnit(0.16f * 16f) + webLayoutUnit(1.3f * 6.88f)).dp.roundToPx()) { placeable.placeRelative(0, 0) }
                        } else Modifier),
                    work = work,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    // Web: Home cards are THE poster card, the Library grid card (owner request 2026-10-10): `--card-w`
                    // 327.2 dp and `--card-w-cover` 191.3 dp at 1920 x 1080.
                    width = when (homeView) {
                        PlayarrHomeViewPreference.Thumbnail -> if (isTelevision) tvPosterCardWidthHere(LocalPlayarrDisplayPreferences.current.artworkSize, cover = false) else phonePosterCardWidth(letterRail = LocalStageScale.current != 1f)
                        PlayarrHomeViewPreference.Cover -> if (isTelevision) tvPosterCardWidthHere(LocalPlayarrDisplayPreferences.current.artworkSize, cover = true) else phonePosterCardWidth(letterRail = LocalStageScale.current != 1f)
                    },
                    homeView = homeView,
                    webPhone = !isTelevision && homeView == PlayarrHomeViewPreference.Thumbnail,
                    webHome = true,
                    strongCaption = !isTelevision && railIndex == 0 && itemIndex == 0 && !markSelected,
                    showUnwatched = true,
                    selected = markSelected && selectedId == work.id,
                    progress = onDeck?.progress ?: progressByWork[work.id],
                    onSelected = { onSelected(work) },
                    onClick = { onClick(work, onDeck) },
                    onContext = { onContext(work) },
                    // Web Home: a frame thumbnail only for an episode (and an artist's track); films keep their backdrop.
                    mediaFileId = episode?.mediaFileId ?: onDeck?.progress?.mediaFileId?.takeIf { work.kind == WorkKind.Artist },
                    stackCount = onDeck?.resumePlan?.takeIf { it.isStacked }?.options?.size ?: 0,
                    webTvStyle = isTelevision,
                    contentLabel = (episode?.title?.takeIf(String::isNotBlank) ?: work.title) + " " + (episode?.let {
                        playarrString(PlayarrString.HomeEpisodeProvider, "title" to work.title, "season" to it.seasonNumber.toString().padStart(2, '0'), "episode" to it.episodeNumber.toString().padStart(2, '0'))
                    } ?: work.playarrKindYearLabel()),
                    displayTitle = episode?.title?.takeIf(String::isNotBlank)
                        ?: episode?.let {
                            playarrString(PlayarrString.HomeEpisodeLabel, "number" to it.episodeNumber)
                        }
                        ?: work.title,
                    displaySubtitle = episode?.let {
                        playarrString(
                            PlayarrString.HomeEpisodeProvider,
                            "title" to work.title,
                            "season" to it.seasonNumber.toString().padStart(2, '0'),
                            "episode" to it.episodeNumber.toString().padStart(2, '0'),
                        )
                    } ?: work.playarrKindYearLabel(),
                )
            }
        }
        }
    }
}

@Composable
internal fun ExperienceLandscapeCard(
    work: Work,
    serverUrl: String,
    accessToken: String?,
    width: Dp,
    selected: Boolean,
    onSelected: () -> Unit,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    progress: WatchProgress? = null,
    onContext: (() -> Unit)? = null,
    homeView: PlayarrHomeViewPreference = PlayarrHomeViewPreference.Thumbnail,
    mediaFileId: String? = null,
    displayTitle: String = work.title,
    displaySubtitle: String? = null,
    showUnwatched: Boolean = false,
    /** More than 1 draws the card as a stack with a "N ways to continue" badge. */
    stackCount: Int = 0,
    /** Web phone card: 8 dp art corners, fixed selected transform and the web's small type. */
    webPhone: Boolean = false,
    /** With [webPhone]: the Home rail variant (title and kind line, lifted 6 px when selected) instead of the library's. */
    webHome: Boolean = false,
    /** Web phone: the first card (default selection) draws its caption in the strong ink (#fff / #000). */
    strongCaption: Boolean = false,
    /** With [webPhone]: the Search result variant (darker art tile, kind and year in capitals). */
    webSearch: Boolean = false,
    /** Television home rails: web `.tv-home-card` motion (lift 6 px, art scale 1.025), radius and type sizes. */
    webTvStyle: Boolean = false,
    /** With [webTvStyle]: the library grid card (`.tv-title-card`: lift 6.6, art scale 1.04, title only) instead of the home card. */
    webTvLibrary: Boolean = false,
    /** Keep the card's focus target for restoration, but hide its focus treatment under the Actions drawer. */
    suppressFocusVisuals: Boolean = false,
    /** Accessibility label of the whole card (web aria-label); null keeps the merged texts. */
    contentLabel: String? = null,
) {
    val resolvedSubtitle = displaySubtitle ?: work.playarrKindYearLabel()
    var focused by remember { mutableStateOf(false) }
    val cardInteractionSource = remember(webPhone) {
        if (webPhone) MutableInteractionSource() else null
    }
    val animatedScale = rememberPlayarrFocusScale(
        focused = focused,
        focusedScale = if (webTvStyle) 1f else FocusMotion.cardFocusScale,
        label = "playarrCardFocus",
    )
    val webPhoneRemoteFocus = webPhone && focused &&
        androidx.compose.ui.platform.LocalInputModeManager.current.inputMode == androidx.compose.ui.input.InputMode.Keyboard
    // Touch input keeps phone cards at rest; keyboard focus applies the web lift and art scale inside the focus target.
    val scale = if (webPhone) 1f else animatedScale
    // Web remote mode (`body[data-input-mode="remote"]`, which is always the case on a TV): no lift, no scale and no
    // selected state; the focused card's art gets a 3 px ring and a deeper shadow, and nothing else changes.
    val phoneDensity = androidx.compose.ui.platform.LocalDensity.current.density
    val visualFocus = focused && !suppressFocusVisuals
    val liftActive = visualFocus
    val artScale by animateFloatAsState(if (visualFocus && (webTvStyle || webPhoneRemoteFocus)) 1.025f else 1f, tween(240), label = "homeArtScale")
    val cardRadius = if (webTvStyle) 12.48.dp else 10.dp
    val stackNear = WebInk.copy(alpha = 0.26f)
    val stackFar = WebInk.copy(alpha = 0.14f)
    Box(
        modifier = modifier
            .width(width)
            // The home card's box ends 29.36 px under its art while the caption hangs out; the rail's row pitch still needs the whole caption.
            .padding(bottom = if (webTvStyle && !webTvLibrary) (if (LocalStageScale.current != 1f) 15.9.dp - (4.57f / LocalStageScale.current).dp else 15.9.dp) else 0.dp)
            .then(
                if (webPhone) {
                    Modifier.graphicsLayer { scaleX = scale; scaleY = scale; translationY = 0f }
                } else {
                    Modifier.scale(scale)
                },
            )
            .onFocusChanged { if (it.isFocused) { focused = true; onSelected() } else focused = false }
            .then(
                if (webPhone) {
                    Modifier.combinedClickable(
                        interactionSource = cardInteractionSource,
                        indication = if (webPhoneRemoteFocus) null else androidx.compose.foundation.LocalIndication.current,
                        onClick = { onSelected(); onClick() },
                        onLongClick = onContext,
                    )
                } else {
                    Modifier.combinedClickable(
                        onClick = { onSelected(); onClick() },
                        onLongClick = onContext,
                    )
                },
            )
            .then(if (contentLabel != null) Modifier.clearAndSetSemantics { contentDescription = contentLabel } else Modifier),
    ) {
    // The lift is applied here, inside the focus target, so focus search keeps the unlifted bounds.
    val webPhoneMotion = when {
        webHome -> PlayarrCardMotions.Home
        webSearch -> PlayarrCardMotions.Search
        else -> PlayarrCardMotions.Library
    }
    Column(Modifier.fillMaxWidth().then(
        when {
            webTvStyle -> Modifier.mediaCardLift(liftActive, if (webTvLibrary) PlayarrCardMotions.Library else PlayarrCardMotions.Home)
            webPhoneRemoteFocus -> Modifier.mediaCardLift(liftActive, webPhoneMotion)
            else -> Modifier
        },
    )) {
        WebShadowedBox(
            shadows = if (webPhone) webCardShadows(selected || visualFocus, webHome, webSearch) else if (webTvStyle) (if (visualFocus) (if (webTvLibrary) webCardFocusShadows else webRemoteFocusShadows) else webCardShadows(false, !webTvLibrary, false)) else emptyList(),
            shape = RoundedCornerShape(if (webPhone) 8.dp else cardRadius),
            focusGlow = (webPhone && (selected || visualFocus)) || (webTvStyle && visualFocus),
            // Web `--card-glow-color`: brand-strong in light, brand-ink in dark (the palette's card glow), on TV as on the phone.
            focusGlowColor = if (webPhone || webTvStyle) PlayarrWebTheme.palette.phoneCardGlow else null,
            modifier = Modifier.fillMaxWidth()
                .aspectRatio(if (homeView == PlayarrHomeViewPreference.Cover) 2f / 3f else 16f / 9f)
                .then(
                    if (stackCount > 1) {
                        // Two sheets peeking out above the card, inside the rail's top padding.
                        Modifier.drawBehind {
                            val radius = androidx.compose.ui.geometry.CornerRadius(10.dp.toPx())
                            listOf(3.dp to stackNear, 6.dp to stackFar).forEachIndexed { index, (rise, layer) ->
                                val inset = (index + 1) * 8.dp.toPx()
                                drawRoundRect(
                                    color = layer,
                                    topLeft = androidx.compose.ui.geometry.Offset(inset, -rise.toPx()),
                                    size = androidx.compose.ui.geometry.Size(size.width - inset * 2, size.height),
                                    cornerRadius = radius,
                                )
                            }
                        }
                    } else {
                        Modifier
                    },
                )
                .scale(artScale),
            innerModifier = Modifier.parityBackground("container", if (webSearch) WebSurfaceStrong else WebSurfaceSoft, radius = if (webPhone) 8f else if (webTvStyle) 12.48f else 10f)
                .then(if (!webPhone && !webTvStyle && (focused || selected)) Modifier.border(1.dp, WebInk.copy(alpha = 0.62f), RoundedCornerShape(10.dp)) else Modifier),
        ) {
            // A loaded thumbnail (opaque) covers the artwork under it, so the artwork is composed only until then.
            var thumbnailLoaded by remember(mediaFileId, homeView) { mutableStateOf(false) }
            if (!thumbnailLoaded) AuthenticatedArtwork(
                work = work,
                placeholderSize = if (webPhone) (if (webHome) 9.28.sp else if (webSearch) 8.96.sp else 10.88.sp) else 12.sp,
                kinds = if (homeView == PlayarrHomeViewPreference.Cover) {
                    listOf(ImageKind.Poster, ImageKind.Backdrop)
                } else {
                    listOf(ImageKind.Backdrop, ImageKind.Poster)
                },
                serverUrl = serverUrl,
                accessToken = accessToken,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().parityBox("image"),
            )
            if (mediaFileId != null && homeView == PlayarrHomeViewPreference.Thumbnail) {
                AuthenticatedMediaThumbnail(
                    mediaFileId = mediaFileId,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentDescription = displayTitle,
                    modifier = Modifier.fillMaxSize(),
                    onLoaded = { thumbnailLoaded = true },
                )
            }
            progress?.takeIf { it.state != WatchState.Unseen }?.let {
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(if (webTvStyle) (if (LocalStageScale.current != 1f) (3f / LocalStageScale.current).dp else 3.08.dp) else 3.dp).parityBackground("image", Color.White.copy(alpha = 0.2f)).semantics { role = Role.Image }) {
                    // Web `.tv-watch-progress` (white 20%) and its `i` fill: `--brand` (#cf3157) in both themes.
                    Box(Modifier.fillMaxWidth(it.fraction).fillMaxHeight().parityBackground("container", Color(0xFFCF3157)))
                }
            }
            if (showUnwatched && stackCount <= 1 && shouldShowPlayarrUnwatchedDot(progress, progressLoaded = true)) {
                PlayarrUnwatchedDot(Modifier.align(Alignment.TopEnd).padding(if (webPhone) 7.dp else if (webTvStyle) 10.5.dp else 8.dp).then(if (webTvStyle && !webPhone) Modifier.offset(x = 1.dp) else Modifier), size = if (webPhone) 9.dp else if (webTvStyle) 13.dp else 12.dp, halo = webPhone)
            }
            if (stackCount > 1) {
                Text(
                    playarrString(PlayarrString.HomeResumeOptions, "count" to stackCount),
                    color = Color.White,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(6.dp)
                        .background(Color.Black.copy(alpha = 0.7f), RoundedCornerShape(50))
                        .padding(horizontal = 8.dp, vertical = 3.dp),
                )
            }
        }
        if (webTvLibrary) {
            // Web `.tv-title-card-copy strong`: 11.904 px / 610, 11.5 px under the art; no subtitle line.
            // A tablet takes the viewport's own clamp: title clamp(8.8, 0.62 vw, 12.48) and the fixed 0.72 rem (11.52 px) gap, in stage units.
            val tabletCard = LocalStageScale.current != 1f
            val titleSize = if (tabletCard) webVw(8.8f, 0.62f, 12.48f).value.sp else 11.904.sp
            Text(displayTitle, color = if (focused || selected) WebInkMax else WebInk, fontSize = titleSize, fontWeight = FontWeight(610), letterSpacing = if (tabletCard) (-0.015f * titleSize.value).sp else (-0.17856).sp, lineHeight = if (tabletCard) titleSize * 1.504f else 17.9.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = if (tabletCard) (11.52f / LocalStageScale.current).dp else 10.5.dp, start = 1.9.dp, bottom = if (tabletCard) 0.dp else 0.4.dp))
        } else if (webTvStyle) {
            // Web `.tv-home-card` copy: strong 11.328 px / 630, small 8.64 px, 9.9 px under the art.
            // Static web refs: strong 11.904 px / 610 with -0.18 px tracking, small 8.832 px / 400 (both `--ink-max` under the focused card).
            // Web's card box ends 29.36 px under the art: the small line hangs out of it, so the link's box is that tall, not the copy's.
            // A tablet takes the viewport's own clamps (title 0.55 rem min 8.8 css px, meta 6.88 css px, 0.72 rem and 0.16 rem gaps), in stage units.
            val tabletHome = LocalStageScale.current != 1f
            val homeScale = LocalStageScale.current
            val homeTitle = if (tabletHome) webVw(8.8f, 0.62f, 12.48f).value else 11.904f
            val homeMeta = if (tabletHome) webVw(6.88f, 0.46f, 8.96f).value else 8.832f
            Column(Modifier.height(if (tabletHome) ((11.52f + homeTitle * homeScale * 1.504f) / homeScale).dp else 29.36.dp).wrapContentHeight(Alignment.Top, unbounded = true)) {
            Text(displayTitle, color = if (focused) WebInkMax else WebInk, fontSize = homeTitle.sp, fontWeight = FontWeight(610), letterSpacing = (if (tabletHome) -0.015f * homeTitle else -0.17856f).sp, lineHeight = (if (tabletHome) homeTitle * 1.504f else 17.856f).sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = if (tabletHome) (11.52f / homeScale).dp else 9.9.dp, start = 1.9.dp))
            Text(resolvedSubtitle, color = if (focused) WebInkMax else WebInkMuted, fontSize = homeMeta.sp, lineHeight = (if (tabletHome) homeMeta * 1.3f else 13.248f).sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = if (tabletHome) (2.56f / homeScale).dp else 2.6.dp, start = 1.9.dp))
            }
        } else if (webPhone && webHome) {
            // Web `.tv-home-card`: the card box ends under the one title line (padding-top --card-copy-gap 0.72rem, 8.8 px / 610 at line-height 1.5, inline padding
            // --card-copy-inset 0.12rem); the `small` (6.88 px, 2.56 px below) hangs out of that box, so the box is that tall and the small line overflows it.
            val copyInset = webLayoutUnit(0.12f * 16f).dp
            Column(Modifier.height(phoneLibraryCopyCss(androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp.toFloat()).dp).wrapContentHeight(Alignment.Top, unbounded = true)) {
                Text(
                    displayTitle, color = if (strongCaption) WebInkMax else WebInk, fontSize = 8.8.sp, lineHeight = 13.2.sp, fontWeight = FontWeight(610),
                    letterSpacing = (-0.132).sp, style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = copyInset, top = webLayoutUnit(0.72f * 16f).dp),
                )
                Text(
                    resolvedSubtitle, color = if (strongCaption) WebInkMax else PlayarrWebTheme.palette.phoneInkMuted, fontSize = 6.88.sp, lineHeight = 10.32.sp,
                    style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = copyInset, top = 2.56.dp),
                )
            }
        } else if (webPhone && webSearch) {
            // Web `.tv-search-result` caption on phones (live dom dump): 8.8 px title at y +11.5, 6.4 px upper-case meta 2 px below.
            Text(
                displayTitle, color = WebInk, fontSize = 8.8.sp, lineHeight = 13.2.sp, fontWeight = FontWeight(610),
                letterSpacing = (-0.132).sp, style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = 1.9.dp, top = 11.5.dp),
            )
            Text(
                resolvedSubtitle.uppercase(LocalPlayarrLanguage.current.locale), color = WebInkMuted, fontSize = 6.4.sp, lineHeight = 8.3.sp, fontWeight = FontWeight(720),
                style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = 1.9.dp, top = 2.dp),
            )
        } else if (webPhone) {
            Text(
                displayTitle, color = if (strongCaption) (if (webIsDark) Color.White else Color.Black) else WebInk, fontSize = 8.8.sp, lineHeight = 13.2.sp, fontWeight = FontWeight(610),
                letterSpacing = (-0.132).sp, style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                // Web library caption: 1 px lower than before (measured against the fresh phone refs); the row gap below gives it back.
                modifier = Modifier.padding(start = webLayoutUnit(0.12f * 16f).dp, top = webLayoutUnit(0.72f * 16f).dp), // --card-copy-inset 0.12rem, --card-copy-gap 0.72rem
            )
        } else {
        Text(displayTitle, color = WebInk, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 7.dp))
        Text(resolvedSubtitle, color = WebInkMuted, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
    }
}

/**
 * Web `.tv-detail-download` / `.tv-detail-play`: a 64 dp pill (min width 142, 156 for the pink primary) with a
 * coloured glyph and a bold label, centred; the focused pill grows 1.06 like web's default-focus Play.
 */
@Composable
internal fun WebDetailPill(
    label: String,
    glyph: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    primary: Boolean = false,
    enabled: Boolean = true,
    /** The ink pill web uses for Start and Resume on series (`.tv-detail-watchlist .tv-detail-play`). */
    ink: Boolean = false,
    /** The accessible name the web gives this control (layout export only). */
    exportLabel: String? = null,
    exportRole: String? = null,
) {
    var focused by remember { mutableStateOf(false) }
    val scale = rememberPlayarrFocusScale(focused = focused, focusedScale = 1.06f, label = "detailPillFocus")
    val pillFill = if (focused) (if (ink || primary) Color(0xFFA52745) else WebInk.copy(alpha = 0.88f)) else if (ink) WebInk else if (primary) WebKicker else WebSurfaceStrong.copy(alpha = 0.72f)
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = CircleShape,
        // Web (#1320): focus shares the hover look: Play goes brand-strong with white text, the other pills ink at 88% with the page colour.
        color = if (focused) (if (ink || primary) Color(0xFFA52745) else WebInk.copy(alpha = 0.88f)) else if (ink) WebInk else if (primary) WebKicker else WebSurfaceStrong.copy(alpha = 0.72f),
        contentColor = if (focused) (if (ink || primary) Color.White else WebBackground) else if (ink) WebBackground else if (primary) Color.White else WebInk,
        modifier = modifier
            // Web clamps these against the viewport width (64 / 156 / 142 dp at 1920): a tablet gets its own css px.
            .height(webVw(44f, 4.2f, 64f))
            .widthIn(min = if (primary) webVw(112f, 8.5f, 156f) else webVw(104f, 7.6f, 142f))
            // Web `.tv-detail-play` / `.tv-detail-download`: 0 14px 38px (Play 18 / 46 at .18) warm-ink shadow; a tablet draws it
            // behind the pill with the platform shadow (focus modifiers below stay on the Surface).
            .then(if (LocalStageScale.current == 1f) Modifier else Modifier.shadow(
                elevation = if (primary) 14.dp else 11.dp, shape = CircleShape, clip = false,
                ambientColor = Color(0xFF382621).copy(alpha = 0.12f), spotColor = Color(0xFF382621).copy(alpha = if (primary) 0.18f else 0.12f),
            ))
            .scale(scale)
            .parityShape(999f)
            // The glyph is decoration: the control is named by its label (or the web aria-label the caller passes).
            .semantics { contentDescription = exportLabel ?: label }
            .webFocusRing(focused, offset = 2.dp)
            .onFocusChanged { focused = it.isFocused }
            // The accessible name is the words alone: the decorative glyph beside them is not read.
            .semantics { contentDescription = exportLabel ?: label },
    ) {
        Row(
            Modifier.padding(horizontal = if (primary) 21.6.dp else 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (primary) 11.1.dp else 8.9.dp, Alignment.CenterHorizontally),
        ) {
            glyph?.let {
                Text(webSymbol(it), color = if (focused && (ink || primary)) Color.White else if (ink) WebBackground else if (primary) Color.White else PlayarrWebTheme.palette.brandInk, fontSize = if (primary) 10.118.sp else 12.806.sp)
            }
            Text(label, fontSize = (if (primary) webVw(8.64f, 0.62f, 12.48f) else webVw(8f, 0.58f, 11.52f)).value.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        }
    }
}

/** Web `WatchStateOverlay` crimson; the app's accent is neutral grey, so it cannot be reused here. */
private val UnwatchedDotColour = Color(0xFFCF3157)

@Composable
private fun PlayarrUnwatchedDot(modifier: Modifier = Modifier, size: Dp = 12.dp, halo: Boolean = false) {
    val label = playarrString(PlayarrString.WatchStateUnwatched)
    Box(
        modifier
            .size(size)
            // Web `.tv-watch-unseen` box-shadow: `0 2px 9px rgba(31,14,20,.45), 0 0 0 1px brand 35%` (phone only for now).
            .then(if (halo) Modifier
                .shadow(4.dp, CircleShape, clip = false, ambientColor = Color(0xFF1F0E14), spotColor = Color(0xFF1F0E14))
                .drawBehind { drawCircle(UnwatchedDotColour.copy(alpha = 0.35f), radius = size.toPx() / 2f + 1.dp.toPx() * 0.5f, style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx())) }
            else Modifier)
            // Television web exports the dot as `img`; the phone (halo) export reads it as an image.
            .parityBackground(if (halo) "image" else "img", UnwatchedDotColour, CircleShape, radius = 999f)
            .border(2.dp, Color.White.copy(alpha = 0.94f), CircleShape)
            .semantics { role = Role.Image; contentDescription = label },
    )
}

@Composable
internal fun LibraryResults(
    works: List<Work>,
    viewMode: LibraryViewMode,
    artworkSize: LibraryArtworkSize,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    selectedId: String,
    progressByWork: Map<String, WatchProgress>,
    progressLoaded: Boolean,
    onSelected: (Work) -> Unit,
    onOpen: (Work) -> Unit,
    onContext: (Work) -> Unit,
    /** Television: the D-pad grid navigator (web title-grid rules) and the state of the grid it drives. */
    grid: TvGrid? = null,
    gridState: androidx.compose.foundation.lazy.grid.LazyGridState = androidx.compose.foundation.lazy.grid.rememberLazyGridState(),
    /** Phone: the letter rail's width, which the grid leaves clear (web `.tv-alphabet`, 52 px since #924). */
    railWidth: Dp = 16.dp,
    /** Hide a focused card's styling behind its TV Actions drawer while preserving focus for dismissal. */
    suppressFocusedCardVisuals: Boolean = false,
) {
    val fixedColumns = playarrLibraryGridColumns(viewMode, artworkSize, isTelevision)
    if (grid != null) {
        grid.gridState = gridState
        grid.count = works.size
        grid.fixedColumns = if (viewMode == LibraryViewMode.List) 1 else fixedColumns?.takeIf { viewMode == LibraryViewMode.Screen || viewMode == LibraryViewMode.Cover }
    }
    val landscapeWidth = when (artworkSize) {
        LibraryArtworkSize.Small -> if (isTelevision) 150.dp else 132.dp
        LibraryArtworkSize.Medium -> if (isTelevision) 190.dp else 164.dp
        LibraryArtworkSize.Large -> if (isTelevision) 250.dp else 206.dp
    }
    // Web phone: first row 20 px under the 38 px header, which starts 2 px under the status bar inset.
    val padding = PaddingValues(start = if (isTelevision) 32.dp else 16.dp, end = if (isTelevision) 82.dp else railWidth, top = if (isTelevision) 18.dp else 60.dp, bottom = 104.dp)
    // Web `.tv-title-grid-content` at 1920: 51.3 px start, 105.7 px end, 162 px first row, 25.92 x 27 gaps.
    // Television: web's first column starts at x 783.4 (measured on the live grid).
    // Web `--library-rail-top` clamp(128, 15 vu, 174) less the 140 dp the header already takes, and the row gap clamp(22, 2.5 vu, 36).
    val tvGridTop = tvLibraryGridTop(webVu(128f, 15f, 174f))
    // Web's rows sit 240.33 px apart at 1080p (213.33 block + 27 gap); the grid rounds whole pixels, so the rows are trimmed below.
    val tvRowGap = webVu(22f, 2.5f, 36f)
    val tvRowPitchPx = if (isTelevision && artworkSize == LibraryArtworkSize.Medium && LocalStageScale.current == 1f) with(LocalDensity.current) { (213.33.dp + tvRowGap).toPx() } else 0f
    val tvRail = if (LocalStageScale.current != 1f) webLibraryRail() else null
    val screenPadding = if (isTelevision) PaddingValues(start = tvRail?.start ?: 52.7.dp /* web's first column paints at x 783 (rounded), not 784 */, end = tvRail?.end ?: 103.3.dp, top = tvGridTop, bottom = 104.dp) else padding
    when (viewMode) {
        LibraryViewMode.Screen -> {
        val phoneViewportDp = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp
        val phoneColumns = fixedColumns ?: phonePosterColumns(artworkSize, phoneViewportDp)
        val phoneGridTopCss = PHONE_LIBRARY_GRID_TOP_CSS
        val phoneCardCss = phoneLibraryCardCss(phonePosterCardWidth().value, phoneViewportDp.toFloat())
        val phoneRowPitchCss = phoneCardCss + PHONE_LIBRARY_ROW_GAP_CSS
        LazyVerticalGrid(
            columns = fixedColumns?.let { GridCells.Fixed(it) } ?: if (isTelevision) GridCells.Adaptive(landscapeWidth) else GridCells.Fixed(phonePosterColumns(artworkSize, androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp)),
            state = gridState,
            // Phone too: web's scroll-edge mask (floor 0.3) dims the grid at both edges over the page background.
            modifier = Modifier.fillMaxSize().playarrEdgeFades(gridState.canScrollBackward, gridState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical, panel = if (isTelevision) null else WebBackground),
            contentPadding = screenPadding,
            horizontalArrangement = Arrangement.spacedBy(if (isTelevision) tvRail?.gap ?: 25.92.dp else 12.dp),
            verticalArrangement = Arrangement.spacedBy(if (isTelevision) tvRowGap else 0.dp),
        ) {
            itemsIndexed(works, key = { _, work -> work.id }) { index, work ->
                val openLabel = playarrString(PlayarrString.LibraryOpenWork, "title" to work.title)
                ExperienceLandscapeCard(
                    work = work,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    width = landscapeWidth,
                    selected = work.id == selectedId,
                    onSelected = { onSelected(work) },
                    onClick = { onOpen(work) },
                    modifier = (if (grid != null) Modifier.tvGridItem(grid, index) else Modifier)
                        // Web's cards are 327.17 px wide at 1080p; the grid hands out whole-pixel cells of 328 and 327, so the poster would be 1 px too tall in every other column.
                        .then(if (tvRowPitchPx > 0f) Modifier.requiredWidth(327.17.dp) else Modifier.fillMaxWidth())
                        .then(if (tvRowPitchPx > 0f) Modifier.layout { measurable, constraints ->
                            // Web's rows sit apart by a fractional device pixel count; Lazy grids round every row to whole pixels, which drifts. Trim a pixel from the rows where the drift crosses one.
                            val placeable = measurable.measure(constraints)
                            val row = index / phoneColumns
                            val pitch = placeable.height + tvRowGap.roundToPx()
                            val cut = pitch - (Math.round((row + 1) * tvRowPitchPx) - Math.round(row * tvRowPitchPx))
                            layout(placeable.width, placeable.height - cut) { placeable.place(0, 0) }
                        } else Modifier)
                        .then(if (!isTelevision && phoneViewportDp < 540) Modifier.layout { measurable, constraints ->
                            // Web phone `.tv-title-card`: the browser snaps each box edge once, from its summed css position. Row r starts at
                            // grid top + r * pitch; the card is phoneCardCss tall and the row's cell runs to the next row's top.
                            val d = density
                            val rowTop = phoneGridTopCss + (index / phoneColumns) * phoneRowPitchCss
                            val top = Math.round(rowTop * d)
                            val cardPx = Math.round((rowTop + phoneCardCss) * d) - top
                            val cellPx = Math.round((rowTop + phoneRowPitchCss) * d) - top
                            val placeable = measurable.measure(constraints.copy(minHeight = cardPx, maxHeight = cardPx))
                            layout(placeable.width, cellPx) { placeable.place(0, 0) }
                        } else Modifier),
                    contentLabel = openLabel, // web: aria-label "Open <title>"
                    progress = progressByWork[work.id],
                    onContext = { onContext(work) },
                    showUnwatched = progressLoaded,
                    webPhone = !isTelevision,
                    strongCaption = !isTelevision && index == 0 && selectedId.isEmpty(),
                    webTvStyle = isTelevision,
                    webTvLibrary = isTelevision,
                    suppressFocusVisuals = suppressFocusedCardVisuals,
                )
            }
        }
        }
        // Web's list is the title grid with one column, so it shares the grid's scroll state and D-pad rules.
        LibraryViewMode.List -> LazyVerticalGrid(
            columns = GridCells.Fixed(1),
            state = gridState,
            modifier = Modifier.fillMaxSize().then(if (isTelevision) Modifier.playarrEdgeFades(gridState.canScrollBackward, gridState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical) else Modifier),
            contentPadding = padding,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            itemsIndexed(works, key = { _, work -> work.id }) { index, work ->
                LibraryListRow(work, serverUrl, accessToken, onSelected, onOpen, onContext, suppressFocusVisuals = suppressFocusedCardVisuals, modifier = if (grid != null) Modifier.tvGridItem(grid, index) else Modifier)
            }
        }
        LibraryViewMode.Cover -> LazyVerticalGrid(
            columns = fixedColumns?.let { GridCells.Fixed(it) } ?: if (isTelevision) GridCells.Adaptive(landscapeWidth * 0.72f) else GridCells.Fixed(phonePosterColumns(artworkSize, androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp)),
            state = gridState,
            modifier = Modifier.fillMaxSize().then(if (isTelevision) Modifier.playarrEdgeFades(gridState.canScrollBackward, gridState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical) else Modifier),
            contentPadding = padding,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(22.dp),
        ) {
            itemsIndexed(works, key = { _, work -> work.id }) { index, work ->
                LibraryCoverCard(work, serverUrl, accessToken, landscapeWidth * 0.72f, work.id == selectedId, onSelected, onOpen, onContext, showUnwatched = progressLoaded && shouldShowPlayarrUnwatchedDot(progressByWork[work.id], true), fillWidth = fixedColumns != null || !isTelevision, suppressFocusVisuals = suppressFocusedCardVisuals, modifier = if (grid != null) Modifier.tvGridItem(grid, index) else Modifier)
            }
        }
        LibraryViewMode.CoverFlow -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            LazyRow(
                modifier = Modifier.fillMaxWidth(),
                contentPadding = PaddingValues(
                    start = if (isTelevision) 120.dp else 32.dp,
                    end = if (isTelevision) 120.dp else 32.dp,
                    bottom = 80.dp,
                ),
                horizontalArrangement = Arrangement.spacedBy(if (isTelevision) 34.dp else 18.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                items(works, key = Work::id) { work ->
                    LibraryCoverCard(work, serverUrl, accessToken, landscapeWidth * 0.84f, work.id == selectedId, onSelected, onOpen, onContext, showUnwatched = progressLoaded && shouldShowPlayarrUnwatchedDot(progressByWork[work.id], true), suppressFocusVisuals = suppressFocusedCardVisuals)
                }
            }
        }
    }
}

@Composable
private fun LibraryListRow(
    work: Work,
    serverUrl: String,
    accessToken: String?,
    onSelected: (Work) -> Unit,
    onOpen: (Work) -> Unit,
    onContext: (Work) -> Unit,
    suppressFocusVisuals: Boolean,
    modifier: Modifier = Modifier,
) {
    var focused by remember { mutableStateOf(false) }
    val visualFocus = focused && !suppressFocusVisuals
    Box(
        modifier.fillMaxWidth()
            .onFocusChanged { focused = it.isFocused; if (it.isFocused) onSelected(work) }
            .combinedClickable(onClick = { onSelected(work); onOpen(work) }, onLongClick = { onContext(work) }),
    ) {
        // Focused media card: the grid's lift and art shadow, no ring and no fill (web `.is-list .tv-title-card:focus-visible`).
        Row(
            modifier = Modifier.fillMaxWidth().mediaCardLift(visualFocus, PlayarrCardMotions.Library)
                .clip(RoundedCornerShape(12.dp)).background(WebSurfaceSoft.copy(alpha = 0.72f)).padding(9.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WebShadowedBox(
                shadows = if (visualFocus) webCardFocusShadows else emptyList(),
                shape = RoundedCornerShape(8.dp),
                focusGlow = visualFocus,
                modifier = Modifier.width(126.dp).aspectRatio(16f / 9f),
            ) {
                AuthenticatedArtwork(work, listOf(ImageKind.Backdrop, ImageKind.Poster), serverUrl, accessToken, ContentScale.Crop, Modifier.fillMaxSize())
            }
            Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
                Text(work.title, color = WebInk, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(work.genres.take(2).joinToString(" · "), color = WebInkMuted, fontSize = 10.sp)
            }
            Text("›", color = WebInkMuted, fontSize = 22.sp)
        }
    }
}

@Composable
private fun LibraryCoverCard(
    work: Work,
    serverUrl: String,
    accessToken: String?,
    width: Dp,
    selected: Boolean,
    onSelected: (Work) -> Unit,
    onOpen: (Work) -> Unit,
    onContext: (Work) -> Unit,
    showUnwatched: Boolean = false,
    fillWidth: Boolean = false,
    suppressFocusVisuals: Boolean = false,
    modifier: Modifier = Modifier,
) {
    var focused by remember { mutableStateOf(false) }
    val visualFocus = focused && !suppressFocusVisuals
    Box(
        modifier.then(if (fillWidth) Modifier.fillMaxWidth() else Modifier.width(width))
            .onFocusChanged { focused = it.isFocused; if (it.isFocused) onSelected(work) }
            .combinedClickable(onClick = { onSelected(work); onOpen(work) }, onLongClick = { onContext(work) }),
    ) {
    // Focused media card: soft shadow plus a draw-only lift on the content inside the focus target, no ring.
    Column(Modifier.fillMaxWidth().mediaCardLift(visualFocus, PlayarrCardMotions.Library)) {
        Box {
            WebShadowedBox(
                shadows = if (visualFocus) webCardFocusShadows else webCardRestShadows,
                shape = RoundedCornerShape(12.dp),
                focusGlow = visualFocus,
                modifier = Modifier.fillMaxWidth().aspectRatio(2f / 3f),
            ) {
                AuthenticatedArtwork(
                    work, listOf(ImageKind.Poster, ImageKind.Backdrop), serverUrl, accessToken, ContentScale.Crop,
                    Modifier.fillMaxSize(),
                )
            }
            if (showUnwatched) PlayarrUnwatchedDot(Modifier.align(Alignment.TopEnd).padding(8.dp))
        }
        Text(work.title, color = WebInk, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp))
    }
    }
}

/**
 * Web phone library grid, from page-layout.css: the grid's first row sits 84 css px down (`padding: 84px ...` of the grid, measured from the page top, status inset
 * included) and the rows are 24 px apart (`gap: 24px var(--card-grid-gap)`). A card is the art (`aspect-ratio: 16 / 9` of the card width `--card-w`) plus the copy
 * (`.tv-title-card-copy`: `padding-top: var(--card-copy-gap)` = 0.72rem, one line of `--card-title-size` = clamp(0.55rem, 0.62vw, 0.78rem) at line-height 1.5), every length a LayoutUnit.
 */
internal const val PHONE_LIBRARY_GRID_TOP_CSS = 84f
internal const val PHONE_LIBRARY_ROW_GAP_CSS = 24f
internal fun phoneLibraryCopyCss(viewportWidthCss: Float): Float =
    webLayoutUnit(0.72f * 16f) + webLayoutUnit(1.5f * webClamp(0.55f * 16f, 0.62f * viewportWidthCss / 100f, 0.78f * 16f))
internal fun phoneLibraryCardCss(cardWidthCss: Float, viewportWidthCss: Float): Float = webLayoutUnit(cardWidthCss * 9f / 16f) + phoneLibraryCopyCss(viewportWidthCss)

/**
 * Web phone poster card width (`--card-w`, #924): the viewport less the 16 dp gutter and the 52 dp letter rail pad, split
 * into as many columns as a 110 dp minimum card and the 12 dp gap allow (1 below 300 dp, 2 from 300, 3 from 540).
 */
@Composable
internal fun phonePosterCardWidth(letterRail: Boolean = true): Dp {
    val viewport = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp
    val columns = phonePosterColumns(LocalPlayarrDisplayPreferences.current.artworkSize, viewport)
    // Web Home rails have no A to Z strip, so only the 16 dp gutters are taken off (173 dp cards at 390 dp, not 155).
    return ((viewport - 16 - (if (letterRail) 52 else 16) - (columns - 1) * 12f) / columns).dp
}

/** Web phone `--card-cols`: 1 below 300 dp, 2 from 300, 3 from 540, shifted by the artwork size (small +1, large -1; never below 1). */
internal fun phonePosterColumns(size: LibraryArtworkSize, viewportDp: Int): Int {
    if (viewportDp < 300) return 1
    val step = when (size) { LibraryArtworkSize.Small -> 1; LibraryArtworkSize.Medium -> 0; LibraryArtworkSize.Large -> -1 }
    return ((if (viewportDp >= 540) 3 else 2) + step).coerceAtLeast(1)
}

@Composable
private fun LibraryFiltersDialog(
    kind: WorkKind,
    viewMode: LibraryViewMode,
    sortMode: String,
    descending: Boolean,
    languageSelection: LanguageSelection,
    languageFacets: LanguageFacets?,
    onLanguageSelection: (LanguageSelection) -> Unit,
    onViewMode: (LibraryViewMode) -> Unit,
    onSortMode: (String) -> Unit,
    onDescending: (Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val availableViewModes = if (kind == WorkKind.Artist) {
        LibraryViewMode.entries
    } else {
        LibraryViewMode.entries.filter { it != LibraryViewMode.CoverFlow }
    }
    PlayarrFiltersSheet(
        captureSurface = "filters",
        title = playarrString(PlayarrString.LibraryFilters),
        kicker = playarrString(PlayarrString.LibraryControls),
        closeLabel = playarrString(PlayarrString.LibraryCloseFilters),
        onClose = onDismiss,
    ) {
        run {
            val filterBody: @Composable () -> Unit = {
                LibraryFilterChoices(
                    playarrString(PlayarrString.LibraryView),
                    availableViewModes,
                    viewMode,
                    onViewMode,
                    icon = { mode, colour -> LibraryViewIcon(mode, colour) },
                    originCss = PHONE_DRAWER_BODY_TOP_CSS,
                ) {
                    playarrString(
                        when (it) {
                            LibraryViewMode.List -> PlayarrString.LibraryViewList
                            LibraryViewMode.Screen -> PlayarrString.LibraryViewScreen
                            LibraryViewMode.Cover -> PlayarrString.LibraryViewCover
                            LibraryViewMode.CoverFlow -> PlayarrString.LibraryViewCoverFlow
                        },
                    )
                }
                LibraryFilterChoices(
                    playarrString(PlayarrString.LibrarySortBy),
                    listOf("title", "recent"),
                    sortMode,
                    onSortMode,
                    originCss = PHONE_DRAWER_BODY_TOP_CSS + 94.22f,
                ) {
                    playarrString(if (it == "title") PlayarrString.LibrarySortTitle else PlayarrString.LibrarySortDateAdded)
                }
                LibraryFilterChoices(
                    playarrString(PlayarrString.LibraryOrder),
                    listOf(false, true),
                    descending,
                    onDescending,
                    originCss = PHONE_DRAWER_BODY_TOP_CSS + 188.44f,
                ) {
                    playarrString(
                        when {
                            sortMode == "title" && !it -> PlayarrString.LibrarySortAscAlpha
                            sortMode == "title" -> PlayarrString.LibrarySortDescAlpha
                            !it -> PlayarrString.LibrarySortAscDate
                            else -> PlayarrString.LibrarySortDescDate
                        },
                    )
                }
                LibraryLanguageChoices(
                    playarrString(PlayarrString.LibraryAudioLanguage),
                    languageFacets?.audio.orEmpty(),
                    languageSelection.audio,
                ) { onLanguageSelection(languageSelection.toggleAudio(it)) }
                LibraryLanguageChoices(
                    playarrString(PlayarrString.LibrarySubtitleLanguage),
                    languageFacets?.subtitle.orEmpty(),
                    languageSelection.subtitle,
                ) { onLanguageSelection(languageSelection.toggleSubtitle(it)) }
                if (!languageSelection.isEmpty) {
                    PlayarrChoice(playarrString(PlayarrString.LibraryClearLanguages), false) { onLanguageSelection(LanguageSelection()) }
                }
            }
            if (playarrTvDrawer()) {
                Column(verticalArrangement = if (playarrTvDrawer() && !LocalTabletDrawerCssPx.current) io.playarr.shared.designsystem.page.FractionalSpacedVertical(29.63.dp) else Arrangement.spacedBy(if (LocalTabletDrawerCssPx.current) webVu(22f, 2.8f, 34f) else 30.dp)) {
                    filterBody()
                }
            } else {
                // Web phone `.drawer-body`: sections 70.56 px tall (10.56 label, 12 gap, 48 choices) every 94.22 px (gap 2.8 vu = 23.66),
                // the first at css y 95.02 (20 padding, 47.36 header, 23.66 gap, 4 body padding).
                WebCssLayout(PHONE_DRAWER_BODY_TOP_CSS, listOf(0f, 94.22f, 188.44f), listOf(70.56f, 70.56f, 70.56f), 23.66f) { filterBody() }
            }
        }
    }
}

/** Multi-select language chips: toggle any number, counts come from the server facets. */
@Composable
private fun LibraryLanguageChoices(
    title: String,
    facets: List<LanguageFacetEntry>,
    selected: Set<String>,
    onToggle: (String) -> Unit,
) {
    val entries = facets + selected.filter { code -> facets.none { it.code == code } }
        .map { LanguageFacetEntry(code = it, count = -1) }
    val tv = playarrTvDrawer()
    if (!tv) {
        PhoneLanguageMultiSelect(title, entries, selected, onToggle)
        return
    }
    TvLanguageMultiSelect(title, libraryLanguageEntries(facets, selected), selected, onToggle)
}

internal fun libraryLanguageEntries(facets: List<LanguageFacetEntry>, selected: Set<String>): List<LanguageFacetEntry> =
    (facets + selected.filter { code -> facets.none { it.code == code } }
        .map { LanguageFacetEntry(code = it, count = -1) })
        .sortedWith(compareByDescending<LanguageFacetEntry> { it.code in selected }.thenByDescending { it.count }.thenBy { it.code })

/** Web TV `.ui-multiselect`: a closed field which expands to a vertical, D-pad navigable option list. */
@Composable
private fun TvLanguageMultiSelect(title: String, entries: List<LanguageFacetEntry>, selected: Set<String>, onToggle: (String) -> Unit) {
    val locale = LocalPlayarrLanguage.current.locale
    val triggerFocus = remember { FocusRequester() }
    var open by remember { mutableStateOf(false) }
    var focusedLanguageCode by remember { mutableStateOf<String?>(null) }
    val any = playarrString(PlayarrString.LibraryAnyLanguage)
    val orderedEntries = entries
    val optionFocus = remember(orderedEntries.map { it.code }) {
        orderedEntries.associate { it.code to FocusRequester() }
    }
    val triggerInteractions = remember { MutableInteractionSource() }
    val triggerFocused by triggerInteractions.collectIsFocusedAsState()
    val summary = orderedEntries.filter { it.code in selected }
        .joinToString(", ") { languageDisplayName(it.code, locale, it.name) }
        .ifEmpty { any }

    LaunchedEffect(open, focusedLanguageCode, orderedEntries) {
        if (open) {
            val code = focusedLanguageCode ?: orderedEntries.firstOrNull()?.code
            val requester = code?.let(optionFocus::get)
            if (requester != null) {
                withFrameNanos { }
                runCatching { requester.requestFocus() }
            }
        }
    }
    BackHandler(enabled = open) {
        open = false
        focusedLanguageCode = null
        runCatching { triggerFocus.requestFocus() }
    }
    val summarySize = if (LocalTabletDrawerCssPx.current) webVw(8.96f, 0.62f, 11.84f).value else 11.84f
    Column(verticalArrangement = Arrangement.spacedBy(if (LocalTabletDrawerCssPx.current) 12.dp else 12.dp)) {
        PlayarrTvDrawerHeading(title)
        Column(
            // The app has no group semantics for this container: it is exported as the painted container it is, not as web's role=group.
            Modifier.fillMaxWidth().parityShape(12f).parityBackground("container", WebSurfaceSoft.copy(alpha = 0.64f), RoundedCornerShape(12.dp), radius = 12f)
                .border(1.dp, io.playarr.shared.designsystem.theme.PlayarrWebTheme.palette.pillBorder, RoundedCornerShape(12.dp)).padding(7.4.dp),
        ) {
            Row(
                Modifier.fillMaxWidth().height(44.dp).parityShape(10f).clip(RoundedCornerShape(10.dp))
                    .focusRequester(triggerFocus).semantics { contentDescription = summary }.clickable(interactionSource = triggerInteractions, indication = null) {
                        if (!open) focusedLanguageCode = orderedEntries.firstOrNull()?.code
                        open = !open
                    }.webFocusRing(triggerFocused, radius = 10.dp, offset = 2.dp).padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.2.dp),
            ) {
                Text(summary, color = WebInk, fontSize = summarySize.sp, lineHeight = (summarySize * 1.5f).sp, fontWeight = FontWeight(680), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Text(webSymbol(if (open) "⌃" else "⌄"), color = WebInkMuted, fontSize = summarySize.sp, lineHeight = (summarySize * 1.5f).sp, fontWeight = FontWeight(680))
            }
            if (open) {
                Spacer(Modifier.height(6.dp))
                if (orderedEntries.isEmpty()) {
                    Text(playarrString(PlayarrString.LibraryNoLanguages), color = WebInkMuted, fontSize = 10.56.sp, modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp))
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxWidth().heightIn(max = 260.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        items(orderedEntries, key = { it.code }) { entry ->
                            val name = languageDisplayName(entry.code, locale, entry.name)
                            val label = if (entry.count >= 0) "$name · ${entry.count}" else name
                            val active = entry.code in selected
                            var focused by remember(entry.code) { mutableStateOf(false) }
                            Row(
                                Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                                    .focusRequester(optionFocus.getValue(entry.code))
                                    .onFocusChanged {
                                        focused = it.isFocused
                                        if (it.isFocused) focusedLanguageCode = entry.code
                                    }
                                    .webFocusRing(focused, radius = 8.dp, offset = 2.dp)
                                    .clickable {
                                        focusedLanguageCode = entry.code
                                        onToggle(entry.code)
                                    }
                                    .padding(horizontal = 12.dp, vertical = 9.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Text(if (active) "☑" else "□", color = if (active) WebAccent else WebInkMuted, fontSize = 13.sp)
                                Text(label, color = WebInk, fontSize = 10.56.sp, lineHeight = 15.84.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Web phone `.ui-multiselect`: a 59 px field whose trigger reads "Any language" or the picked names; it opens the inline checkbox list. */
@Composable
private fun PhoneLanguageMultiSelect(title: String, entries: List<LanguageFacetEntry>, selected: Set<String>, onToggle: (String) -> Unit) {
    val locale = LocalPlayarrLanguage.current.locale
    var open by remember { mutableStateOf(false) }
    val triggerFocus = remember { FocusRequester() }
    BackHandler(enabled = open) {
        open = false
        triggerFocus.requestFocus()
    }
    val chevronRotation by animateFloatAsState(if (open) 180f else 0f, tween(180), label = "language filter chevron")
    val entriesByCode = entries.associateBy(LanguageFacetEntry::code)
    val chosen = selected.mapNotNull(entriesByCode::get)
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        LibraryFilterLabel(title)
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            // The web box adds its 1 px border to the padding (6.4 + 1 px), where Compose draws the border inside.
            Column(
                Modifier.fillMaxWidth().parityShape(12f).background(WebSurfaceSoft.copy(alpha = 0.64f), RoundedCornerShape(12.dp))
                    .border(1.dp, io.playarr.shared.designsystem.theme.PlayarrWebTheme.palette.pillBorder, RoundedCornerShape(12.dp)).padding(7.4.dp),
            ) {
                FlowRow(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.4.dp),
                    verticalArrangement = Arrangement.spacedBy(6.4.dp),
                ) {
                    chosen.forEach { entry ->
                        val name = languageDisplayName(entry.code, locale, entry.name)
                        val removalDescription = playarrString(PlayarrString.LibraryRemoveLanguage, "name" to name)
                        Row(
                            Modifier.defaultMinSize(minWidth = 44.dp).clip(RoundedCornerShape(10.dp)).background(WebInk)
                                .border(1.dp, io.playarr.shared.designsystem.theme.PlayarrWebTheme.palette.pillBorder, RoundedCornerShape(10.dp))
                                .clickable(role = Role.Button) {
                                    onToggle(entry.code)
                                    triggerFocus.requestFocus()
                                }
                                .semantics { contentDescription = removalDescription }
                                .heightIn(min = 44.dp).padding(horizontal = 12.dp, vertical = 4.8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(7.2.dp),
                        ) {
                            Text(name, color = WebBackground, fontSize = 8.96.sp, lineHeight = 13.44.sp, fontWeight = FontWeight(680), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("×", color = WebBackground, fontSize = 8.96.sp, lineHeight = 13.44.sp, fontWeight = FontWeight(680))
                        }
                    }
                    Row(
                        Modifier.defaultMinSize(minWidth = 128.dp).weight(1f).focusRequester(triggerFocus).clip(RoundedCornerShape(10.dp))
                            .parityShape(10f)
                            .clickable(role = Role.Button) { open = !open }.heightIn(min = 44.dp).padding(horizontal = 12.dp, vertical = 4.8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(7.2.dp),
                    ) {
                        Text(
                            if (chosen.isEmpty()) playarrString(PlayarrString.LibraryAnyLanguage) else playarrString(PlayarrString.LibraryAddLanguage),
                            color = WebInk,
                            fontSize = 8.96.sp,
                            lineHeight = 13.44.sp,
                            fontWeight = FontWeight(680),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text("\u2304", color = WebInkMuted, fontSize = 8.96.sp, lineHeight = 13.44.sp, fontWeight = FontWeight(680), modifier = Modifier.graphicsLayer { rotationZ = chevronRotation })
                    }
                }
            }
            if (open) {
                if (entries.isEmpty()) {
                    Text(playarrString(PlayarrString.LibraryNoLanguages), Modifier.padding(horizontal = 8.dp, vertical = 6.dp), color = WebInkMuted, fontSize = 8.96.sp)
                } else {
                    Column(
                        Modifier.fillMaxWidth().heightIn(max = webMultiSelectMaxHeight(androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp * LocalStageScale.current, LocalStageScale.current)).clip(RoundedCornerShape(12.dp))
                            .background(WebSurfaceStrong).border(1.dp, io.playarr.shared.designsystem.theme.PlayarrWebTheme.palette.pillBorder, RoundedCornerShape(12.dp))
                            .verticalScroll(rememberScrollState()).padding(4.8.dp),
                        verticalArrangement = Arrangement.spacedBy(0.dp),
                    ) {
                        entries.forEach { entry ->
                            val name = languageDisplayName(entry.code, locale, entry.name)
                            val active = entry.code in selected
                            Row(
                                Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(8.dp))
                                    .toggleable(value = active, role = Role.Checkbox) { onToggle(entry.code) }
                                    .padding(horizontal = 9.6.dp, vertical = 6.4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(11.2.dp),
                            ) {
                                Box(
                                    Modifier.size(22.dp).border(2.dp, WebInk, RoundedCornerShape(5.dp))
                                        .background(if (active) WebInk else Color.Transparent, RoundedCornerShape(5.dp)),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    if (active) Text("✓", color = WebBackground, fontSize = 9.sp, lineHeight = 12.sp)
                                }
                                Text(name, Modifier.weight(1f), color = WebInk, fontSize = 8.96.sp, lineHeight = 13.44.sp, fontWeight = FontWeight(if (active) 720 else 400), maxLines = 1, overflow = TextOverflow.Ellipsis)
                                if (entry.count >= 0) Text(entry.count.toString(), color = WebInkMuted, fontSize = 8.96.sp, lineHeight = 13.44.sp)
                            }
                        }
                    }
                }
            }
        }
    }
}

/** CSS `text-transform: capitalize`, which the web sets on every filter choice: the first letter of each word, the rest unchanged. */
internal fun cssCapitalize(text: String, locale: java.util.Locale): String =
    text.split(' ').joinToString(" ") { word -> word.replaceFirstChar { it.titlecase(locale) } }

@Composable
private fun <T> LibraryFilterChoices(
    title: String,
    values: List<T>,
    selected: T,
    onSelected: (T) -> Unit,
    icon: (@Composable (T, Color) -> Unit)? = null,
    originCss: Float? = null,
    label: @Composable (T) -> String,
) {
    val language = LocalPlayarrLanguage.current
    if (playarrTvDrawer()) {
        // Web drawer segmented control: the segments share the row equally.
        Column(verticalArrangement = Arrangement.spacedBy(if (LocalTabletDrawerCssPx.current) 12.dp else 12.dp)) {
            PlayarrTvDrawerHeading(title)
            Row(horizontalArrangement = Arrangement.spacedBy(if (LocalTabletDrawerCssPx.current) 6.dp else 8.dp)) {
                values.forEach { value -> PlayarrChoice(cssCapitalize(label(value), language.locale), value == selected, Modifier.weight(1f), icon = icon?.let { draw -> { colour -> draw(value, colour) } }) { onSelected(value) } }
            }
        }
        return
    }
    // Web phone drawer: the same equal-width segments as the television one. A section 70.56 px tall: 10.56 label, 12 gap, 48 choices.
    if (originCss != null) {
        WebCssLayout(originCss, listOf(0f, 22.56f), listOf(10.56f, 48f), 12f) {
            LibraryFilterLabel(title)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                values.forEach { value ->
                    PlayarrChoice(cssCapitalize(label(value), language.locale), value == selected, Modifier.weight(1f).fillMaxHeight(), icon = icon?.let { draw -> { colour -> draw(value, colour) } }) { onSelected(value) }
                }
            }
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        LibraryFilterLabel(title)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            values.forEach { value ->
                PlayarrChoice(cssCapitalize(label(value), language.locale), value == selected, Modifier.weight(1f), icon = icon?.let { draw -> { colour -> draw(value, colour) } }) { onSelected(value) }
            }
        }
    }
}

/** Web phone drawer section label (`h3`): 7.04 px / 720, 0.07em, uppercase, muted. */
@Composable
private fun LibraryFilterLabel(title: String) {
    Text(title.uppercase(LocalPlayarrLanguage.current.locale), color = WebInkMuted, fontSize = 7.04.sp, lineHeight = 10.56.sp, fontWeight = FontWeight(720), letterSpacing = 0.4928.sp, modifier = Modifier.semantics { heading() })
}

/** Web `.tv-view-icon`: outlined TV list bars, 20 x 3 screen blocks, and the existing tall cover blocks. */
@Composable
private fun LibraryViewIcon(mode: LibraryViewMode, colour: Color) {
    val tv = playarrTvDrawer()
    val (count, w, h) = when (mode) {
        LibraryViewMode.List -> Triple(3, 20f, if (tv) 3f else 2f)
        LibraryViewMode.Screen -> if (tv) Triple(3, 5.46f, 13.13f) else Triple(3, 5.5f, 3.9f)
        else -> Triple(3, 4f, 13f)
    }
    val list = mode == LibraryViewMode.List
    // Web `.tv-view-icon i { border: 1px solid currentColor }`: every bar is an outlined box with no fill, and the browser floors a border to whole device px.
    val borderWidth = with(LocalDensity.current) { if (tv) 1.dp else kotlin.math.floor(density).coerceAtLeast(1f).toDp() }
    val bar = Modifier.size(w.dp, h.dp).let {
        it.parityBackground("container", Color.Transparent, RoundedCornerShape(1.dp), radius = 1f, drawsBorder = true).border(borderWidth, colour, RoundedCornerShape(1.dp))
    }
    if (list) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { repeat(count) { Box(bar) } }
    else Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) { repeat(count) { Box(bar) } }
}

@Composable
private fun ExperienceLibraryScreen(
    kind: WorkKind,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    navController: NavHostController,
    viewModel: PlayarrExperienceViewModel,
    savedState: androidx.lifecycle.SavedStateHandle,
) {
    val rawView by savedState.getStateFlow<String?>(LibraryUrlState.VIEW, null).collectAsState()
    val rawSize by savedState.getStateFlow<String?>(LibraryUrlState.SIZE, null).collectAsState()
    val rawSort by savedState.getStateFlow<String?>(LibraryUrlState.SORT, null).collectAsState()
    val rawOrder by savedState.getStateFlow<String?>(LibraryUrlState.ORDER, null).collectAsState()
    val library = LibraryUrlState.of(rawView, rawSize, rawSort, rawOrder, allowCoverFlow = kind == WorkKind.Artist)
    val updateLibrary: (LibraryUrlState) -> Unit = { next ->
        savedState[LibraryUrlState.VIEW] = next.view.wire
        savedState[LibraryUrlState.SIZE] = next.size.wire
        savedState[LibraryUrlState.SORT] = next.sort.wire
        savedState[LibraryUrlState.ORDER] = if (next.descending) "desc" else "asc"
    }
    val states by viewModel.libraries.collectAsState()
    val captureToken = parityCaptureGenerationToken()
    val libraryLoadsComplete by if (captureToken != null) {
        viewModel.libraryLoadsComplete.collectAsState()
    } else {
        remember { mutableStateOf<Map<WorkKind, Boolean>>(emptyMap()) }
    }
    val languageSelections by viewModel.languageSelections.collectAsState()
    val languageMatches by viewModel.languageMatches.collectAsState()
    val languageFacets by viewModel.languageFacets.collectAsState()
    val languageSelection = languageSelections[kind] ?: LanguageSelection()
    val matchingIds = if (languageSelection.isEmpty) null else languageMatches[kind]
    val progress by viewModel.progress.collectAsState()
    val progressLoaded by viewModel.progressLoaded.collectAsState()
    val progressByWork = remember(progress) { indexPlayarrProgressByWork(progress) }
    val language = LocalPlayarrLanguage.current
    val plural = kind.playarrPluralLabel()
    val collection = kind.playarrCollectionNoun()
    val libraryTotal = viewModel.libraryTotals.collectAsState().value[kind]
    LaunchedEffect(kind) { viewModel.loadLibrary(kind) }
    val captureScreen = when (kind) {
        WorkKind.Movie -> "movies"
        WorkKind.Series -> "series"
        WorkKind.Artist -> "music"
        else -> null
    }
    LaunchedEffect(captureScreen, states[kind], libraryLoadsComplete[kind]) {
        if (captureToken == null) return@LaunchedEffect
        if (captureScreen == null) return@LaunchedEffect
        if (libraryLoadsComplete[kind] != true) {
            PlayarrCaptureReadiness.dataLoading(captureToken, captureScreen)
            return@LaunchedEffect
        }
        val ready = states[kind] as? ExperienceLoad.Ready ?: run {
            PlayarrCaptureReadiness.dataLoading(captureToken, captureScreen)
            return@LaunchedEffect
        }
        PlayarrCaptureReadiness.dataReady(captureToken, captureScreen, ready.value.size)
    }
    LaunchedEffect(Unit) { viewModel.ensureProgressLoaded() }
    LiveRefreshEffect(
        viewModel.liveBus,
        LIBRARY_LIVE_INTEREST,
        { viewModel.libraryFetchStartedMs(kind) },
    ) { viewModel.refreshLibrary(kind) }
    when (val state = states[kind] ?: ExperienceLoad.Loading) {
        ExperienceLoad.Loading -> PlayarrPageLayout(
            pageId = PlayarrPageId.Library,
            header = playarrPageHeader(title = plural, backLabel = playarrString(PlayarrString.CommonBackToHome), onBack = { navController.openExperienceTopLevel("home") }),
            // Television: skeletons with the final geometry (owner rule), never a centred "Loading" screen.
            state = if (isTelevision) null else PlayarrPageState.Loading(playarrString(PlayarrString.LibraryLoading, "label" to plural)),
            body = if (isTelevision) PlayarrPageBody.Bleed else PlayarrPageBody.Panel,
        ) { if (isTelevision) TvLibrarySkeleton(playarrString(PlayarrString.LibraryLoading, "label" to plural)) }
        is ExperienceLoad.Failed -> PlayarrPageLayout(
            pageId = PlayarrPageId.Library,
            header = playarrPageHeader(title = plural, backLabel = playarrString(PlayarrString.CommonBackToHome), onBack = { navController.openExperienceTopLevel("home") }),
            state = playarrErrorState(state.message) { viewModel.loadLibrary(kind) },
        ) {}
        is ExperienceLoad.Ready -> {
            if (state.value.isEmpty()) {
                PlayarrPageLayout(
                    pageId = PlayarrPageId.Library,
                    header = playarrPageHeader(title = plural, backLabel = playarrString(PlayarrString.CommonBackToHome), onBack = { navController.openExperienceTopLevel("home") }),
                    state = PlayarrPageState.Empty(
                        PlayarrEmptySpec(
                            playarrString(PlayarrString.LibraryEmptyTitle, "plural" to plural.lowercase(language.locale)),
                            playarrString(PlayarrString.LibraryEmptyDescription, "collection" to collection),
                        ),
                    ),
                ) { Box(Modifier.fillMaxSize().parityCaptureLayout(captureToken, captureScreen)) }
                return
            }
            // Saved, so coming back from a title restores the card that last had focus.
            var savedSelectedId by rememberSaveable(kind) { mutableStateOf<String?>(null) }
            var contextWork by remember { mutableStateOf<Work?>(null) }
            var activeLetter by remember(kind) { mutableStateOf("#") }
            val libraryScope = rememberCoroutineScope()
            val tvGrid = remember(kind) { TvGrid(libraryScope) }
            val gridState = androidx.compose.foundation.lazy.grid.rememberLazyGridState()
            val letterFocus = remember { FocusRequester() }
            tvGrid.onLeftEdge = { false } // geometric, as web (see Home)
            tvGrid.onRightEdge = { runCatching { letterFocus.requestFocus() }.getOrDefault(false) }
            var filtersOpen by remember { mutableStateOf(false) }
            LaunchedEffect(filtersOpen, contextWork) {
                parityLog("panel=${if (filtersOpen) "filters" else ""}")
            }
            val viewMode = library.view
            // Web: one artwork size for every poster and thumbnail, set in Settings > Appearance (not per library).
            val artworkSize = LocalPlayarrDisplayPreferences.current.artworkSize
            val sortMode = if (library.sort == LibrarySort.DateAdded) "recent" else "title"
            val descending = library.descending
            val filteredWorks = remember(state.value, activeLetter, sortMode, descending, matchingIds) {
                val matching = state.value.filter { work ->
                    (matchingIds == null || work.id in matchingIds) &&
                        (activeLetter == "#" || work.sortTitle.startsWith(activeLetter, ignoreCase = true))
                }
                val sorted = if (sortMode == "recent") matching.sortedBy(Work::addedAt) else matching.sortedWith(compareBy(PlayarrTitleOrder) { it.sortTitle.ifBlank { it.title } })
                if (descending) sorted.reversed() else sorted
            }
            // With nothing saved, the first card in the displayed order (web), not the first title the server sent.
            val selectedId = savedSelectedId?.takeIf { id -> state.value.any { it.id == id } }
                ?: filteredWorks.firstOrNull()?.id ?: state.value.first().id
            val selected = filteredWorks.firstOrNull { it.id == selectedId } ?: filteredWorks.firstOrNull() ?: state.value.first()
            PlayarrPageLayout(
                pageId = PlayarrPageId.Library,
                header = playarrPageHeader(title = plural, backLabel = playarrString(PlayarrString.CommonBackToHome), onBack = { navController.openExperienceTopLevel("home") }, largeTitle = true, countLine = true,
                // Web hides the header subtitle on phones (#1299).
                subtitle = if (!isTelevision) null else playarrString(
                    PlayarrString.LibraryCollectionCount,
                    "count" to java.text.NumberFormat.getIntegerInstance(language.locale).format(libraryTotal ?: state.value.size.toLong()),
                    "collection" to collection,
                ).uppercase(language.locale), filters = PlayarrFilterAction(
                    label = playarrString(PlayarrString.LibraryFilters),
                    active = filtersOpen,
                    badge = languageSelection.audio.size + languageSelection.subtitle.size,
                    onClick = { filtersOpen = true },
                    onLeft = if (isTelevision) {
                        {
                            if (filteredWorks.isNotEmpty()) {
                                val selectedIndex = filteredWorks.indexOfFirst { it.id == selectedId }.coerceAtLeast(0)
                                libraryScope.launch { tvGrid.focus(0, selectedIndex) }
                            }
                        }
                    } else {
                        null
                    },
                )),
                body = PlayarrPageBody.Bleed,
            ) {
            Box(modifier = Modifier.fillMaxSize().background(WebSurface).parityCaptureLayout(captureToken, captureScreen)) {
        HeroBackdropStack {
                if (!isTelevision) {
                    PhoneKeyArt(selected, serverUrl, accessToken, Modifier.fillMaxSize())
                    PhoneStageWash(Modifier.fillMaxSize())
                    Box(Modifier.fillMaxSize().parityBox("container").background(phonePanelBrush()))
                } else {
                AuthenticatedArtwork(
                    work = selected,
                    kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.heroBackdrop(isTelevision, 0.52f, 0.43f),
                    heroStyle = true,
                )
                Box(Modifier.fillMaxSize().heroScrim(isTelevision))
                }
        }
                if (isTelevision) {
                    Box(Modifier.fillMaxWidth(0.35f).fillMaxHeight().padding(start = playarrPageMetrics(true).start, top = tvHeroTop(), end = 26.dp), contentAlignment = Alignment.TopStart) {
                        val runtimes by viewModel.runtimes.collectAsState()
                        LaunchedEffect(selected.id) {
                            if (selected.kind == WorkKind.Movie) { kotlinx.coroutines.delay(250); viewModel.loadRuntime(selected.id) }
                        }
                        FeatureCopy(selected, true, FeatureCopyStyle.Library, runtimes[selected.id])
                    }
                }
                Column(
                    modifier = Modifier
                        .then(if (isTelevision) Modifier.width(1190.4.dp).fillMaxHeight().align(Alignment.CenterEnd).parityBox("container") else Modifier.fillMaxSize())
                        .then(if (isTelevision) Modifier.background(webRailSurfaceBrush()) else Modifier)
                        .windowInsetsPadding(if (isTelevision) WindowInsets(0) else webPhoneBodyInsets())
                        .padding(top = if (isTelevision) 76.dp else 0.dp),
                ) {
                    Spacer(Modifier.height(if (isTelevision) 64.dp else 0.dp))
if (filteredWorks.isEmpty() && matchingIds != null) {
                        Text(
                            playarrString(PlayarrString.LibraryNoMatches),
                            color = WebInkMuted,
                            fontSize = 14.sp,
                            modifier = Modifier.padding(24.dp),
                        )
                    } else {
                    LibraryResults(
                        works = filteredWorks,
                        viewMode = viewMode,
                        artworkSize = artworkSize,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        isTelevision = isTelevision,
                        // Web phone: nothing is selected on load; the focus ring sits on the active letter of the index until a card is touched.
                        selectedId = if (!isTelevision && savedSelectedId == null) "" else selectedId,
                        progressByWork = progressByWork,
                        progressLoaded = progressLoaded,
                        onSelected = { savedSelectedId = it.id },
                        onOpen = { navController.navigate("experience-detail/${it.id}") },
                        onContext = { contextWork = it },
                        grid = if (isTelevision) tvGrid else null,
                        gridState = gridState,
                        railWidth = if (sortMode == "title") 52.dp else 16.dp,
                        suppressFocusedCardVisuals = isTelevision && contextWork != null,
                    )
                    if (isTelevision) {
                        // Web default focus: the selected card, else the first.
                        TvDefaultFocusEffect(kind, takeFirst = true) {
                            tvGrid.focus(0, filteredWorks.indexOfFirst { it.id == selectedId }.coerceAtLeast(0))
                        }
                    }
                    }
                }
                if (!isTelevision && sortMode == "title") {
                    // Web phone `.tv-directory .tv-alphabet`: a fixed 52 dp index strip on the right edge from 88 dp down, 27 buttons
                    // of 44 x 25 dp, 4 dp from the edge (WCAG 2.5.5 since #924); 8.96 px / 700 letters, the active one on an ink disc.
                    val shownLetter = if (activeLetter == "#") selected.sortTitle.firstOrNull()?.uppercaseChar()?.takeIf { it in 'A'..'Z' }?.toString() ?: "#" else activeLetter
                    Column(
                        modifier = Modifier.align(Alignment.TopEnd)
                            // Landscape: keep the strip clear of a side cutout or a side navigation bar.
                            .windowInsetsPadding(if (parityNoInsets) WindowInsets(0) else WindowInsets.safeDrawing.only(WindowInsetsSides.End))
                            .padding(top = 88.8.dp)
                            .width(52.dp).height(675.dp).padding(start = 4.dp, end = 4.dp),
                    ) {
                        (listOf("#") + ('A'..'Z').map(Char::toString)).forEach { letter ->
                            val active = shownLetter == letter
                            Box(
                                Modifier.height(25.dp).fillMaxWidth().clickable { activeLetter = letter },
                                contentAlignment = Alignment.Center,
                            ) {
                                if (active) Box(Modifier.size(22.dp).parityShape(999f).then(if (savedSelectedId == null) Modifier.drawBehind {
                                    // Web's letter ring is crimson, 2 css px, 1.5 px off the disc, and is drawn in touch mode too (programmatic focus).
                                    val grow = 1.5.dp.toPx() + 1.dp.toPx()
                                    drawCircle(UnwatchedDotColour, radius = size.minDimension / 2f + grow, style = androidx.compose.ui.graphics.drawscope.Stroke(2.dp.toPx()))
                                } else Modifier).clip(CircleShape).parityBackground("container", WebInk.copy(alpha = 0.78f), CircleShape))
                                Text(letter, color = if (active) WebBackground else PlayarrWebTheme.palette.phoneInkMuted, fontSize = 8.96.sp, lineHeight = 9.sp, style = WebTextStyle.copy(fontWeight = FontWeight(700)))
                            }
                        }
                    }
                }
                if (isTelevision && sortMode == "title") {
                    // Web `.tv-alphabet`: 56 dp wide from y 270 to the bottom (8 dp top, 64.8 dp bottom padding), 27 buttons of
                    // 44 x 44 (WCAG 2.5.5 targets) in a column that scrolls; the 24 dp circle marks the active letter.
                    // Tablet (stage-scaled canvas): the web tablet keeps 44 css px buttons from y 222 and 14.5 px from the edge, unscaled.
                    val alphaTablet = LocalStageScale.current != 1f
                    val alphaCss = if (alphaTablet) 1f / LocalStageScale.current else 1f
                    Column(
                        modifier = Modifier.align(Alignment.TopEnd)
                            .padding(top = if (alphaTablet) 222.dp * alphaCss else 278.dp, end = if (alphaTablet) 14.5.dp * alphaCss else 18.5.dp)
                            .width(44.dp * alphaCss).fillMaxHeight()
                            .verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        (listOf("#") + ('A'..'Z').map(Char::toString)).forEach { letter ->
                            // Web marks the letter of the first card in the top visible row while no letter filter is applied.
                            val shownLetter = if (activeLetter == "#") (filteredWorks.getOrNull(gridState.firstVisibleItemIndex) ?: selected).sortTitle.firstOrNull()?.uppercaseChar()?.takeIf { it in 'A'..'Z' }?.toString() ?: "#" else activeLetter
                            val active = shownLetter == letter
                            var letterFocused by remember { mutableStateOf(false) }
                            // Web: the button is the whole 44 px target (radius 22) and the 24 px disc inside it only marks the active letter, so the
                            // target is the clickable and the focus holder; the disc and the ring are paint.
                            Box(
                                Modifier.size(44.dp * alphaCss)
                                    .then(if (active) Modifier.focusRequester(letterFocus) else Modifier)
                                    .onFocusChanged { letterFocused = it.isFocused }
                                    .parityShape(999f)
                                    .clip(CircleShape)
                                    .clickable { activeLetter = letter },
                                contentAlignment = Alignment.Center,
                            ) {
                            val disc = WebInk.copy(alpha = 0.78f)
                            Box(
                                modifier = Modifier
                                    .size(24.dp * alphaCss)
                                    .webFocusRing(letterFocused, offset = 1.dp)
                                    .clip(CircleShape)
                                    .then(if (active) Modifier.drawBehind { drawRect(disc) } else Modifier),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    letter,
                                    color = if (active) WebBackground else WebInkMuted,
                                    fontSize = if (alphaTablet) (6.88f * alphaCss).sp else 9.216.sp,
                                    fontWeight = FontWeight.Normal,
                                    // Chromium rounds the glyph box (12 px) and sets its baseline 0.5 dp higher than the unrounded 12.57 dp box Compose centres.
                                    modifier = if (alphaTablet) Modifier else Modifier.offset(y = (-0.5).dp),
                                )
                            }
                            }
                        }
                        // Web keeps the 64.8 px bottom padding inside the scrolling column, so letters run to the screen edge.
                        Spacer(Modifier.height(64.8.dp))
                    }
                }
            }
            }
            // The facet list is only fetched on a selection change otherwise, so a first
            // open of the sheet showed "No languages indexed yet" and no filter was reachable.
            LaunchedEffect(kind, filtersOpen) {
                if (filtersOpen) viewModel.loadLanguageFacets(kind, languageSelection)
            }
            if (filtersOpen) {
                LibraryFiltersDialog(
                    kind = kind,
                    viewMode = viewMode,
                    sortMode = sortMode,
                    descending = descending,
                    languageSelection = languageSelection,
                    languageFacets = languageFacets,
                    onLanguageSelection = { viewModel.setLanguageSelection(kind, it) },
                    onViewMode = { updateLibrary(library.copy(view = it)) },
                    onSortMode = {
                        updateLibrary(library.copy(sort = if (it == "title") LibrarySort.Title else LibrarySort.DateAdded))
                        if (it != "title") activeLetter = "#"
                    },
                    onDescending = { updateLibrary(library.copy(descending = it)) },
                    onDismiss = { filtersOpen = false },
                )
            }
            contextWork?.let { work ->
                MediaContextDialog(
                    work = work,
                    onDismiss = { contextWork = null },
                    onOpen = { contextWork = null; navController.navigate("experience-detail/${work.id}") },
                    onMark = { watched -> viewModel.markWork(work, watched); contextWork = null },
                    canDownload = canDownload,
                    preferredMediaFileId = viewModel.progress.collectAsState().value.firstOrNull { it.workId == work.id }?.mediaFileId,
                    onPlay = { id -> contextWork = null; navController.navigate("experience-player/${Uri.encode(id)}") },
                )
            }
        }
    }
}

@Composable
private fun ExperienceSearchScreen(
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    navController: NavHostController,
    viewModel: PlayarrExperienceViewModel,
) {
    val state by viewModel.search.collectAsState()
    val views by viewModel.searchViews.collectAsState()
    val availableKinds by viewModel.availableKinds.collectAsState()
    val progress by viewModel.progress.collectAsState()
    val searchResults = when (val current = state) {
        is ExperienceLoad.Ready -> current.value
        else -> null
    }
    val progressByWork = remember(progress) { progress.associateBy(WatchProgress::workId) }
    var query by remember { mutableStateOf("") }
    var mediaFilter by remember { mutableStateOf(PlayarrSearchMediaType.All) }
    var libraryId by remember { mutableStateOf<String?>(null) }
    var filtersOpen by remember { mutableStateOf(false) }
    // Up from Filters must land on the search field, not the page Back button (same as the web TV page).
    var contextWork by remember { mutableStateOf<Work?>(null) }
    var selectedResultKey by remember { mutableStateOf<String?>(null) }
    val visibleMediaTypes = remember(availableKinds) {
        PlayarrSearchMediaType.entries.filter { type ->
            type.workKind == null || availableKinds?.contains(type.workKind) == true
        }
    }
    val activeLibrary = views.firstOrNull { it.id == libraryId }
    val selectedWork = searchResults?.works?.firstOrNull { "work:${it.id}" == selectedResultKey }
    val selectedPlaylist = searchResults?.playlists?.firstOrNull { "playlist:${it.id}" == selectedResultKey }
    val extrasEligible = libraryId == null && mediaFilter in setOf(
        PlayarrSearchMediaType.All,
        PlayarrSearchMediaType.Movie,
        PlayarrSearchMediaType.Series,
    )
    fun submitSearch(debounce: Boolean) {
        viewModel.search(query, mediaFilter, libraryId, debounce)
    }
    LaunchedEffect(Unit) { viewModel.prepareSearch() }
    LiveRefreshEffect(viewModel.liveBus, SEARCH_LIVE_INTEREST, { viewModel.searchFetchStartedMs }, viewModel::refreshSearch)
    LaunchedEffect(searchResults) {
        searchResults?.let { selectedResultKey = playarrSearchSelection(it, selectedResultKey) }
    }
    LaunchedEffect(availableKinds, mediaFilter) {
        if (mediaFilter.workKind != null && availableKinds?.contains(mediaFilter.workKind) == false) {
            mediaFilter = PlayarrSearchMediaType.All
            viewModel.search(query, mediaFilter, libraryId, debounce = false)
        }
    }
    val resultStatus = if (query.isBlank()) null else when (val current = state) {
        ExperienceLoad.Loading -> playarrString(PlayarrString.SearchSearching)
        is ExperienceLoad.Ready -> playarrString(
            if (current.value.count == 1) PlayarrString.SearchResultCountOne else PlayarrString.SearchResultCountOther,
            "count" to current.value.count,
        )
        is ExperienceLoad.Failed -> playarrString(PlayarrString.SearchZeroResults)
    }
    PlayarrPageLayout(
        pageId = PlayarrPageId.Search,
        header = playarrPageHeader(title = playarrString(PlayarrString.SearchTitle), backLabel = playarrString(PlayarrString.CommonBackToHome), onBack = { navController.openExperienceTopLevel("home") }, subtitle = if (isTelevision) resultStatus else null, filters = PlayarrFilterAction(
            label = playarrString(PlayarrString.SearchFilters),
            onClick = { filtersOpen = !filtersOpen },
            active = filtersOpen,
        ), largeTitle = true),
        body = PlayarrPageBody.Bleed,
    ) {
        if (isTelevision) {
            TelevisionSearchBody(
                serverUrl = serverUrl,
                accessToken = accessToken,
                query = query,
                onQuery = {
                    query = it
                    viewModel.search(it, mediaFilter, libraryId, debounce = true)
                },
                onClear = {
                    query = ""
                    viewModel.search("", mediaFilter, libraryId, debounce = false)
                },
                onSubmit = { submitSearch(debounce = false) },
                state = state,
                mediaFilter = mediaFilter,
                activeLibraryName = activeLibrary?.name,
                libraryId = libraryId,
                views = views,
                visibleMediaTypes = visibleMediaTypes,
                filtersOpen = filtersOpen,
                onMediaFilter = { type ->
                    mediaFilter = type
                    if (type == PlayarrSearchMediaType.Playlist) libraryId = null
                    submitSearch(debounce = false)
                },
                onLibrary = { id ->
                    libraryId = id
                    if (id != null && mediaFilter == PlayarrSearchMediaType.Playlist) mediaFilter = PlayarrSearchMediaType.All
                    submitSearch(debounce = false)
                },
                selectedWork = selectedWork,
                selectedPlaylist = selectedPlaylist,
                selectedResultKey = selectedResultKey,
                onSelect = { selectedResultKey = it },
                progressByWork = progressByWork,
                extrasEligible = extrasEligible,
                navController = navController,
                onContext = { contextWork = it },
            )
            return@PlayarrPageLayout
        }
        val filterPanel: @Composable () -> Unit = {
            if (filtersOpen) {
                Text(playarrString(PlayarrString.SearchType), color = WebInkMuted, fontSize = 10.sp, modifier = Modifier.padding(top = 10.dp))
                LazyRow(
                    modifier = Modifier.fillMaxWidth().padding(top = 5.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    items(visibleMediaTypes, key = PlayarrSearchMediaType::value) { type ->
                        PlayarrButton(
                            onClick = {
                                mediaFilter = type
                                if (type == PlayarrSearchMediaType.Playlist) libraryId = null
                                submitSearch(debounce = false)
                            },
                            enabled = mediaFilter != type,
                            modifier = Modifier.height(36.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            variant = PlayarrButtonVariant.Secondary,
                        ) { Text(playarrString(type.label), fontSize = 10.sp) }
                    }
                }
                Text(playarrString(PlayarrString.SearchLibrary), color = WebInkMuted, fontSize = 10.sp, modifier = Modifier.padding(top = 8.dp))
                LazyRow(
                    modifier = Modifier.fillMaxWidth().padding(top = 5.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    item {
                        PlayarrButton(
                            onClick = {
                                libraryId = null
                                submitSearch(debounce = false)
                            },
                            enabled = libraryId != null,
                            modifier = Modifier.height(36.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            variant = PlayarrButtonVariant.Secondary,
                        ) { Text(playarrString(PlayarrString.SearchAll), fontSize = 10.sp) }
                    }
                    items(views, key = ViewSummary::id) { view ->
                        PlayarrButton(
                            onClick = {
                                libraryId = view.id
                                if (mediaFilter == PlayarrSearchMediaType.Playlist) {
                                    mediaFilter = PlayarrSearchMediaType.All
                                }
                                submitSearch(debounce = false)
                            },
                            enabled = libraryId != view.id,
                            modifier = Modifier.height(36.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            variant = PlayarrButtonVariant.Secondary,
                        ) { Text(view.name, fontSize = 10.sp) }
                    }
                }
            }
        }
        if (!isTelevision) {
            PhoneSearchContent(
                query = query,
                onQueryChange = { query = it; viewModel.search(it, mediaFilter, libraryId, debounce = true) },
                onSubmit = { submitSearch(debounce = false) },
                filterPanel = filterPanel,
                state = state,
                query_ = query,
                extrasEligible = extrasEligible,
                gamesOnly = mediaFilter == PlayarrSearchMediaType.Game,
                serverUrl = serverUrl,
                accessToken = accessToken,
                selectedResultKey = selectedResultKey,
                onSelectResult = { selectedResultKey = it },
                progressByWork = progressByWork,
                onOpenWork = { navController.navigate("experience-detail/${it.id}") },
                onContext = { contextWork = it },
                onOpenPlaylist = { navController.navigate("playlists/${it.id}") },
                navController = navController,
                selectedWork = selectedWork,
            )
            return@PlayarrPageLayout
        }
    }
    contextWork?.let { work ->
        MediaContextDialog(
            work = work,
            onDismiss = { contextWork = null },
            onOpen = { contextWork = null; navController.navigate("experience-detail/${work.id}") },
            onMark = { watched -> viewModel.markWork(work, watched); contextWork = null },
            canDownload = canDownload,
            preferredMediaFileId = viewModel.progress.collectAsState().value.firstOrNull { it.workId == work.id }?.mediaFileId,
            onPlay = { id -> contextWork = null; navController.navigate("experience-player/${Uri.encode(id)}") },
        )
    }
}


/** Phone Search laid out to the web mobile `.tv-search` page (390 x 844 CSS px reference). */
@Composable
private fun PhoneSearchContent(
    query: String,
    onQueryChange: (String) -> Unit,
    onSubmit: () -> Unit,
    filterPanel: @Composable () -> Unit,
    state: ExperienceLoad<PlayarrSearchResults>,
    query_: String,
    extrasEligible: Boolean,
    gamesOnly: Boolean,
    serverUrl: String,
    accessToken: String?,
    selectedResultKey: String?,
    onSelectResult: (String) -> Unit,
    progressByWork: Map<String, WatchProgress>,
    onOpenWork: (Work) -> Unit,
    onContext: (Work) -> Unit,
    onOpenPlaylist: (Playlist) -> Unit,
    navController: NavHostController,
    selectedWork: Work?,
) {
    Box(Modifier.fillMaxSize().background(WebSurface)) {
        HeroBackdropStack {
            PhoneKeyArt(selectedWork, serverUrl, accessToken, Modifier.fillMaxSize())
            PhoneStageWash(Modifier.fillMaxSize())
        }
        Column(Modifier.fillMaxSize().windowInsetsPadding(webPhoneInsets())) {
            Spacer(Modifier.height(76.dp))
            Column(Modifier.padding(horizontal = 16.dp)) {
                val pillShape = CircleShape
                // Web `.tv-search-form:has(input:focus-visible)`: the page focus ring (3px, offset 2px; 2px, offset 3px on phones) on the pill,
                // with no rose border, scale or deeper shadow.
                var fieldFocused by remember { mutableStateOf(false) }
                val searchLabel = playarrString(PlayarrString.SearchPlaceholder)
                val searchFill = WebSurfaceStrong.copy(alpha = 0.88f).compositeOver(WebSurface)
                WebShadowedBox(
                    shadows = listOf(WebShadow(18.dp, 52.dp, Color(0xFF1F0E14).copy(alpha = 0.12f))),
                    shape = pillShape,
                    modifier = Modifier.fillMaxWidth()
                        .then(if (fieldFocused) Modifier.playarrFocusRing(PlayarrRingShape.Round) else Modifier),
                    innerFill = false,
                    innerWidthFill = true,
                ) {
                Row(
                    // Web's 50px min-height grows to 60px from the 44px input plus 14px padding and 2px border.
                    Modifier.fillMaxWidth().height(60.dp)
                        .parityShape(999f)
                        .background(WebSurfaceStrong.copy(alpha = 0.88f), pillShape)
                        .border(1.dp, WebSearchBorder, pillShape)
                        .padding(horizontal = rememberWebSpan(16f, 33f)), // the web box adds its 1 px border to the padding; the icon lands on css x=33
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(PlayarrWebIcons.Search, contentDescription = null, tint = PlayarrWebTheme.palette.phoneInkMuted, modifier = Modifier.size(18.dp).parityBox("image"))
                    Spacer(Modifier.width(8.dp))
                    androidx.compose.foundation.text.BasicTextField(
                        value = query,
                        onValueChange = onQueryChange,
                        modifier = Modifier.weight(1f).height(44.dp).semantics { contentDescription = searchLabel }.onFocusChanged { fieldFocused = it.isFocused },
                        singleLine = true,
                        textStyle = androidx.compose.ui.text.TextStyle(fontFamily = webFontFamily, color = WebInk, fontSize = 16.sp, lineHeight = 24.sp),
                        cursorBrush = androidx.compose.ui.graphics.SolidColor(WebInk),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = { onSubmit() }),
                        decorationBox = { inner ->
                            Box(Modifier.fillMaxHeight(), contentAlignment = Alignment.CenterStart) {
                                if (query.isEmpty()) {
                                    Text(playarrString(PlayarrString.SearchPlaceholder), color = PlayarrWebTheme.palette.phoneInkMuted, fontSize = 16.sp, lineHeight = 24.sp, maxLines = 1)
                                }
                                inner()
                            }
                        },
                    )
                }
                }
                filterPanel()
            }
            // The web results area does not follow the top inset: it starts where a 24 dp status bar leaves it.
            val topInset = webPhoneInsets().asPaddingValues().calculateTopPadding()
            // Web starts the copy at 14px + 58px, then the 18px form margin places its 60px field at y=90px.
            // The results rail starts at y=154px, four pixels below that field.
            Box(Modifier.padding(top = (18.dp - topInset).coerceAtLeast(0.dp)).weight(1f).fillMaxWidth()) {
                when (val current = state) {
                    ExperienceLoad.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = WebAccent) }
                    is ExperienceLoad.Failed -> PlayarrErrorState(current.message, onSubmit)
                    is ExperienceLoad.Ready -> if (query_.isBlank()) {
                        PhoneSearchIdleState(Modifier.align(Alignment.TopStart).padding(start = 16.dp, top = 16.dp))
                    } else if (gamesOnly) {
                        DiscoveryExtrasSection(
                            query = query_.trim(),
                            gamesOnly = true,
                            navController = navController,
                            modifier = Modifier.fillMaxSize().padding(start = 16.dp, end = 16.dp, top = 22.dp),
                            webPhone = true,
                        )
                    } else if (current.value.works.isEmpty() && current.value.playlists.isEmpty() && !extrasEligible) {
                        PlayarrEmptyState(playarrString(PlayarrString.SearchNoResultsTitle), playarrString(PlayarrString.SearchNoResultsDescription))
                    } else {
                        LazyVerticalGrid(
                            columns = GridCells.Fixed(2),
                            modifier = Modifier.fillMaxSize(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalArrangement = Arrangement.spacedBy(24.dp),
                            // Web `--card-pad-left` 16 and the 52 dp right gutter give 155 dp cards; the art starts at y 170.
                            contentPadding = PaddingValues(start = 16.dp, end = 52.dp, top = 16.dp, bottom = 104.dp),
                        ) {
                            items(current.value.works, key = { "work:${it.id}" }) { work ->
                                ExperienceLandscapeCard(
                                    work, serverUrl, accessToken,
                                    width = 155.dp,
                                    // Web search marks no result until one is focused; a touch search types and taps.
                                    selected = false,
                                    progress = progressByWork[work.id],
                                    onSelected = { onSelectResult("work:${work.id}") },
                                    onClick = { onOpenWork(work) },
                                    onContext = { onContext(work) },
                                    modifier = Modifier.fillMaxWidth(),
                                    showUnwatched = true,
                                    webPhone = true,
                                    webSearch = true,
                                )
                            }
                            items(current.value.playlists, key = { "playlist:${it.id}" }) { playlist ->
                                PlaylistCard(
                                    playlist = playlist,
                                    onClick = { onOpenPlaylist(playlist) },
                                    selected = selectedResultKey == "playlist:${playlist.id}",
                                    onSelected = { onSelectResult("playlist:${playlist.id}") },
                                )
                            }
                            if (extrasEligible) {
                                item(span = { GridItemSpan(maxLineSpan) }, key = "discovery-extras") {
                                    DiscoveryExtrasSection(
                                        query = query_.trim(),
                                        gamesOnly = false,
                                        navController = navController,
                                        // Under results the section closes up to the last row; alone it starts where the Games section does.
                                        modifier = Modifier.graphicsLayer { translationY = phoneSearchExtrasShift(hasResults = current.value.works.isNotEmpty() || current.value.playlists.isNotEmpty()).toPx() },
                                        webPhone = true,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Phone Search idle row matching the web mobile search illustration and copy. */
@Composable
private fun PhoneSearchIdleState(modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        val idleFill = WebSurfaceStrong.copy(alpha = 0.54f).compositeOver(WebSurface)
        Box(
            Modifier.size(86.dp).parityBackground("container", WebSurfaceStrong.copy(alpha = 0.54f), CircleShape, radius = 999f)
                .border(1.dp, if (webIsDark) Color(0xFFDFDCDD).copy(alpha = 0.115f) else Color(0xFF382621).copy(alpha = 0.14f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Canvas(Modifier.size(width = 34.dp, height = (34f * 32f / 48f).dp).parityBox("image")) {
                val pink = Color(0xFFCF3157)
                val scale = size.width / 48f
                val strokeWidth = 1.8f * scale
                val style = androidx.compose.ui.graphics.drawscope.Stroke(strokeWidth, cap = StrokeCap.Round)
                drawCircle(pink, radius = 9f * scale, center = Offset(21f * scale, 14f * scale), style = style)
                drawLine(pink, Offset(17f * scale, 14f * scale), Offset(25f * scale, 14f * scale), strokeWidth, cap = StrokeCap.Round)
                drawLine(pink, Offset(28f * scale, 21f * scale), Offset(37f * scale, 29f * scale), strokeWidth, cap = StrokeCap.Round)
            }
        }
        Spacer(Modifier.width(22.dp))
        Text(
            playarrString(PlayarrString.SearchIdleTitle),
            color = WebInk,
            fontSize = 11.52.sp,
            fontWeight = FontWeight(650),
            letterSpacing = (-0.2304).sp,
            lineHeight = 13.824.sp,
            style = WebTextStyle,
            maxLines = 1,
        )
    }
}

/**
 * Television Search, laid out like web `.tv-search` at 1920 x 1080: the key art of the selected result behind a copy
 * column (search pill at y 172, Filters pill at y 268, preview at y 362) and a results panel that starts at x 729.6
 * with 320.6 dp cards on a 346.6 dp pitch beginning at x 825.6, y 172.8.
 */
@Composable
private fun TelevisionSearchBody(
    serverUrl: String,
    accessToken: String?,
    query: String,
    onQuery: (String) -> Unit,
    onClear: () -> Unit,
    onSubmit: () -> Unit,
    state: ExperienceLoad<PlayarrSearchResults>,
    mediaFilter: PlayarrSearchMediaType,
    activeLibraryName: String?,
    libraryId: String?,
    views: List<ViewSummary>,
    visibleMediaTypes: List<PlayarrSearchMediaType>,
    filtersOpen: Boolean,
    onMediaFilter: (PlayarrSearchMediaType) -> Unit,
    onLibrary: (String?) -> Unit,
    selectedWork: Work?,
    selectedPlaylist: Playlist?,
    selectedResultKey: String?,
    onSelect: (String) -> Unit,
    progressByWork: Map<String, WatchProgress>,
    extrasEligible: Boolean,
    navController: NavHostController,
    onContext: (Work) -> Unit,
) {
    val language = LocalPlayarrLanguage.current
    val showPreview = query.isNotBlank() && (selectedWork != null || selectedPlaylist != null)
    Box(Modifier.fillMaxSize().background(WebSurface)) {
        HeroBackdropStack {
            selectedWork?.takeIf { query.isNotBlank() }?.let { work ->
                AuthenticatedArtwork(
                    work = work,
                    kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.heroBackdrop(true, 0.52f, 0.5f),
                    heroStyle = true,
                )
            }
            Box(Modifier.fillMaxSize().heroScrim(true))
        }
        // Copy column (x 153.6): search pill, Filters pill, preview.
        var focused by remember { mutableStateOf(false) }
        var initialSearchFocusHandled by remember { mutableStateOf(false) }
        val searchFieldFocus = remember { FocusRequester() }
        val searchFocusManager = androidx.compose.ui.platform.LocalFocusManager.current
        val searchTablet = LocalStageScale.current != 1f
        val softwareKeyboardController = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
        if (query.isBlank() && !filtersOpen && !initialSearchFocusHandled) {
            // Web `data-tv-focus-default` lands on the empty Search field when there is no selected result.
            TvDefaultFocusEffect(Unit) {
                val requested = runCatching { searchFieldFocus.requestFocus() }.getOrDefault(false)
                if (requested) {
                    // Keep the web TV focus ring without covering the page with Android's soft keyboard.
                    // The IME can still be sliding in when the first hide lands (a flaky keyboard in the capture), so keep hiding for a moment.
                    repeat(8) {
                        kotlinx.coroutines.delay(200)
                        softwareKeyboardController?.hide()
                    }
                }
                initialSearchFocusHandled = true
            }
        }
        val searchPlaceholder = playarrString(PlayarrString.SearchPlaceholder)
        // Web `.tv-search`: a 590 x 76 pill at (153.6, 172.8) with the 3 px ink ring 2 px outside it while the field has focus.
        Row(
            Modifier
                .offset(x = 153.6.dp, y = 172.8.dp)
                .size(590.dp, 76.dp)
                .parityShape(999f)
                .webFocusRing(focused, radius = 38.dp, offset = 2.dp)
                .clip(CircleShape)
                // Android has no search landmark: the pill is exported as the painted container it is, not as web's role=search.
                .parityBackground("container", WebSurfaceStrong.copy(alpha = 0.88f), CircleShape, radius = 999f)
                .border(1.dp, WebInkMuted.copy(alpha = 0.3f), CircleShape)
                .padding(start = 25.dp, end = 22.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(PlayarrWebIcons.Search, contentDescription = null, tint = WebInkMuted, modifier = Modifier.size(24.dp).parityBox("image"))
            androidx.compose.foundation.text.BasicTextField(
                value = query,
                onValueChange = onQuery,
                singleLine = true,
                textStyle = androidx.compose.material3.LocalTextStyle.current.merge(androidx.compose.ui.text.TextStyle(color = WebInk, fontSize = 17.664.sp)),
                cursorBrush = androidx.compose.ui.graphics.SolidColor(androidx.compose.ui.graphics.Color.Transparent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { onSubmit() }),
                modifier = Modifier
                    // Web `.tv-search input`: 506 x 60, 13 px after the icon, the field's own box.
                    .semantics { contentDescription = searchPlaceholder }
                    .padding(start = 13.dp).width(506.dp).height(60.dp)
                    .focusRequester(searchFieldFocus)
                    .onFocusChanged { focused = it.isFocused }
                    .onPreviewKeyEvent { event ->
                        if (event.type == KeyEventType.KeyDown && event.nativeKeyEvent.keyCode == android.view.KeyEvent.KEYCODE_DPAD_CENTER) {
                            softwareKeyboardController?.show()
                            true
                        } else if (searchTablet && query.isBlank() && !filtersOpen && event.type == KeyEventType.KeyDown && event.nativeKeyEvent.keyCode == android.view.KeyEvent.KEYCODE_DPAD_DOWN) {
                            // Web: with no results Down stays in the field (it must not walk off into the navigation rail).
                            true
                        } else if (searchTablet && query.isBlank() && event.type == KeyEventType.KeyDown && event.nativeKeyEvent.keyCode == android.view.KeyEvent.KEYCODE_DPAD_RIGHT) {
                            // Web: Right from the empty field reaches the Filters launcher.
                            searchFocusManager.moveFocus(androidx.compose.ui.focus.FocusDirection.Right)
                            true
                        } else {
                            false
                        }
                    }
                    .playarrSingleLineArrowNavigation(),
                decorationBox = { inner ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (query.isEmpty()) Text(playarrString(PlayarrString.SearchPlaceholder), color = WebInkMuted, fontSize = 17.664.sp)
                        inner()
                    }
                },
            )
            if (query.isNotEmpty()) {
                Text(
                    playarrString(PlayarrString.SearchClear),
                    color = WebInkMuted,
                    fontSize = 10.944.sp,
                    fontWeight = FontWeight(740),
                    modifier = Modifier.clip(CircleShape).clickable(onClick = onClear).padding(horizontal = 20.dp, vertical = 18.dp),
                )
            }
        }
        if (filtersOpen) {
            Column(Modifier.offset(x = 153.6.dp, y = 272.dp).width(590.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    visibleMediaTypes.forEach { type ->
                        PlayarrButton(
                            onClick = { onMediaFilter(type) },
                            enabled = mediaFilter != type,
                            modifier = Modifier.height(32.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            variant = PlayarrButtonVariant.Secondary,
                        ) { Text(playarrString(type.label), fontSize = 9.6.sp) }
                    }
                }
                androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    PlayarrButton(
                        onClick = { onLibrary(null) },
                        enabled = libraryId != null,
                        modifier = Modifier.height(32.dp),
                        contentPadding = PaddingValues(horizontal = 12.dp),
                        variant = PlayarrButtonVariant.Secondary,
                    ) { Text(playarrString(PlayarrString.SearchAll), fontSize = 9.6.sp) }
                    views.forEach { view ->
                        PlayarrButton(
                            onClick = { onLibrary(view.id) },
                            enabled = libraryId != view.id,
                            modifier = Modifier.height(32.dp),
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            variant = PlayarrButtonVariant.Secondary,
                        ) { Text(view.name, fontSize = 9.6.sp) }
                    }
                }
            }
        }
        if (query.isBlank() && !filtersOpen) {
            // Web `.tv-search-prompt`: the hint under the field while nothing is typed.
            Text(
                playarrString(PlayarrString.SearchEmptyPrompt), color = WebInkMuted, fontSize = 13.824.sp, lineHeight = 21.427.sp,
                style = WebTextStyle, modifier = Modifier.offset(x = 153.6.dp, y = 303.dp).width(282.dp),
            )
        }
        if (showPreview && !filtersOpen) {
            Column(Modifier.offset(x = 153.6.dp, y = 362.dp).width(517.6.dp)) {
                val kicker = if (selectedWork != null) {
                    selectedWork.playarrKindYearLabel()
                } else {
                    playarrString(if (selectedPlaylist?.isSystem == true) PlayarrString.SearchSystemPlaylist else PlayarrString.SearchPlaylist)
                }
                Text(kicker.uppercase(language.locale), color = WebKicker, fontSize = 9.984.sp, fontWeight = FontWeight(800), letterSpacing = 0.8.sp, lineHeight = 15.sp)
                Text(
                    selectedWork?.title ?: selectedPlaylist?.name.orEmpty(),
                    color = WebInk,
                    fontSize = 48.sp,
                    fontWeight = FontWeight(560),
                    letterSpacing = (-3.456).sp,
                    lineHeight = 33.2.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 8.8.dp).offset(y = (-5).dp),
                )
                if (selectedWork != null) {
                    Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        selectedWork.releaseDate?.atZone(java.time.ZoneOffset.UTC)?.year?.let {
                            Text(it.toString(), color = WebInkMuted, fontSize = 10.368.sp, lineHeight = 15.6.sp)
                        }
                        Text(selectedWork.genres.take(2).joinToString(" \u00B7 "), color = WebInkMuted, fontSize = 10.368.sp, lineHeight = 15.6.sp)
                    }
                    Text(
                        selectedWork.overview?.takeIf(String::isNotBlank) ?: playarrString(PlayarrString.SearchNoSynopsis),
                        color = WebInkMuted,
                        fontSize = 12.288.sp,
                        lineHeight = 19.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(top = 17.dp),
                    )
                }
            }
        }
        // Results panel (x 729.6): results from x 825.6.
        Box(Modifier.align(Alignment.CenterEnd).width(1190.4.dp).fillMaxHeight().parityBox("container").background(webRailSurfaceBrush())) {
            Box(Modifier.padding(start = 96.dp, top = 172.8.dp, end = 80.6.dp).fillMaxSize()) {
                when (val current = state) {
                    ExperienceLoad.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = WebAccent) }
                    is ExperienceLoad.Failed -> PlayarrErrorState(current.message, onSubmit)
                    is ExperienceLoad.Ready -> if (query.isBlank()) {
                        // Web: the idle title beside the search art; the prompt sits under the search field.
                        // Web centres the idle art and title across the whole results panel (729.6 to 1859), not only under the 96 dp result inset.
                        Box(Modifier.fillMaxSize().offset(x = (-34.6).dp, y = (-3.7).dp)) {
                            PlayarrEmptyState(PlayarrEmptySpec(playarrString(PlayarrString.SearchIdleTitle), art = PlayarrEmptyArt.Search))
                        }
                    } else if (mediaFilter == PlayarrSearchMediaType.Game) {
                        DiscoveryExtrasSection(query = query.trim(), gamesOnly = true, navController = navController, modifier = Modifier.fillMaxSize())
                    } else if (current.value.works.isEmpty() && current.value.playlists.isEmpty() && !extrasEligible) {
                        PlayarrEmptyState(PlayarrEmptySpec(playarrString(PlayarrString.SearchNoResultsTitle), playarrString(PlayarrString.SearchNoResultsDescription), PlayarrEmptyArt.Search))
                    } else {
                        // Web `data-tv-grid` with `data-tv-grid-edge-left=".tv-search input"`: index navigation over three columns, LEFT in
                        // the first column goes to the search field.
                        val searchScope = rememberCoroutineScope()
                        val resultsGrid = remember { TvGrid(searchScope) }
                        val resultsState = androidx.compose.foundation.lazy.grid.rememberLazyGridState()
                        resultsGrid.gridState = resultsState
                        resultsGrid.count = current.value.works.size + current.value.playlists.size
                        resultsGrid.fixedColumns = 3
                        resultsGrid.onLeftEdge = { runCatching { searchFieldFocus.requestFocus() }.getOrDefault(false) }
                        LazyVerticalGrid(
                            columns = GridCells.Fixed(3),
                            state = resultsState,
                            modifier = Modifier.fillMaxSize(),
                            horizontalArrangement = Arrangement.spacedBy(26.dp),
                            verticalArrangement = Arrangement.spacedBy(27.dp),
                            contentPadding = PaddingValues(bottom = 104.dp),
                        ) {
                            itemsIndexed(current.value.works, key = { _, it -> "work:${it.id}" }) { workIndex, work ->
                                WebSearchResultCard(
                                    modifier = Modifier.tvGridItem(resultsGrid, workIndex),
                                    work = work,
                                    serverUrl = serverUrl,
                                    accessToken = accessToken,
                                    selected = selectedResultKey == "work:${work.id}",
                                    progress = progressByWork[work.id],
                                    onSelected = { onSelect("work:${work.id}") },
                                    onClick = { navController.navigate("experience-detail/${work.id}") },
                                    onContext = { onContext(work) },
                                )
                            }
                            itemsIndexed(current.value.playlists, key = { _, it -> "playlist:${it.id}" }) { playlistIndex, playlist ->
                                PlaylistCard(
                                    modifier = Modifier.tvGridItem(resultsGrid, current.value.works.size + playlistIndex),
                                    playlist = playlist,
                                    onClick = { navController.navigate("playlists/${playlist.id}") },
                                    selected = selectedResultKey == "playlist:${playlist.id}",
                                    onSelected = { onSelect("playlist:${playlist.id}") },
                                )
                            }
                            if (extrasEligible) {
                                item(span = { GridItemSpan(maxLineSpan) }, key = "discovery-extras") {
                                    DiscoveryExtrasSection(query = query.trim(), gamesOnly = false, navController = navController)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Web `.tv-search-result`: 320.6 dp art at 16:9 (radius 12.48) over a copy row with the title and kind . year. */
@Composable
private fun WebSearchResultCard(
    work: Work,
    serverUrl: String,
    accessToken: String?,
    selected: Boolean,
    progress: WatchProgress?,
    onSelected: () -> Unit,
    onClick: () -> Unit,
    onContext: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var focused by remember { mutableStateOf(false) }
    // Focused media card: soft shadow and a draw-only lift on the content inside the focus target, no ring.
    Box(
        modifier
            .fillMaxWidth()
            .onFocusChanged { if (it.isFocused) { focused = true; onSelected() } else focused = false }
            .combinedClickable(onClick = { onSelected(); onClick() }, onLongClick = onContext),
    ) {
    Column(Modifier.fillMaxWidth().mediaCardLift(focused, PlayarrCardMotions.Search)) {
        WebShadowedBox(
            shadows = if (focused) webSearchFocusShadows else webCardRestShadows,
            shape = RoundedCornerShape(12.48.dp),
            focusGlow = focused,
            modifier = Modifier.fillMaxWidth().aspectRatio(16f / 9f),
            innerModifier = Modifier.background(WebSurfaceStrong),
        ) {
            AuthenticatedArtwork(
                work = work,
                kinds = listOf(ImageKind.Backdrop, ImageKind.Thumb, ImageKind.Poster),
                serverUrl = serverUrl,
                accessToken = accessToken,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            if (shouldShowPlayarrUnwatchedDot(progress, progressLoaded = true)) {
                PlayarrUnwatchedDot(Modifier.align(Alignment.TopEnd).padding(10.5.dp), size = 13.dp)
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 11.dp, start = 1.6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(work.title, color = WebInk, fontSize = 12.288.sp, fontWeight = FontWeight(650), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Text(work.playarrKindYearLabel(), color = WebInkMuted, fontSize = 8.448.sp, fontWeight = FontWeight(720), maxLines = 1)
        }
    }
    }
}

@Composable
private fun ExperienceSearchPreview(
    work: Work?,
    playlist: Playlist?,
    isTelevision: Boolean,
    modifier: Modifier = Modifier,
) {
    Surface(
        modifier = modifier,
        color = WebSurfaceStrong.copy(alpha = 0.74f),
        shape = RoundedCornerShape(18.dp),
    ) {
        Column(Modifier.padding(horizontal = 18.dp, vertical = 14.dp)) {
            if (work != null) {
                val language = LocalPlayarrLanguage.current
                Text(
                    work.kind.playarrSingularLabel().uppercase(language.locale),
                    color = WebAccent,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    work.title,
                    color = WebInk,
                    fontSize = if (isTelevision) 24.sp else 18.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                val year = work.releaseDate?.atZone(java.time.ZoneOffset.UTC)?.year?.toString()
                val metadata = listOfNotNull(year, work.genres.take(2).joinToString(" · ").takeIf(String::isNotBlank))
                if (metadata.isNotEmpty()) {
                    Text(metadata.joinToString(" · "), color = WebInkMuted, fontSize = 10.sp, maxLines = 1)
                }
                Text(
                    work.overview?.takeIf(String::isNotBlank) ?: playarrString(PlayarrString.SearchNoSynopsis),
                    color = WebInkSoft,
                    fontSize = 11.sp,
                    maxLines = if (isTelevision) 2 else 3,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 5.dp),
                )
            } else if (playlist != null) {
                val language = LocalPlayarrLanguage.current
                Text(
                    playarrString(
                        if (playlist.isSystem) PlayarrString.SearchSystemPlaylist else PlayarrString.SearchPlaylist,
                    ).uppercase(language.locale),
                    color = WebAccent,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    playlist.name,
                    color = WebInk,
                    fontSize = if (isTelevision) 24.sp else 18.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@HiltViewModel
internal class MediaContextDownloadViewModel @Inject constructor(
    private val getWorkDetails: GetWorkDetailsUseCase,
) : ViewModel() {
    /**
     * Resolves the full [WorkDetail] for [work] on demand -- a bare [Work]
     * (all this dialog otherwise has) doesn't carry any `mediaFileId`, so a
     * movie needs this resolved just as much as a series/artist/author
     * container does to fan out to every child leaf.
     */
    fun resolveDownloadCandidates(
        work: Work,
        language: PlayarrLanguageState,
        onResolved: (List<DownloadCandidate>) -> Unit,
    ) {
        viewModelScope.launch {
            val candidates = when (val result = getWorkDetails(work.id)) {
                is PlayarrResult.Success -> result.value.toDownloadCandidates(language)
                is PlayarrResult.Failure -> emptyList()
            }
            onResolved(candidates)
        }
    }
}

@Composable
private fun MediaContextDialog(
    work: Work,
    onDismiss: () -> Unit,
    onOpen: () -> Unit,
    onMark: (Boolean) -> Unit,
    canDownload: Boolean,
    preferredMediaFileId: String? = null,
    onPlay: ((String) -> Unit)? = null,
    viewModel: MediaContextDownloadViewModel = hiltViewModel(),
) {
    val language = LocalPlayarrLanguage.current
    var addToPlaylist by remember(work.id) { mutableStateOf(false) }
    var resolvingDownload by remember(work.id) { mutableStateOf(false) }
    var downloadCandidates by remember(work.id) { mutableStateOf<List<DownloadCandidate>?>(null) }
    val download = {
        resolvingDownload = true
        viewModel.resolveDownloadCandidates(work, language) { candidates ->
            resolvingDownload = false
            downloadCandidates = candidates
        }
    }
    val firstAction = remember { FocusRequester() }
    run {
        // Web `MediaContextMenu` drawer (the phone drawer uses the same rows): "Title actions", the title, then 68 dp rows with a crimson glyph.
        PlayarrFiltersSheet(
            captureSurface = "actions",
            title = work.title,
            kicker = playarrString(PlayarrString.ContextTitleActions),
            closeLabel = playarrString(PlayarrString.CommonClose),
            onClose = onDismiss,
            // Web media-context backdrop covers the app navigation; the Filters panel uses the separate above-nav layer.
            navigationAbovePane = false,
            initialFocus = firstAction, // web: the drawer opens on its first action
        ) {
            Column(verticalArrangement = if (playarrTvDrawer()) Arrangement.spacedBy(14.dp) else FractionalColumnArrangement(68.dp, 14.dp)) {
                // Web `play`: resolve the title's playable leaves, prefer the one with progress, else the first.
                if (onPlay != null) {
                    var resolvingPlay by remember(work.id) { mutableStateOf(false) }
                    TvDrawerActionRow("\u25B6", playarrString(if (resolvingPlay) PlayarrString.ContextResolving else PlayarrString.DetailPlay), {
                        resolvingPlay = true
                        viewModel.resolveDownloadCandidates(work, language) { leaves ->
                            resolvingPlay = false
                            (leaves.firstOrNull { it.mediaFileId == preferredMediaFileId } ?: leaves.firstOrNull())?.let { onPlay(it.mediaFileId) }
                        }
                    }, enabled = !resolvingPlay, modifier = Modifier.focusRequester(firstAction))
                }
                // Web lists no Open row (OK on the card opens the title); kept only when there is nothing to play.
                if (onPlay == null) TvDrawerActionRow("\u25B6", playarrString(PlayarrString.ContextOpen), onOpen, modifier = Modifier.focusRequester(firstAction))
                if (canDownload) {
                    TvDrawerActionRow("\u21E9", playarrString(if (resolvingDownload) PlayarrString.ContextResolving else PlayarrString.ContextDownload), download, enabled = !resolvingDownload)
                }
                TvDrawerActionRow("\uFF0B", playarrString(PlayarrString.ContextAddToPlaylist), { addToPlaylist = true })
                TvDrawerActionRow("\u2713", playarrString(PlayarrString.ContextMarkWatched), { onMark(true) })
                TvDrawerActionRow("\u25CB", playarrString(PlayarrString.ContextMarkUnwatched), { onMark(false) })
            }
        }
    }
    if (addToPlaylist) {
        AddToPlaylistDialog(
            workId = work.id,
            trackId = null,
            mediaType = if (work.kind == WorkKind.Artist) io.playarr.shared.data.model.PlaylistMediaType.Audio else io.playarr.shared.data.model.PlaylistMediaType.Video,
            onDismiss = { addToPlaylist = false; onDismiss() },
        )
    }
    downloadCandidates?.let { candidates ->
        DownloadOptionsSheet(candidates = candidates, onDismiss = { downloadCandidates = null; onDismiss() })
    }
}


/** The TV library while its first page loads: hero copy at the left, the poster grid in the rail panel (web `SkeletonState`). */
@Composable
private fun TvLibrarySkeleton(loadingLabel: String) {
    Box(Modifier.fillMaxSize().background(WebSurface).semantics { contentDescription = loadingLabel }) {
        Column(Modifier.padding(start = playarrPageMetrics(true).start, top = tvHeroTop()), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            PlayarrSkeleton(Modifier.size(110.dp, 14.dp))
            PlayarrSkeleton(Modifier.size(340.dp, 54.dp))
            PlayarrSkeleton(Modifier.size(240.dp, 54.dp))
            Spacer(Modifier.height(12.dp))
            repeat(4) { PlayarrSkeleton(Modifier.size(330.dp, 13.dp)) }
        }
        Column(
            Modifier.width(1190.4.dp).fillMaxHeight().align(Alignment.CenterEnd).parityBox("container").background(webRailSurfaceBrush())
                .padding(start = 51.3.dp, top = 140.dp, end = 105.7.dp),
            verticalArrangement = Arrangement.spacedBy(27.dp),
        ) {
            repeat(4) {
                Row(horizontalArrangement = Arrangement.spacedBy(25.92.dp)) {
                    repeat(3) {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            PlayarrSkeleton(Modifier.size(327.2.dp, 184.dp), RoundedCornerShape(12.48.dp))
                            PlayarrSkeleton(Modifier.size(140.dp, 11.dp))
                        }
                    }
                }
            }
        }
    }

}

/** Web drawer action row: 68 dp, 14 dp radius, `--surface-soft`, a 19.52 px crimson glyph in a 42 dp slot, a bold 19.2 px label; focus is the ring. */
@Composable
private fun TvDrawerActionRow(glyph: String, label: String, onClick: () -> Unit, enabled: Boolean = true, modifier: Modifier = Modifier) {
    var focused by remember { mutableStateOf(false) }
    val tv = playarrTvDrawer()
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(14.dp),
        color = WebSurfaceSoft,
        contentColor = WebInk,
        modifier = modifier.fillMaxWidth().height(68.dp).parityShape(14f).webFocusRing(focused, radius = 14.dp, offset = 0.dp).semantics { contentDescription = label }.onFocusChanged { focused = it.isFocused },
    ) {
        Row(Modifier.padding(start = 18.dp, end = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(webSymbol(glyph), color = WebKicker, fontSize = 19.52.sp, lineHeight = 29.28.sp, modifier = Modifier.width(42.dp).then(if (glyph == "\uFF0B") Modifier.offset(y = (-1.5).dp) else Modifier)) // web: 1.22 rem in a 42 px column
            val cssTablet = LocalTabletDrawerCssPx.current
            Text(label, fontSize = if (cssTablet) 16.sp else if (tv) 19.2.sp else 16.sp, lineHeight = if (cssTablet) 24.sp else if (tv) 28.8.sp else 24.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier)
        }
    }
}

/** Every playable leaf under [WorkDetail.children], mapped to what [DownloadRepository.enqueue] needs -- shared by [MediaContextDialog]'s fan-out and `DetailChildren`'s per-row/"download all" actions. */
private fun WorkDetail.toDownloadCandidates(language: PlayarrLanguageState): List<DownloadCandidate> {
    val posterUrl = work.images.firstOrNull { it.kind == ImageKind.Poster }?.url
    return when (val tree = children) {
        WorkChildren.Movie -> listOfNotNull(
            mediaFileId?.let { DownloadCandidate(it, work.id, work.title, work.title, posterUrl, "movie") },
        )
        is WorkChildren.Series -> tree.seasons.flatMap { it.episodes }.mapNotNull { episode ->
            episode.mediaFileId?.let {
                DownloadCandidate(
                    it,
                    work.id,
                    episode.episode.title ?: language.text(
                        PlayarrString.DetailEpisodeNumber,
                        mapOf("number" to episode.episode.episodeNumber),
                    ),
                    work.title,
                    posterUrl,
                    "episode",
                )
            }
        }
        is WorkChildren.Artist -> tree.albums.flatMap { it.tracks }.mapNotNull { track ->
            track.mediaFileId?.let { DownloadCandidate(it, work.id, track.track.title, work.title, posterUrl, "track") }
        }
        is WorkChildren.Author -> tree.books.mapNotNull { book ->
            book.mediaFileId?.let { DownloadCandidate(it, work.id, book.book.title, work.title, posterUrl, "book") }
        }
    }
}

private fun WorkDetail.mediaFileIds(): List<String> = when (val tree = children) {
    WorkChildren.Movie -> listOfNotNull(mediaFileId)
    is WorkChildren.Series -> tree.seasons.flatMap { it.episodes }.mapNotNull { it.mediaFileId }
    is WorkChildren.Artist -> tree.albums.flatMap { it.tracks }.mapNotNull { it.mediaFileId }
    is WorkChildren.Author -> tree.books.mapNotNull { it.mediaFileId }
}

internal sealed interface ExperienceDetailMessage {
    data object PlaybackSettingsSaved : ExperienceDetailMessage
    data class Failure(val message: PlayarrMessage) : ExperienceDetailMessage
}

@HiltViewModel
internal class ExperienceDetailViewModel @Inject constructor(
    private val getWorkDetails: GetWorkDetailsUseCase,
    private val api: PlayarrApi,
    private val workSourceSelector: PlayarrWorkSourceSelector,
    val liveBus: LiveInvalidationBus,
) : ViewModel() {
    private val fetchStamp = LiveFetchStamp()
    private var currentWorkId: String? = null
    private var refreshJob: Job? = null

    /** Start of the latest fetch of the open title (`0` before the first). */
    val fetchStartedMs: Long get() = fetchStamp.startedMs

    private val _state = MutableStateFlow<ExperienceLoad<ExperienceDetailSnapshot>>(ExperienceLoad.Loading)
    val state = _state.asStateFlow()
    private val _message = MutableStateFlow<ExperienceDetailMessage?>(null)
    val message = _message.asStateFlow()
    private val _sourceChoices = MutableStateFlow<ExperienceLoad<List<PlayarrWorkSourceChoice>>>(ExperienceLoad.Loading)
    val sourceChoices = _sourceChoices.asStateFlow()
    private val _sourceSelection = MutableStateFlow<PlayarrSourceSelection>(PlayarrSourceSelection.Idle)
    val sourceSelection = _sourceSelection.asStateFlow()
    private var loadJob: Job? = null

    /**
     * Live-event / fallback refresh of the open title: detail (seasons, episodes, files),
     * watch progress and, for series, availability lag are swapped in place; the
     * current content stays on screen until the new arrives.
     */
    fun refresh() {
        val id = currentWorkId ?: return
        if (_state.value !is ExperienceLoad.Ready) return
        refreshJob?.cancel()
        refreshJob = viewModelScope.launch {
            fetchStamp.begin()
            val detail = (getWorkDetails(id) as? PlayarrResult.Success)?.value ?: return@launch
            val progress = runCatching { api.listWatchProgress() }.getOrNull()
            updateSnapshot(id) {
                copy(
                    detail = detail,
                    progressByMedia = progress?.associateBy(WatchProgress::mediaFileId) ?: progressByMedia,
                )
            }
            if (detail.children is WorkChildren.Series) {
                val lag = runCatching { api.getAvailabilityLag(id) }.getOrNull()
                if (lag != null) updateSnapshot(id) { copy(availabilityLag = lag) }
            }
        }
    }

    fun load(id: String) {
        loadJob?.cancel()
        refreshJob?.cancel()
        currentWorkId = id
        loadJob = viewModelScope.launch {
            fetchStamp.begin()
            _state.value = ExperienceLoad.Loading
            _sourceChoices.value = ExperienceLoad.Loading
            _sourceSelection.value = PlayarrSourceSelection.Idle
            when (val result = getWorkDetails(id)) {
                is PlayarrResult.Success -> {
                    val detail = result.value
                    val videoDetail = detail.children == WorkChildren.Movie || detail.children is WorkChildren.Series
                    _state.value = ExperienceLoad.Ready(ExperienceDetailSnapshot(detail, emptyMap()))
                    launch {
                        _sourceChoices.value = runCatching { workSourceSelector.choices(detail.work.id) }
                            .fold(
                                { ExperienceLoad.Ready(it) },
                                {
                                    ExperienceLoad.Failed(
                                        it.message?.takeIf(String::isNotBlank)?.let(PlayarrMessage::Dynamic)
                                            ?: PlayarrMessage.Localized(
                                                PlayarrString.ErrorCouldNotLoad,
                                                mapOf("subject" to PlayarrString.ErrorSubjectAvailableServers),
                                            ),
                                    )
                                },
                            )
                    }
                    launch {
                        val progress = runCatching { api.listWatchProgress() }.getOrDefault(emptyList())
                        updateSnapshot(detail.work.id) {
                            copy(progressByMedia = progress.associateBy(WatchProgress::mediaFileId))
                        }
                    }
                    if (!videoDetail) return@launch
                    if (detail.children is WorkChildren.Series) {
                        launch {
                            val lag = runCatching { api.getAvailabilityLag(detail.work.id) }.getOrNull()
                            updateSnapshot(detail.work.id) { copy(availabilityLag = lag) }
                        }
                        launch {
                            val plan = runCatching { api.getResumePlan(detail.work.id) }.getOrNull()
                            updateSnapshot(detail.work.id) { copy(resumePlan = plan) }
                        }
                    }
                    launch {
                        val credits = runCatching { api.getWorkCredits(detail.work.id) }
                            .getOrDefault(WorkCreditsResponse())
                        updateSnapshot(detail.work.id) { copy(credits = credits) }
                    }
                    launch {
                        val similar = loadPlayarrSimilarWorks(detail.work)
                        updateSnapshot(detail.work.id) { copy(similarWorks = similar) }
                    }
                    val movieMediaFileId = detail.mediaFileId.takeIf { detail.children == WorkChildren.Movie }
                    if (movieMediaFileId == null) return@launch
                    launch {
                        val chapters = runCatching { api.getMediaChapters(movieMediaFileId) }.getOrDefault(emptyList())
                        updateSnapshot(detail.work.id) { copy(movieChapters = chapters) }
                    }
                    launch {
                        val metadata = runCatching { api.getMediaMetadata(movieMediaFileId) }.getOrNull()
                        updateSnapshot(detail.work.id) { copy(movieMetadata = metadata) }
                    }
                    launch {
                        val options = runCatching { api.getMediaPlaybackOptions(movieMediaFileId) }.getOrNull()
                        updateSnapshot(detail.work.id) { copy(moviePlaybackOptions = options) }
                    }
                }
                is PlayarrResult.Failure -> {
                    _state.value = ExperienceLoad.Failed(
                        result.error.userMessageForExperience(PlayarrString.ErrorSubjectTitle),
                    )
                }
            }
        }
    }

    private fun updateSnapshot(workId: String, transform: ExperienceDetailSnapshot.() -> ExperienceDetailSnapshot) {
        val current = (_state.value as? ExperienceLoad.Ready)?.value ?: return
        if (current.detail.work.id != workId) return
        _state.value = ExperienceLoad.Ready(current.transform())
    }

    private suspend fun loadPlayarrSimilarWorks(work: Work): List<Work> = loadPlayarrSimilarWorks(api, work)

    /** Web "Ask again": forget the remembered resume answers, then reload the plan so Start/Resume asks again. */
    fun askResumeAgain(seriesWorkId: String) {
        viewModelScope.launch {
            runCatching { api.clearResumeChoices(seriesWorkId) }.getOrNull() ?: return@launch
            val plan = runCatching { api.getResumePlan(seriesWorkId) }.getOrNull() ?: return@launch
            updateSnapshot(seriesWorkId) { copy(resumePlan = plan) }
        }
    }

    /** Reports the option the viewer picked so declined gaps and rewatch answers are remembered. */
    fun recordResumeChoice(seriesWorkId: String, option: io.playarr.shared.data.model.ResumeOption) {
        viewModelScope.launch {
            val plan = runCatching {
                api.recordResumeChoice(
                    seriesWorkId,
                    io.playarr.shared.data.model.ResumeChoiceRequest(option.kind, option.episodeId),
                )
            }.getOrNull() ?: return@launch
            updateSnapshot(seriesWorkId) { copy(resumePlan = plan) }
        }
    }

    fun saveMoviePlaybackOptions(mediaFileId: String, request: UpdateMediaPlaybackPreferencesRequest) {
        viewModelScope.launch {
            val result = runCatching { api.updateMediaPlaybackOptions(mediaFileId, request) }
            result.onSuccess { options ->
                val current = (_state.value as? ExperienceLoad.Ready)?.value ?: return@onSuccess
                _state.value = ExperienceLoad.Ready(current.copy(moviePlaybackOptions = options))
                _message.value = ExperienceDetailMessage.PlaybackSettingsSaved
            }.onFailure {
                _message.value = ExperienceDetailMessage.Failure(
                    it.message?.takeIf(String::isNotBlank)?.let(PlayarrMessage::Dynamic)
                        ?: PlayarrMessage.Localized(PlayarrString.ErrorCouldNotSavePlaybackPreferences),
                )
            }
        }
    }

    fun clearMessage() {
        _message.value = null
    }

    fun selectSource(
        originalDetail: WorkDetail,
        requestedMediaFileId: String,
        choice: PlayarrWorkSourceChoice,
        onSelected: (PlayarrResolvedSourcePlayback) -> Unit,
    ) {
        if (_sourceSelection.value is PlayarrSourceSelection.Selecting) return
        viewModelScope.launch {
            _sourceSelection.value = PlayarrSourceSelection.Selecting(choice.serverUrl)
            runCatching {
                val sourceDetail = workSourceSelector.select(originalDetail.work.id, choice.serverUrl)
                resolvePlayarrSourcePlayback(originalDetail, sourceDetail, requestedMediaFileId)
                    ?: throw PlayarrMessageException(
                        PlayarrMessage.Localized(PlayarrString.ErrorSourceSelectedUnavailable),
                    )
            }.onSuccess {
                _sourceSelection.value = PlayarrSourceSelection.Idle
                onSelected(it)
            }.onFailure {
                _sourceSelection.value = PlayarrSourceSelection.Failed(
                    (it as? PlayarrMessageException)?.playarrMessage
                        ?: it.message?.takeIf(String::isNotBlank)?.let(PlayarrMessage::Dynamic)
                        ?: PlayarrMessage.Localized(PlayarrString.ErrorSourceUseFailed),
                )
            }
        }
    }

    fun clearSourceSelection() {
        _sourceSelection.value = PlayarrSourceSelection.Idle
    }
}

internal suspend fun loadPlayarrSimilarWorks(api: PlayarrApi, work: Work): List<Work> {
    val semantic = runCatching { api.getSimilarWorks(work.id, 20) }.getOrNull()
    if (!semantic.isNullOrEmpty()) return semantic.filterNot { it.id == work.id }
    val pages = if (work.genres.isNotEmpty()) {
        work.genres.take(3).map { genre ->
            runCatching {
                api.browseCatalog(genre = genre, availableOnly = true, limit = 100)
            }.getOrNull()
        }
    } else {
        listOf(
            runCatching {
                api.browseCatalog(kind = work.kind.wireName(), availableOnly = true, sort = "recent", limit = 100)
            }.getOrNull(),
        )
    }
    return pages.flatMap { it?.items.orEmpty() }
        .distinctBy(Work::id)
        .filterNot { it.id == work.id }
        .sortedByDescending { playarrRelatedWorkScore(work, it) }
        .take(20)
}

internal fun playarrRelatedWorkScore(target: Work, candidate: Work): Double {
    val targetGenres = target.genres.map { it.trim().lowercase() }.toSet()
    val sharedGenres = candidate.genres.count { it.trim().lowercase() in targetGenres }
    val sameKind = if (target.kind == candidate.kind) 1 else 0
    val targetYear = target.releaseDate?.atZone(java.time.ZoneOffset.UTC)?.year
    val candidateYear = candidate.releaseDate?.atZone(java.time.ZoneOffset.UTC)?.year
    val yearProximity = if (targetYear != null && candidateYear != null) {
        maxOf(0.0, 5.0 - kotlin.math.abs(targetYear - candidateYear) / 5.0)
    } else {
        0.0
    }
    return sharedGenres * 100.0 + sameKind * 10.0 + yearProximity
}

internal data class ExperienceDetailSnapshot(
    val detail: WorkDetail,
    val progressByMedia: Map<String, WatchProgress>,
    val credits: WorkCreditsResponse = WorkCreditsResponse(),
    val similarWorks: List<Work> = emptyList(),
    val movieChapters: List<MediaChapter> = emptyList(),
    val movieMetadata: MediaMetadata? = null,
    val moviePlaybackOptions: MediaPlaybackOptionsResponse? = null,
    /** Series only; null while loading or when the server cannot supply it. */
    val availabilityLag: io.playarr.shared.data.model.AvailabilityLag? = null,
    /** Series only; what Start/Resume should do. Null while loading or on an older server. */
    val resumePlan: io.playarr.shared.data.model.ResumePlan? = null,
)

internal sealed interface PlayarrSourceSelection {
    data object Idle : PlayarrSourceSelection
    data class Selecting(val serverUrl: String) : PlayarrSourceSelection
    data class Failed(val message: PlayarrMessage) : PlayarrSourceSelection
}

private data class PendingSourcePlayback(
    val mediaFileId: String,
    val title: String,
    val queueItems: List<PlayarrPlaybackQueueItem>,
    val startPositionMs: Long?,
    val launchSettings: PlayarrPlaybackLaunchSettings?,
)

@Composable
private fun ExperienceDetailScreen(
    workId: String,
    initialMediaFileId: String?,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    onBack: () -> Unit,
    onOpenWork: (String) -> Unit,
    onPlay: (String, List<PlayarrPlaybackQueueItem>, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    musicTransport: MusicInlineTransportState? = null,
    onIsMusicDetailChanged: (Boolean) -> Unit = {},
    viewModel: ExperienceDetailViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsState()
    val message by viewModel.message.collectAsState()
    val sourceChoices by viewModel.sourceChoices.collectAsState()
    val sourceSelection by viewModel.sourceSelection.collectAsState()
    var pendingSourcePlayback by remember(workId) { mutableStateOf<PendingSourcePlayback?>(null) }
    LaunchedEffect(workId) { viewModel.load(workId) }
    val liveInterest = remember(workId) { setOf(LiveTarget(LiveArea.Work, workId)) }
    LiveRefreshEffect(viewModel.liveBus, liveInterest, { viewModel.fetchStartedMs }, viewModel::refresh)
    when (val current = state) {
        // The header and Back stay up while the title loads or fails (owner decision Q4).
        ExperienceLoad.Loading -> PlayarrPageLayout(
            pageId = PlayarrPageId.Detail,
            header = playarrPageHeader(title = "", onBack = onBack, largeTitle = true),
            state = PlayarrPageState.Loading(playarrString(PlayarrString.DetailLoadingDetails)),
        ) {}
        is ExperienceLoad.Failed -> PlayarrPageLayout(
            pageId = PlayarrPageId.Detail,
            header = playarrPageHeader(title = "", onBack = onBack, largeTitle = true),
            state = playarrErrorState(current.message) { viewModel.load(workId) },
        ) {}
        is ExperienceLoad.Ready -> {
            val detail = current.value.detail
            val progressByMedia = current.value.progressByMedia
            val orderedItems = remember(detail) { detail.playarrPlaybackQueueItems() }
            val playInContext: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit =
                { mediaFileId, startPositionMs, launchSettings ->
                    val pending = PendingSourcePlayback(
                        mediaFileId,
                        orderedItems.firstOrNull { it.mediaFileId == mediaFileId }?.title ?: detail.work.title,
                        orderedItems,
                        startPositionMs,
                        launchSettings,
                    )
                    val choices = (sourceChoices as? ExperienceLoad.Ready)?.value
                    if (choices != null && choices.size <= 1) {
                        onPlay(mediaFileId, orderedItems, startPositionMs, launchSettings)
                    } else {
                        pendingSourcePlayback = pending
                    }
            }
            var pendingPlaylistTrackId by remember(detail.work.id) { mutableStateOf<String?>(null) }
            var addWorkToPlaylist by remember(detail.work.id) { mutableStateOf(false) }
            var pendingDownloadCandidates by remember(detail.work.id) { mutableStateOf<List<DownloadCandidate>?>(null) }
            val backFocusDown = remember(detail.work.id) { mutableStateOf<FocusRequester?>(null) }
            androidx.compose.runtime.CompositionLocalProvider(io.playarr.shared.designsystem.page.LocalPlayarrBackFocusDown provides backFocusDown) {
            PlayarrPageLayout(
                pageId = PlayarrPageId.Detail,
                // Web phone detail header: the back pill and the kind title only (live dom dump); the work title is a TV subtitle.
                header = playarrPageHeader(title = detail.work.kind.playarrPluralLabel(), onBack = onBack, subtitle = detail.work.title.takeIf { isTelevision }, largeTitle = true, countLine = true, backLabel = playarrString(PlayarrString.CommonBackToDestination, "destination" to detail.work.kind.playarrPluralLabel()), backAsButton = true),
                body = PlayarrPageBody.Bleed,
            ) {
            Box(Modifier.fillMaxSize()) {
                val artistChildren = detail.children as? WorkChildren.Artist
                LaunchedEffect(artistChildren != null) {
                    onIsMusicDetailChanged(artistChildren != null)
                }
                if (artistChildren != null) {
                    ExperienceMusicDetailContent(
                        detail = detail,
                        children = artistChildren,
                        progressByMedia = progressByMedia,
                        initialMediaFileId = initialMediaFileId,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        isTelevision = isTelevision,
                        canDownload = canDownload,
                        onPlay = { mediaFileId, albumId ->
                            val albumItems = playarrAlbumPlaybackQueueItems(orderedItems, albumId)
                            val choices = (sourceChoices as? ExperienceLoad.Ready)?.value
                            if (choices != null && choices.size <= 1) {
                                onPlay(mediaFileId, albumItems, null, null)
                            } else {
                                pendingSourcePlayback = PendingSourcePlayback(
                                    mediaFileId,
                                    albumItems.firstOrNull { it.mediaFileId == mediaFileId }?.title ?: detail.work.title,
                                    albumItems,
                                    null,
                                    null,
                                )
                            }
                        },
                        onAddToPlaylist = { trackId ->
                            pendingPlaylistTrackId = trackId
                            addWorkToPlaylist = true
                        },
                        onDownload = { candidates -> pendingDownloadCandidates = candidates },
                        musicTransport = musicTransport,
                    )
                } else if (detail.children == WorkChildren.Movie || detail.children is WorkChildren.Series) {
                    CompositionLocalProvider(LocalResumeAskAgain provides viewModel::askResumeAgain) {
                    ExperienceVideoDetailContent(
                        detail = detail,
                        progressByMedia = progressByMedia,
                        credits = current.value.credits,
                        similarWorks = current.value.similarWorks,
                        movieChapters = current.value.movieChapters,
                        movieMetadata = current.value.movieMetadata,
                        moviePlaybackOptions = current.value.moviePlaybackOptions,
                        availabilityLag = current.value.availabilityLag,
                        resumePlan = current.value.resumePlan,
                        onResumeChoice = { option -> viewModel.recordResumeChoice(detail.work.id, option) },
                        initialMediaFileId = initialMediaFileId,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        isTelevision = isTelevision,
                        canDownload = canDownload,
                        onOpenWork = onOpenWork,
                        onPlay = playInContext,
                        onSavePlaybackOptions = viewModel::saveMoviePlaybackOptions,
                        onAddToPlaylist = { leafId ->
                            pendingPlaylistTrackId = leafId
                            addWorkToPlaylist = true
                        },
                        onDownload = { candidates -> pendingDownloadCandidates = candidates },
                    )
                    }
                } else {
        HeroBackdropStack {
                    AuthenticatedArtwork(
                        work = detail.work,
                        kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.heroBackdrop(isTelevision, 0.55f, 0.48f),
                        heroStyle = true,
                        artWidth = 1920, // web WorkDetail: the backdrop is requested at 1920
                    )
                    Box(Modifier.fillMaxSize().heroScrim(isTelevision))
        }
                    if (isTelevision) {
                        Box(Modifier.fillMaxWidth(0.38f).fillMaxHeight().padding(start = playarrPageMetrics(true).start, top = tvHeroTop(), end = 24.dp), contentAlignment = Alignment.TopStart) { FeatureCopy(detail.work, true) }
                        Surface(
                            modifier = Modifier.fillMaxWidth(0.55f).fillMaxHeight(0.62f).align(Alignment.CenterEnd).padding(end = 52.dp),
                            color = WebSurfaceStrong.copy(alpha = 0.88f),
                            shape = RoundedCornerShape(2.dp),
                        ) {
                            DetailChildren(
                                detail, { mediaFileId -> playInContext(mediaFileId, null, null) },
                                { trackId -> pendingPlaylistTrackId = trackId; addWorkToPlaylist = true },
                                { candidates -> pendingDownloadCandidates = candidates },
                                canDownload,
                                PaddingValues(30.dp), scrollable = true,
                            )
                        }
                    } else {
                        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 250.dp, bottom = 108.dp)) {
                            item { FeatureCopy(detail.work) }
                            item { Spacer(Modifier.height(22.dp)) }
                            item {
                                DetailChildren(
                                    detail, { mediaFileId -> playInContext(mediaFileId, null, null) },
                                    { trackId -> pendingPlaylistTrackId = trackId; addWorkToPlaylist = true },
                                    { candidates -> pendingDownloadCandidates = candidates },
                                    canDownload,
                                    PaddingValues(0.dp), scrollable = false,
                                )
                            }
                        }
                    }
                }
                message?.let { currentMessage ->
                    val success = currentMessage == ExperienceDetailMessage.PlaybackSettingsSaved
                    val text = when (currentMessage) {
                        ExperienceDetailMessage.PlaybackSettingsSaved -> playarrString(PlayarrString.DetailPlaybackSaved)
                        is ExperienceDetailMessage.Failure -> playarrText(currentMessage.message)
                    }
                    Surface(
                        onClick = viewModel::clearMessage,
                        color = WebSurfaceStrong,
                        contentColor = if (success) WebAccent else MaterialTheme.colorScheme.error,
                        shape = RoundedCornerShape(12.dp),
                        shadowElevation = 16.dp,
                        modifier = Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(top = 18.dp),
                    ) {
                        Text(text, modifier = Modifier.padding(horizontal = 18.dp, vertical = 12.dp), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
            }
            }
            if (addWorkToPlaylist) {
                AddToPlaylistDialog(
                    workId = detail.work.id,
                    trackId = pendingPlaylistTrackId,
                    mediaType = if (detail.work.kind == WorkKind.Artist) io.playarr.shared.data.model.PlaylistMediaType.Audio else io.playarr.shared.data.model.PlaylistMediaType.Video,
                    onDismiss = { addWorkToPlaylist = false },
                )
            }
            pendingDownloadCandidates?.let { candidates ->
                DownloadOptionsSheet(candidates = candidates, onDismiss = { pendingDownloadCandidates = null })
            }
            pendingSourcePlayback?.let { pending ->
                LaunchedEffect(sourceChoices, pending) {
                    val choices = (sourceChoices as? ExperienceLoad.Ready)?.value ?: return@LaunchedEffect
                    if (choices.size <= 1) {
                        pendingSourcePlayback = null
                        onPlay(
                            pending.mediaFileId,
                            pending.queueItems,
                            pending.startPositionMs,
                            pending.launchSettings,
                        )
                    }
                }
                PlayarrServerChoiceDialog(
                    title = pending.title,
                    choices = sourceChoices,
                    selection = sourceSelection,
                    onCancel = {
                        pendingSourcePlayback = null
                        viewModel.clearSourceSelection()
                    },
                    onRetry = { viewModel.load(detail.work.id) },
                    onSelect = { choice ->
                        viewModel.selectSource(detail, pending.mediaFileId, choice) { resolved ->
                            pendingSourcePlayback = null
                            onPlay(
                                resolved.mediaFileId,
                                resolved.queueItems,
                                pending.startPositionMs,
                                pending.launchSettings.takeIf { choice.defaultSource },
                            )
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun PlayarrServerChoiceDialog(
    title: String,
    choices: ExperienceLoad<List<PlayarrWorkSourceChoice>>,
    selection: PlayarrSourceSelection,
    onCancel: () -> Unit,
    onRetry: () -> Unit,
    onSelect: (PlayarrWorkSourceChoice) -> Unit,
) {
    val firstChoiceFocus = remember { FocusRequester() }
    val rows = (choices as? ExperienceLoad.Ready)?.value.orEmpty()
    LaunchedEffect(rows) {
        if (rows.isNotEmpty()) runCatching { firstChoiceFocus.requestFocus() }
    }
    PlayarrPanel(
        onDismissRequest = onCancel,
        title = { Text(playarrString(PlayarrString.ServerChoiceWhere, "title" to title)) },
        text = {
            Column(
                Modifier.fillMaxWidth().height(360.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                when (choices) {
                    ExperienceLoad.Loading -> {
                        CircularProgressIndicator(color = WebAccent)
                        Text(playarrString(PlayarrString.ServerChoiceLoading), color = WebInkMuted)
                    }
                    is ExperienceLoad.Failed -> {
                        Text(playarrText(choices.message), color = MaterialTheme.colorScheme.error)
                        PlayarrButton(onClick = onRetry, variant = PlayarrButtonVariant.Secondary) { Text(playarrString(PlayarrString.CommonTryAgain)) }
                    }
                    is ExperienceLoad.Ready -> {
                        Text(
                            playarrString(PlayarrString.ServerChoiceAvailable, "count" to choices.value.size),
                            color = WebAccent,
                            fontSize = 11.sp,
                        )
                        Text(playarrString(PlayarrString.ServerChoiceChoose), color = WebInkMuted)
                        choices.value.forEachIndexed { index, choice ->
                            PlayarrButton(
                                onClick = { onSelect(choice) },
                                enabled = selection !is PlayarrSourceSelection.Selecting,
                                modifier = Modifier.fillMaxWidth().then(
                                    if (index == 0) Modifier.focusRequester(firstChoiceFocus) else Modifier,
                                ),
                                variant = PlayarrButtonVariant.Secondary,
                            ) {
                                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.Start) {
                                    Text(choice.label, fontWeight = FontWeight.SemiBold)
                                    Text(
                                        if ((selection as? PlayarrSourceSelection.Selecting)?.serverUrl == choice.serverUrl) {
                                            playarrString(PlayarrString.ServerChoiceConnecting)
                                        } else {
                                            choice.serverUrl
                                        },
                                        color = WebInkMuted,
                                        fontSize = 10.sp,
                                    )
                                }
                            }
                        }
                    }
                }
                if (selection is PlayarrSourceSelection.Failed) {
                    Text(playarrText(selection.message), color = MaterialTheme.colorScheme.error)
                }
            }
        },
        confirmButton = {},
        dismissButton = { PlayarrButton(onClick = onCancel, variant = PlayarrButtonVariant.Ghost) { Text(playarrString(PlayarrString.CommonCancel)) } },
    )
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun ExperienceVideoDetailContent(
    detail: WorkDetail,
    progressByMedia: Map<String, WatchProgress>,
    credits: WorkCreditsResponse,
    similarWorks: List<Work>,
    movieChapters: List<MediaChapter>,
    movieMetadata: MediaMetadata?,
    moviePlaybackOptions: MediaPlaybackOptionsResponse?,
    availabilityLag: io.playarr.shared.data.model.AvailabilityLag?,
    resumePlan: io.playarr.shared.data.model.ResumePlan?,
    onResumeChoice: (io.playarr.shared.data.model.ResumeOption) -> Unit,
    initialMediaFileId: String?,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    onOpenWork: (String) -> Unit,
    onPlay: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    onSavePlaybackOptions: (String, UpdateMediaPlaybackPreferencesRequest) -> Unit,
    onAddToPlaylist: (String?) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
) {
    val series = detail.children as? WorkChildren.Series
    val playableSeasons = remember(detail) {
        series?.let(::playarrPlayableSeasons).orEmpty()
    }
    val initialEpisode = remember(detail.work.id, initialMediaFileId) {
        playableSeasons.firstNotNullOfOrNull { season ->
            season.episodes.firstOrNull { it.mediaFileId == initialMediaFileId }
                ?.let { season.season.seasonNumber to it }
        }
    }
    // A series opens on its next item to play (the resume plan's episode that the Play button also uses, else S1E1),
    // unless the route names an episode. The selection is saved, so coming back from playback restores the last focus.
    val nextUp = remember(detail.work.id, playableSeasons, resumePlan) {
        if (series != null) playarrNextUpSelection(playableSeasons, resumePlan, detail.work.id) else null
    }
    var selectedSeasonNumber by rememberSaveable(detail.work.id, initialMediaFileId) {
        mutableStateOf(initialEpisode?.first ?: nextUp?.first ?: playableSeasons.firstOrNull()?.season?.seasonNumber)
    }
    val selectedSeason = playableSeasons.firstOrNull { it.season.seasonNumber == selectedSeasonNumber }
        ?: playableSeasons.firstOrNull()
    var selectedEpisodeId by rememberSaveable(detail.work.id, initialMediaFileId) {
        mutableStateOf(
            initialEpisode?.second?.episode?.id
                ?: nextUp?.second
                ?: selectedSeason?.episodes?.firstOrNull { it.mediaFileId != null }?.episode?.id,
        )
    }
    val playFocus = remember { FocusRequester() }
    val selectedEpisode = selectedSeason?.episodes
        ?.firstOrNull { it.episode.id == selectedEpisodeId && it.mediaFileId != null }
        ?: selectedSeason?.episodes?.firstOrNull { it.mediaFileId != null }
    val mediaFileId = detail.mediaFileId ?: selectedEpisode?.mediaFileId
    val activeProgress = mediaFileId?.let(progressByMedia::get)
    val posterUrl = detail.work.images.firstOrNull { it.kind == ImageKind.Poster }?.url
    val playerDefaults = LocalPlayarrDisplayPreferences.current.playerDefaults
    val movieLaunchSettings = moviePlaybackOptions?.let { resolvePlayarrPlaybackLaunchSettings(it, playerDefaults) }
    var playbackSettingsOpen by remember(mediaFileId) { mutableStateOf(false) }

    // Web waits for the resume plan before opening on its target; the plan arrives after first composition here, so follow
    // it until the viewer picks an episode themselves.
    var userPicked by rememberSaveable(detail.work.id, initialMediaFileId) { mutableStateOf(false) }
    LaunchedEffect(nextUp) {
        if (!userPicked && initialEpisode == null && nextUp != null) {
            selectedSeasonNumber = nextUp.first
            selectedEpisodeId = nextUp.second
        }
    }

    fun selectEpisode(episode: EpisodeDetail, seasonNumber: Int) {
        userPicked = true
        selectedSeasonNumber = seasonNumber
        selectedEpisodeId = episode.episode.id
    }

    Box(Modifier.fillMaxSize().background(WebSurface)) {
        HeroBackdropStack {
        if (!isTelevision) {
            // Web `.tv-detail`: key art 58% of the viewport tall (490 px), wash 72% (608 px).
            PhoneKeyArt(detail.work, serverUrl, accessToken, Modifier.fillMaxWidth().height(489.5.dp))
            PhoneStageWash(Modifier.fillMaxWidth().height(607.7.dp))
            // Web: the art is fully hidden under the header for the first 125 px and fades in by 200 px (measured on the live refs).
            Box(Modifier.fillMaxWidth().height(108.5.dp).background(Brush.verticalGradient(0f to WebSurface, 0.627f to WebSurface, 1f to Color.Transparent)))
        } else {
        AuthenticatedArtwork(
            work = detail.work,
            kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
            serverUrl = serverUrl,
            accessToken = accessToken,
            contentScale = ContentScale.Crop,
            modifier = Modifier.heroBackdrop(isTelevision, 0.55f, 0.48f),
            heroStyle = true,
            artWidth = 1920,
        )
        Box(
            Modifier.fillMaxSize().heroScrim(isTelevision),
        )
        }
        }
        ReportDetailSection(detail.work.kind)

        if (isTelevision) {
            Column(
                Modifier
                    .width(455.dp + playarrPageMetrics(true).start + 28.dp)
                    .fillMaxHeight()
                    .padding(start = playarrPageMetrics(true).start, top = tvHeroTop(), end = 28.dp)
                    // Web `.tv-detail-copy` has no height limit: a long title moves the pills down, it never squeezes them.
                    .wrapContentHeight(Alignment.Top, unbounded = true),
                verticalArrangement = Arrangement.spacedBy(0.dp),
            ) {
                VideoDetailCopy(
                    detail.work,
                    selectedSeason?.season?.seasonNumber,
                    selectedEpisode,
                    activeProgress,
                    movieMetadata?.durationMs,
                    true,
                    afterMeta = availabilityLag
                        ?.takeIf { it.averageSeconds != null }
                        ?.let { lag -> { PlayarrAvailabilityLagLine(lag, webTv = true) } },
                )
                VideoDetailActions(
                    work = detail.work,
                    episode = selectedEpisode,
                    mediaFileId = mediaFileId,
                    progress = activeProgress,
                    canDownload = canDownload,
                    posterUrl = posterUrl,
                    onPlay = onPlay,
                    launchSettings = movieLaunchSettings,
                    onPlaybackSettings = moviePlaybackOptions?.let { { playbackSettingsOpen = true } },
                    onAddToPlaylist = onAddToPlaylist,
                    onDownload = onDownload,
                    resumePlan = resumePlan,
                    onResumeChoice = onResumeChoice,
                    // A series opens on its next-up tile; movies still open on Play.
                    autoFocusPlay = series == null,
                    playFocus = playFocus,
                    television = true,
                    modifier = Modifier.padding(top = (if (selectedEpisode != null) 10.3.dp else 37.8.dp) + (if (LocalStageScale.current != 1f) (if (selectedEpisode != null) 6.dp else 9.dp) else 0.dp)),
                )
            }
            if (series != null) {
                SeriesEpisodeBrowser(
                    seasons = playableSeasons,
                    selectedEpisodeId = selectedEpisode?.episode?.id,
                    work = detail.work,
                    progressByMedia = progressByMedia,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = true,
                    canDownload = canDownload,
                    onSelect = ::selectEpisode,
                    onPlay = { mediaFileId -> onPlay(mediaFileId, null, null) },
                    onDownload = onDownload,
                    credits = credits,
                    similarWorks = similarWorks,
                    onOpenWork = onOpenWork,
                    focusEpisodeId = selectedEpisode?.episode?.id,
                    playFocus = playFocus,
                    modifier = Modifier
                        .fillMaxWidth(0.62f)
                        .fillMaxHeight()
                        .align(Alignment.CenterEnd),
                )
            } else if (mediaFileId != null) {
                val chapters = playarrDisplayedMovieChapters(movieChapters, movieMetadata?.durationMs ?: 0L)
                // Web `.tv-rail-surface`: the frosted panel (62% of the stage) behind the tracks, drawn only when there is a track.
                if (chapters.isNotEmpty() || credits.cast.isNotEmpty() || similarWorks.isNotEmpty()) {
                    Box(Modifier.width(1190.4.dp).fillMaxHeight().align(Alignment.CenterEnd).parityBox("container").background(webRailSurfaceBrush()))
                }
                MovieDetailBrowser(
                    workTitle = detail.work.title,
                    mediaFileId = mediaFileId,
                    chapters = chapters,
                    credits = credits,
                    similarWorks = similarWorks,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    isTelevision = true,
                    launchSettings = movieLaunchSettings,
                    onPlay = onPlay,
                    onOpenWork = onOpenWork,
                    playFocus = playFocus,
                    generatedChapters = movieChapters.isEmpty(),
                    modifier = Modifier
                        .width(1038.4.dp)
                        .fillMaxHeight()
                        .align(Alignment.CenterEnd),
                )
            }
        } else {
            // A focused chapter or episode tile scrolls clear of the bottom nav (112 dp of page padding) instead of settling under it.
            val detailDensity = LocalDensity.current
            val detailSpec = remember(detailDensity) { MinimalBringIntoViewSpec(0f, with(detailDensity) { 112.dp.toPx() }) }
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.foundation.gestures.LocalBringIntoViewSpec provides detailSpec) {
            PhoneVideoDetailBody(
                detail = detail,
                series = series,
                seasons = playableSeasons,
                selectedSeason = selectedSeason,
                selectedEpisode = selectedEpisode,
                mediaFileId = mediaFileId,
                progress = activeProgress,
                progressByMedia = progressByMedia,
                movieRuntimeMs = movieMetadata?.durationMs,
                chapters = playarrDisplayedMovieChapters(movieChapters, movieMetadata?.durationMs ?: 0L),
                generatedChapters = movieChapters.isEmpty(),
                credits = credits,
                similarWorks = similarWorks,
                availabilityLag = availabilityLag,
                resumePlan = resumePlan,
                onResumeChoice = onResumeChoice,
                canDownload = canDownload,
                posterUrl = posterUrl,
                launchSettings = movieLaunchSettings,
                onPlaybackSettings = moviePlaybackOptions?.let { { playbackSettingsOpen = true } },
                onPlay = onPlay,
                onAddToPlaylist = onAddToPlaylist,
                onDownload = onDownload,
                onOpenWork = onOpenWork,
                onSelectEpisode = ::selectEpisode,
                serverUrl = serverUrl,
                accessToken = accessToken,
            )
            }
        }
    }
    if (playbackSettingsOpen && mediaFileId != null && moviePlaybackOptions != null) {
        MoviePlaybackOptionsDialog(
            options = moviePlaybackOptions,
            onDismiss = { playbackSettingsOpen = false },
            onSave = { request ->
                onSavePlaybackOptions(mediaFileId, request)
                playbackSettingsOpen = false
            },
        )
    }
}

/** Web phone `.tv-detail` page: copy, action pills and the chapter or season rails, positioned as the web lays them out. */
@Composable
private fun PhoneVideoDetailBody(
    detail: WorkDetail,
    series: WorkChildren.Series?,
    seasons: List<SeasonDetail>,
    selectedSeason: SeasonDetail?,
    selectedEpisode: EpisodeDetail?,
    mediaFileId: String?,
    progress: WatchProgress?,
    progressByMedia: Map<String, WatchProgress>,
    movieRuntimeMs: Long?,
    chapters: List<MediaChapter>,
    generatedChapters: Boolean,
    credits: WorkCreditsResponse,
    similarWorks: List<Work>,
    availabilityLag: io.playarr.shared.data.model.AvailabilityLag?,
    resumePlan: io.playarr.shared.data.model.ResumePlan?,
    onResumeChoice: (io.playarr.shared.data.model.ResumeOption) -> Unit,
    canDownload: Boolean,
    posterUrl: String?,
    launchSettings: PlayarrPlaybackLaunchSettings?,
    onPlaybackSettings: (() -> Unit)?,
    onPlay: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    onAddToPlaylist: (String?) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    onOpenWork: (String) -> Unit,
    onSelectEpisode: (EpisodeDetail, Int) -> Unit,
    serverUrl: String,
    accessToken: String?,
) {
    val work = detail.work
    val language = LocalPlayarrLanguage.current
    val episode = selectedEpisode?.episode
    val seasonNumber = selectedSeason?.season?.seasonNumber
    val episodeCode = episode?.let { "S${(seasonNumber ?: 0).toString().padStart(2, '0')} · E${it.episodeNumber.toString().padStart(2, '0')}" }
    val dateFormat = remember(language) { PlayarrDateFormat("yMMMd", language.locale, java.time.ZoneOffset.UTC) }
    val metaItems = buildList {
        if (episode != null) {
            add(playarrString(PlayarrString.DetailSeasonNumber, "number" to (seasonNumber ?: 0)))
            add(episodeCode.orEmpty())
            episode.runtimeMinutes?.let { add(playarrString(PlayarrString.DetailRuntimeMinutes, "minutes" to it)) }
        } else {
            add(playarrString(PlayarrString.DetailKindMovie))
            if (movieRuntimeMs != null && movieRuntimeMs > 0L) add(formatPlayarrVideoRuntime(movieRuntimeMs, language))
        }
        playarrYearRange(work.releaseDate, work.endDate)?.let { add(it) }
        if (episode != null) {
            episode.airDate?.let { add(playarrString(PlayarrString.DetailAired, "date" to dateFormat.format(it))) }
        } else {
            work.releaseDate?.let { add(playarrString(PlayarrString.DetailReleased, "date" to dateFormat.format(it))) }
        }
        addAll(work.genres.take(3))
    }.filter(String::isNotBlank)
    val synopsis = episode?.overview?.takeIf(String::isNotBlank)
        ?: work.overview?.takeIf(String::isNotBlank)
        ?: playarrString(if (episode == null) PlayarrString.DetailNoSynopsis else PlayarrString.DetailNoEpisodeSynopsis)
    // Web: the copy block starts 375 px down (kicker top) and the page scrolls under the fixed key art. A plain scrolling column
    // (two blocks, nothing to lazy-load) so the page surface has its real full height.
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
      Column(Modifier.fillMaxWidth().padding(top = 351.dp + webPhoneInsets().asPaddingValues().calculateTopPadding(), bottom = 82.dp)) {
        run {
            Column(Modifier.padding(horizontal = 16.dp)) {
                Text(
                    (episodeCode ?: work.genres.firstOrNull() ?: work.kind.playarrSingularLabel()).uppercase(language.locale),
                    color = PlayarrWebTheme.palette.brandInk, fontSize = 10.56.sp, lineHeight = 15.84.sp, fontWeight = FontWeight(820), letterSpacing = 0.8448.sp, style = WebTextStyle,
                    modifier = Modifier,
                )
                Spacer(Modifier.height(10.dp))
                // The 36.66 px line box is shorter than the 39 px glyphs (Chromium floors the negative half leading, see PlayarrWebText): pin the box height, the text is placed by that line box, not shifted by a constant. Compose grows
                // the box to the font height, so pin the height and lift the text the way CSS centres it.
                // Web phone `.tv-detail-title`: max-width 12ch, so a long title wraps to a second 36.66 px line (the stage-scaled tablet keeps one line).
                val phoneTitle = LocalStageScale.current == 1f
                val titleStyle = WebTextStyle.merge(androidx.compose.ui.text.TextStyle(fontSize = 39.sp, fontWeight = FontWeight(560)))
                val measurer = androidx.compose.ui.text.rememberTextMeasurer()
                val density = LocalDensity.current
                val titleMaxPx = measurer.measure("0", titleStyle).size.width * 12
                val titleMax = with(density) { titleMaxPx.toDp() }
                val spacedTitleStyle = titleStyle.merge(androidx.compose.ui.text.TextStyle(letterSpacing = (-2.808).sp))
                val shownTitle = remember(work.title, titleMaxPx, phoneTitle) {
                    if (!phoneTitle) work.title
                    else balanceTitleWrap(work.title, titleMaxPx) { measurer.measure(it, spacedTitleStyle).size.width }
                }
                var titleLines by remember(work.title) { mutableStateOf(1) }
                Box(Modifier.height((webLayoutUnit(36.66f) * titleLines).dp).wrapContentHeight(align = Alignment.Top, unbounded = true)) {
                    Text(
                        shownTitle, color = WebInk, fontSize = 39.sp, lineHeight = 36.66.sp, fontWeight = FontWeight(560), letterSpacing = (-2.808).sp,
                        style = WebTextStyle, maxLines = if (phoneTitle) 2 else 1, overflow = TextOverflow.Ellipsis,
                        onTextLayout = { titleLines = it.lineCount },
                        modifier = (if (phoneTitle) Modifier.widthIn(max = titleMax) else Modifier).semantics { heading() },
                    )
                }
                if (episode != null) {
                    Spacer(Modifier.height(8.dp))
                    Text(
                        episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to episode.episodeNumber),
                        color = WebInkSoft, fontSize = 14.4.sp, lineHeight = 16.56.sp, fontWeight = FontWeight(570), letterSpacing = (-0.504).sp,
                        style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.semantics { heading() },
                    )
                }
                Spacer(Modifier.height(12.dp)) // .tv-detail-meta margin-top: 12px
                FlowRow(Modifier, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    metaItems.forEachIndexed { index, item ->
                        Text(
                            item, color = if (index == 0) WebInkSoft else PlayarrWebTheme.palette.phoneInkMuted, fontSize = 10.24.sp, lineHeight = 15.36.sp,
                            fontWeight = if (index == 0) FontWeight(680) else FontWeight.Normal, style = WebTextStyle, maxLines = 1, modifier = Modifier,
                        )
                    }
                }
                // Web draws the note only once the lag is known; with no samples it draws nothing.
                if (series != null && availabilityLag?.averageSeconds != null) {
                    Spacer(Modifier.height(5.2.dp))
                    Text(
                        playarrString(PlayarrString.AvailabilityLagUsually, "duration" to calendarLagText(availabilityLag.averageSeconds!!)),
                        color = WebInk, fontSize = 16.sp, lineHeight = 24.sp, fontWeight = FontWeight(640), style = WebTextStyle,
                    )
                    Spacer(Modifier.height(10.dp))
                } else {
                    Spacer(Modifier.height(10.dp))
                }
                WebClampedText(synopsis, color = PlayarrWebTheme.palette.phoneInkMuted, fontSize = 11.52.sp, lineHeight = 16.704.sp, fontWeight = FontWeight.Normal, style = WebTextStyle, maxLines = 3, modifier = Modifier, minLines = if (episode != null) 3 else 1)
                Spacer(Modifier.height(14.dp))
                PhoneDetailActions(
                    work = work, episode = selectedEpisode, mediaFileId = mediaFileId, progress = progress, canDownload = canDownload,
                    posterUrl = posterUrl, launchSettings = launchSettings, onPlaybackSettings = onPlaybackSettings, onPlay = onPlay,
                    onAddToPlaylist = onAddToPlaylist, onDownload = onDownload, resumePlan = resumePlan, onResumeChoice = onResumeChoice,
                )
            }
        }
        run {
            Column(
                Modifier.padding(top = 30.33.dp).fillMaxWidth().then(if (webIsDark) Modifier.parityBox("container").background(webRailSurfaceBrush()) else Modifier),
            ) {
                if (series != null) {
                    seasons.forEach { season ->
                        PhoneDetailRail(
                            title = season.season.title ?: playarrString(PlayarrString.DetailSeasonNumber, "number" to season.season.seasonNumber),
                            subtitle = playarrString(PlayarrString.DetailEpisodeCount, "count" to season.episodes.size),
                            action = if (canDownload) ({
                                val candidates = season.episodes.mapNotNull { ep ->
                                    ep.mediaFileId?.let {
                                        DownloadCandidate(it, work.id, ep.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to ep.episode.episodeNumber), work.title, posterUrl, "episode")
                                    }
                                }
                                Box(
                                    Modifier.size(36.dp).clip(CircleShape).clickable(enabled = candidates.isNotEmpty()) { onDownload(candidates) },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(PlayarrWebIcons.Downloads, contentDescription = playarrString(PlayarrString.DetailDownloadButton), tint = WebInkMuted, modifier = Modifier.size(13.dp))
                                }
                            }) else null,
                        ) {
                            items(season.episodes, key = { it.episode.id }) { ep ->
                                val episodeTitle = ep.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to ep.episode.episodeNumber)
                                EpisodeDetailCard(
                                    episode = ep,
                                    seasonNumber = season.season.seasonNumber,
                                    work = work,
                                    progress = ep.mediaFileId?.let(progressByMedia::get),
                                    serverUrl = serverUrl,
                                    accessToken = accessToken,
                                    selected = ep.episode.id == selectedEpisode?.episode?.id,
                                    isTelevision = false,
                                    onSelect = { onSelectEpisode(ep, season.season.seasonNumber) },
                                    onPlay = {
                                        onSelectEpisode(ep, season.season.seasonNumber)
                                        ep.mediaFileId?.let { onPlay(it, null, null) }
                                    },
                                    // Web's episode menu offers Download; a long press downloads this one episode.
                                    onLongPress = if (canDownload && ep.mediaFileId != null) ({
                                        onDownload(listOf(DownloadCandidate(ep.mediaFileId!!, work.id, episodeTitle, work.title, posterUrl, "episode")))
                                    }) else null,
                                )
                            }
                        }
                    }
                } else if (mediaFileId != null && chapters.isNotEmpty()) {
                    PhoneDetailRail(
                        title = playarrString(PlayarrString.DetailChapters),
                        subtitle = playarrString(
                            if (generatedChapters) PlayarrString.DetailSceneMarkersCount else PlayarrString.DetailChaptersCount,
                            "count" to chapters.size,
                        ),
                    ) {
                        items(chapters, key = MediaChapter::index) { chapter ->
                            PhoneChapterCard(chapter, work.title, mediaFileId, serverUrl, accessToken) { onPlay(mediaFileId, chapter.startMs, launchSettings) }
                        }
                    }
                }
                if (credits.cast.isNotEmpty()) Box(Modifier.padding(vertical = 16.dp)) { DetailCreditsRail(credits.cast, pageInset = 16.dp) }
                if (similarWorks.isNotEmpty()) Box(Modifier.padding(vertical = 16.dp)) { SimilarWorksRail(similarWorks, serverUrl, accessToken, onOpenWork, pageInset = 16.dp) }
            }
        }
    }
    }
}

/** Web phone rail heading (24 px title, 10.56 px count) above a row of 179.4 px cards 12 px apart. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun PhoneDetailRail(
    title: String,
    subtitle: String,
    action: (@Composable () -> Unit)? = null,
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    Column(Modifier.fillMaxWidth().padding(top = 21.3.dp, bottom = 20.dp)) {
        Box(Modifier.fillMaxWidth().height(24.dp)) {
            Text(
                title, color = WebInk, fontSize = 16.sp, lineHeight = 24.sp, fontWeight = FontWeight(610), letterSpacing = (-0.48).sp,
                style = WebTextStyle, maxLines = 1, modifier = Modifier.padding(start = 16.dp).semantics { heading() },
            )
            // Web `.tv-season-download`: an icon-only button on the heading line (it overflows the 24 px line, as in CSS).
            if (action != null) {
                Box(Modifier.align(Alignment.CenterEnd).padding(end = 9.dp).wrapContentSize(unbounded = true).offset(y = 1.dp)) { action() }
            }
        }
        Text(
            subtitle, color = WebInkMuted, fontSize = 10.56.sp, lineHeight = 15.84.sp, style = WebTextStyle, maxLines = 1,
            modifier = Modifier.padding(start = 16.dp, top = 4.dp),
        )
        Spacer(Modifier.height(8.dp))
        // Web `--tv-track-shadow-end` (48 px) after the last tile, kept clear when a focused tile scrolls into view.
        val railDensity = LocalDensity.current
        val railSpec = remember(railDensity) { MinimalBringIntoViewSpec(with(railDensity) { 16.dp.toPx() }, with(railDensity) { 48.dp.toPx() }) }
        androidx.compose.runtime.CompositionLocalProvider(androidx.compose.foundation.gestures.LocalBringIntoViewSpec provides railSpec) {
        LazyRow(
            modifier = Modifier.fillMaxWidth(),
            contentPadding = PaddingValues(start = 16.dp, end = 48.dp, top = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            content = content,
        )
        }
    }
}

@Composable
private fun PhoneChapterCard(chapter: MediaChapter, workTitle: String, mediaFileId: String, serverUrl: String, accessToken: String?, onClick: () -> Unit) {
    val playName = playarrString(PlayarrString.DetailPlayTitleFrom, "title" to workTitle, "position" to playarrString(PlayarrString.DetailChapterNumber, "number" to chapter.index + 1))
    Column(Modifier.width(179.4.dp).clickable(onClick = onClick).semantics { contentDescription = playName; role = Role.Button }) {
        PhoneEpisodeArt(
            badge = {
                Text(
                    (chapter.index + 1).toString().padStart(2, '0'), color = Color.White, fontSize = 12.8.sp, lineHeight = 19.2.sp,
                    fontWeight = FontWeight(560), style = WebTextStyle, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 11.5.dp, bottom = 8.7.dp),
                )
            },
        ) {
            AuthenticatedMediaThumbnail(
                mediaFileId = mediaFileId, serverUrl = serverUrl, accessToken = accessToken, contentDescription = "",
                positionMs = chapter.startMs,
                fallbackLabel = chapter.title ?: playarrString(PlayarrString.DetailChapterNumber, "number" to chapter.index + 1),
                modifier = Modifier.fillMaxSize(),
            )
        }
        Row(Modifier.padding(top = 11.5.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.8.dp)) {
            Text(formatPlayarrPlayerTime(chapter.startMs), color = WebInkMuted, fontSize = 9.92.sp, lineHeight = 14.88.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
            Text(
                chapter.title ?: playarrString(PlayarrString.DetailChapterNumber, "number" to chapter.index + 1),
                color = WebInk, fontSize = 12.48.sp, lineHeight = 18.72.sp, fontWeight = FontWeight(610), letterSpacing = (-0.1872).sp,
                style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier,
            )
        }
    }
}

/** Web phone detail actions: Download, Playback and Play pills (a film) or Start and watchlist (a series). */
@Composable
private fun PhoneDetailActions(
    work: Work,
    episode: EpisodeDetail?,
    mediaFileId: String?,
    progress: WatchProgress?,
    canDownload: Boolean,
    posterUrl: String?,
    launchSettings: PlayarrPlaybackLaunchSettings?,
    onPlaybackSettings: (() -> Unit)?,
    onPlay: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    onAddToPlaylist: (String?) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    resumePlan: io.playarr.shared.data.model.ResumePlan?,
    onResumeChoice: (io.playarr.shared.data.model.ResumeOption) -> Unit,
) {
    if (mediaFileId == null) {
        Text(playarrString(PlayarrString.DetailNoPlayableMedia), color = WebInkMuted)
        return
    }
    val title = episode?.episode?.title
        ?: episode?.let { playarrString(PlayarrString.DetailEpisodeNumber, "number" to it.episode.episodeNumber) }
        ?: work.title
    val smartPlan = resumePlan?.takeIf { work.kind == WorkKind.Series && it.target != null }
    var chooserOpen by remember(work.id) { mutableStateOf(false) }
    if (smartPlan != null && chooserOpen) {
        PlayarrResumeChooserDialog(
            plan = smartPlan, seriesTitle = work.title, onDismiss = { chooserOpen = false },
            onSelect = { option -> chooserOpen = false; onResumeChoice(option); onPlay(option.mediaFileId, null, null) },
        )
    }
    val playLabel = when {
        smartPlan != null -> playarrString(smartPlan.buttonLabel())
        progress?.state == WatchState.PartWatched -> playarrString(PlayarrString.DetailResumeFrom, "position" to formatPlayarrPlayerTime(progress.positionMs))
        else -> playarrString(PlayarrString.DetailPlay)
    }
    val onPlayClick = {
        val target = smartPlan?.target
        when {
            smartPlan != null && smartPlan.isStacked -> chooserOpen = true
            target != null -> onPlay(target.mediaFileId, null, null)
            else -> onPlay(mediaFileId, null, launchSettings)
        }
    }
    val downloadCandidate = DownloadCandidate(mediaFileId, work.id, title, work.title, posterUrl, if (episode == null) "movie" else "episode")
    val pillColor = WebSurfaceStrong.copy(alpha = 0.72f)
    val series = episode != null
    // Down from Back lands on the first pill (web action-row order); compose focus search skips the list from the header.
    val firstPill = remember { FocusRequester() }
    val backDown = io.playarr.shared.designsystem.page.LocalPlayarrBackFocusDown.current
    androidx.compose.runtime.DisposableEffect(firstPill, backDown) {
        backDown?.value = firstPill
        onDispose { if (backDown?.value === firstPill) backDown.value = null }
    }
    if (series) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            // Series: the primary Start pill grows to fill the row, the watchlist pill follows.
            PhonePill(
                onClick = onPlayClick, container = WebInk, fill = true, exportRole = if (series) "button" else "link", exportLabel = "$playLabel ${work.title}",
                shadow = WebShadow(18.dp, 46.dp, Color(0xFF382621).copy(alpha = 0.18f)),
                modifier = Modifier.weight(1f).focusRequester(firstPill),
            ) {
                Text("▶", color = WebBackground, fontSize = 9.52.sp, lineHeight = 14.28.sp, style = WebTextStyle, modifier = Modifier)
                Spacer(Modifier.width(10.dp))
                Text(playLabel, color = WebBackground, fontSize = 11.2.sp, lineHeight = 16.8.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
            }
            WatchlistToggleButton(work, webPhone = true)
            PhonePill(onClick = { onAddToPlaylist(episode?.episode?.id) }, container = pillColor, exportLabel = "+ Add to Playlist") {
                Text("+", color = PlayarrWebTheme.palette.brandInk, fontSize = 9.2.sp, lineHeight = 13.8.sp, style = WebTextStyle, modifier = Modifier)
                Spacer(Modifier.width(7.6.dp))
                Text(playarrString(PlayarrString.ContextAddToPlaylist), color = WebInk, fontSize = 8.sp, lineHeight = 12.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
            }
        }
        return
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        run {
            if (canDownload) {
                PhonePill(onClick = { onDownload(listOf(downloadCandidate)) }, container = pillColor, width = 104.dp, exportLabel = "Download $title", modifier = Modifier.focusRequester(firstPill)) {
                    Text("⇩", color = PlayarrWebTheme.palette.brandInk, fontSize = 9.2.sp, lineHeight = 13.8.sp, style = WebTextStyle, modifier = Modifier)
                    Spacer(Modifier.width(10.dp))
                    Text(playarrString(PlayarrString.DetailDownloadButton), color = WebInk, fontSize = 8.sp, lineHeight = 12.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
                }
            }
            onPlaybackSettings?.let { open ->
                PhonePill(onClick = open, container = pillColor, width = 119.dp, exportLabel = "Playback settings for $title", modifier = if (canDownload) Modifier else Modifier.focusRequester(firstPill)) {
                    Text("☷", color = PlayarrWebTheme.palette.brandInk, fontSize = 12.88.sp, lineHeight = 19.32.sp, style = WebTextStyle, modifier = Modifier)
                    Spacer(Modifier.width(10.dp))
                    Text(playarrString(PlayarrString.DetailPlayback), color = WebInk, fontSize = 11.2.sp, lineHeight = 16.8.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
                }
            }
            // Web phone `.tv-detail-play`: the ink pill (no hover scale on touch) that fills what is left of the first row;
            // a long label such as "Resume from 0:02" wraps to two lines inside it.
            PhonePill(
                onClick = onPlayClick, container = WebInk, width = 118.5.dp, exportRole = if (series) "button" else "link", exportLabel = "$playLabel ${work.title}",
                shadow = WebShadow(18.dp, 46.dp, Color(0xFF382621).copy(alpha = 0.18f)),
                modifier = if (canDownload || onPlaybackSettings != null) Modifier else Modifier.focusRequester(firstPill),
            ) {
                Text("▶", color = WebBackground, fontSize = 9.52.sp, lineHeight = 14.28.sp, style = WebTextStyle, modifier = Modifier)
                Spacer(Modifier.width(10.dp))
                Text(playLabel, color = WebBackground, fontSize = 11.2.sp, lineHeight = 16.8.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 2, modifier = Modifier)
            }
            WatchlistToggleButton(work, webPhone = true)
            PhonePill(onClick = { onAddToPlaylist(episode?.episode?.id) }, container = pillColor, exportLabel = "+ Add to Playlist") {
                Text("+", color = PlayarrWebTheme.palette.brandInk, fontSize = 9.2.sp, lineHeight = 13.8.sp, style = WebTextStyle, modifier = Modifier)
                Spacer(Modifier.width(7.6.dp))
                Text(playarrString(PlayarrString.ContextAddToPlaylist), color = WebInk, fontSize = 8.sp, lineHeight = 12.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
            }
        }
    }
}

@Composable
private fun VideoDetailCopy(
    work: Work,
    seasonNumber: Int?,
    episode: EpisodeDetail?,
    progress: WatchProgress?,
    movieRuntimeMs: Long?,
    isTelevision: Boolean,
    /** Television: drawn between the meta chips and the synopsis (web puts the availability note there). */
    afterMeta: (@Composable () -> Unit)? = null,
) {
    val language = LocalPlayarrLanguage.current
    val episodeNumber = episode?.episode?.episodeNumber
    // Web `yearRangeLabel`: "2011", or "2011–2019" for an ended series that closed in a later year.
    val year = playarrYearRange(work.releaseDate, work.endDate)
    if (isTelevision) {
        // Web `.tv-detail-copy` (455 dp column at y 259.2): kicker, 9ch title, meta chips, synopsis.
        val dateFormat = PlayarrDateFormat("yMMMd", language.locale, java.time.ZoneOffset.UTC)
        val seasonLabel = playarrString(PlayarrString.DetailSeasonNumber, "number" to (seasonNumber ?: 0))
        val chips = buildList {
            add(if (episodeNumber != null) seasonLabel else playarrString(PlayarrString.DetailKindMovie))
            if (episodeNumber != null) add("S${seasonNumber.toString().padStart(2, '0')} \u00B7 E${episodeNumber.toString().padStart(2, '0')}")
            episode?.episode?.runtimeMinutes?.let { add(playarrString(PlayarrString.DetailRuntimeMinutes, "minutes" to it)) }
            if (episode == null && movieRuntimeMs != null && movieRuntimeMs > 0L) add(formatPlayarrVideoRuntime(movieRuntimeMs, language))
            year?.let { add(it.toString()) }
            val airDate = episode?.episode?.airDate
            when {
                airDate != null -> add(playarrString(PlayarrString.DetailAired, "date" to dateFormat.format(airDate)))
                work.releaseDate != null -> add(
                    playarrString(
                        if (episodeNumber != null) PlayarrString.DetailPremiered else PlayarrString.DetailReleased,
                        "date" to dateFormat.format(work.releaseDate!!),
                    ),
                )
                else -> add(playarrString(PlayarrString.DetailAdded, "date" to dateFormat.format(work.addedAt)))
            }
            addAll(work.genres.take(3))
        }.filter(String::isNotBlank)
        Column(Modifier.width(455.dp)) {
            Text(
                if (episodeNumber != null) {
                    "S${seasonNumber.toString().padStart(2, '0')} \u00B7 E${episodeNumber.toString().padStart(2, '0')}"
                } else {
                    (work.genres.firstOrNull() ?: work.kind.playarrSingularLabel()).uppercase(language.locale)
                },
                color = PlayarrWebTheme.palette.brandInk,
                fontSize = 12.288.sp,
                fontWeight = FontWeight(820),
                letterSpacing = 0.983.sp,
                lineHeight = 18.432.sp,
                modifier = if (episodeNumber != null) Modifier else Modifier,
            )
            WebHeroTitle(work.title, Modifier.padding(top = 25.9.dp + (if (LocalStageScale.current != 1f) 3.7.dp else 0.dp)))
            episode?.episode?.title?.let { title ->
                Text(
                    title,
                    color = WebInkSoft,
                    fontSize = 21.sp,
                    fontWeight = FontWeight(570),
                    letterSpacing = (-0.739).sp,
                    modifier = Modifier.padding(top = 17.dp + (if (LocalStageScale.current != 1f) 2.3.dp else 0.dp)).semantics { heading() },
                )
            }
            androidx.compose.foundation.layout.FlowRow(
                modifier = Modifier.padding(top = 26.dp),
                // 13.6 css px between chips; each chip's width is rounded up to a pixel, so the drift is cancelled by a gap 0.5 px shorter.
                horizontalArrangement = io.playarr.shared.designsystem.page.FractionalSpacedArrangement(13.1.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                chips.forEachIndexed { index, item ->
                    Text(
                        item,
                        modifier = Modifier,
                        color = if (index == 0) WebInkSoft else WebInkMuted,
                        // Web `.tv-detail-meta`: clamp(7.68, 0.55 vw, 10.88) css px (10.56 at 1920).
                        fontSize = webVw(7.68f, 0.55f, 10.88f).value.sp,
                        lineHeight = (webVw(7.68f, 0.55f, 10.88f).value * 1.5f).sp,
                        fontWeight = if (index == 0) FontWeight(680) else FontWeight.Normal,
                    )
                }
            }
            afterMeta?.let { Box(Modifier.padding(top = 5.5.dp)) { it() } }
            Text(
                episode?.episode?.overview?.takeIf(String::isNotBlank)
                    ?: work.overview?.takeIf(String::isNotBlank)
                    ?: playarrString(
                        if (episode == null) PlayarrString.DetailNoSynopsis else PlayarrString.DetailNoEpisodeSynopsis,
                    ),
                color = WebInkMuted,
                // Web `.tv-detail-synopsis`: clamp(9.28, 0.67 vw, 13.44) css px, line height 1.58 (12.864 / 20.325 at 1920).
                fontSize = webVw(9.28f, 0.67f, 13.44f).value.sp,
                                lineHeight = (webVw(9.28f, 0.67f, 13.44f).value * 1.58f).sp,
                maxLines = 5,
                overflow = TextOverflow.Ellipsis,
                // Tablet web measured at 1280 x 800 for series episodes: the synopsis is 3 dp lower and 347 dp wide (the actions row below keeps its place).
                modifier = Modifier.padding(top = (if (episode != null) 21.7.dp else 22.7.dp) + (if (LocalStageScale.current != 1f && episode != null) 3.dp else 0.dp)).widthIn(max = if (LocalStageScale.current != 1f && episode != null) 347.dp else 324.dp),
            )
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        // Web `.tv-detail-kicker`: 12px / 820 / .08em, accent.
        Text(
            if (episodeNumber != null) {
                "S${seasonNumber.toString().padStart(2, '0')} · E${episodeNumber.toString().padStart(2, '0')}"
            } else {
                (work.genres.firstOrNull() ?: work.kind.playarrSingularLabel()).uppercase(language.locale)
            },
            color = WebKicker,
            fontSize = 12.sp,
            fontWeight = FontWeight(820),
            letterSpacing = 1.sp,
        )
        // Web detail h1: 69px, 0.9 line height, -0.072em tracking, weight 560.
        Text(
            work.title,
            color = WebInk,
            fontSize = if (isTelevision) 69.sp else 38.sp,
            lineHeight = if (isTelevision) 62.sp else 38.sp,
            fontWeight = FontWeight(560),
            letterSpacing = if (isTelevision) (-5).sp else (-1.5).sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        episode?.episode?.title?.let { title ->
            Text(
                title,
                color = WebInkSoft,
                fontSize = if (isTelevision) 21.sp else 18.sp,
                fontWeight = FontWeight(570),
                letterSpacing = (-0.7).sp,
            )
        }
        // Web `.tv-detail-meta`: first chip Ink Soft / 680, the rest muted, 0.85rem apart, no separators.
        val metaItems = buildList {
            if (episodeNumber != null) {
                add(playarrString(PlayarrString.DetailSeasonNumber, "number" to (seasonNumber ?: 0)))
                add("S${seasonNumber.toString().padStart(2, '0')} · E${episodeNumber.toString().padStart(2, '0')}")
            }
            episode?.episode?.runtimeMinutes?.let {
                add(playarrString(PlayarrString.DetailRuntimeMinutes, "minutes" to it))
            }
            if (episode == null && movieRuntimeMs != null && movieRuntimeMs > 0L) {
                add(formatPlayarrVideoRuntime(movieRuntimeMs, language))
            }
            year?.let { add(it.toString()) }
            episode?.episode?.airDate?.let {
                val date = PlayarrDateFormat("yMMMd", language.locale, java.time.ZoneOffset.UTC).format(it)
                add(playarrString(PlayarrString.DetailAired, "date" to date))
            }
            if (episodeNumber != null) addAll(work.genres.take(1)) else add(work.genres.take(3).joinToString(" · "))
        }.filter(String::isNotBlank)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            metaItems.forEachIndexed { index, item ->
                Text(
                    item,
                    color = if (index == 0) WebInkSoft else WebInkMuted,
                    fontSize = 11.sp,
                    fontWeight = if (index == 0) FontWeight(680) else FontWeight.Normal,
                )
            }
        }
        Text(
            episode?.episode?.overview?.takeIf(String::isNotBlank)
                ?: work.overview?.takeIf(String::isNotBlank)
                ?: playarrString(
                    if (episode == null) PlayarrString.DetailNoSynopsis else PlayarrString.DetailNoEpisodeSynopsis,
                ),
            color = WebInkSoft,
            fontSize = 13.sp,
            lineHeight = 20.sp,
            maxLines = if (isTelevision) 5 else 7,
            overflow = TextOverflow.Ellipsis,
        )
        if (progress?.state == WatchState.PartWatched && progress.durationMs > 0L) {
            Text(
                playarrString(
                    PlayarrString.DetailResumeFrom,
                    "position" to formatPlayarrPlayerTime(progress.positionMs),
                ),
                color = WebInkSoft,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
            )
        }
    }
}

internal fun formatPlayarrVideoRuntime(runtimeMs: Long, language: PlayarrLanguageState): String {
    val totalMinutes = maxOf(
        1,
        kotlin.math.floor(runtimeMs.coerceAtLeast(0L) / 60_000.0 + 0.5).toInt(),
    )
    val hours = totalMinutes / 60
    val minutes = totalMinutes % 60
    val key = when {
        hours <= 0 -> PlayarrString.DetailRuntimeMinutes
        minutes == 0 -> PlayarrString.DetailRuntimeHours
        else -> PlayarrString.DetailRuntimeHoursMinutes
    }
    return language.text(key, mapOf("hours" to hours, "minutes" to minutes))
}

@Composable
private fun VideoDetailActions(
    work: Work,
    episode: EpisodeDetail?,
    mediaFileId: String?,
    progress: WatchProgress?,
    canDownload: Boolean,
    posterUrl: String?,
    launchSettings: PlayarrPlaybackLaunchSettings?,
    onPlaybackSettings: (() -> Unit)?,
    onPlay: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    onAddToPlaylist: (String?) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    resumePlan: io.playarr.shared.data.model.ResumePlan? = null,
    onResumeChoice: (io.playarr.shared.data.model.ResumeOption) -> Unit = {},
    autoFocusPlay: Boolean = false,
    /** The Play pill's focus requester when the page needs to focus it (LEFT from the first episode tile). */
    playFocus: FocusRequester? = null,
    /** Television: the web `.tv-detail-actions` pills instead of the shared buttons. */
    television: Boolean = false,
    modifier: Modifier = Modifier,
) {
    if (mediaFileId == null) {
        Text(playarrString(PlayarrString.DetailNoPlayableMedia), color = WebInkMuted)
        return
    }
    // Television: start D-pad focus on Play (as Playarr Web does) instead of the
    // first focusable item in the navigation rail.
    val ownPlayFocus = remember { FocusRequester() }
    val playFocus = playFocus ?: ownPlayFocus
    LaunchedEffect(mediaFileId, autoFocusPlay) {
        if (autoFocusPlay) runCatching { playFocus.requestFocus() }
    }
    val title = episode?.episode?.title
        ?: episode?.let {
            playarrString(PlayarrString.DetailEpisodeNumber, "number" to it.episode.episodeNumber)
        }
        ?: work.title
    // Series: the primary button is the server's smart Start/Resume.
    val smartPlan = resumePlan?.takeIf { work.kind == WorkKind.Series && it.target != null }
    var chooserOpen by remember(work.id) { mutableStateOf(false) }
    val smartDescription = smartPlan?.let { playarrString(it.buttonTitle(), "title" to work.title) }
    if (smartPlan != null && chooserOpen) {
        PlayarrResumeChooserDialog(
            plan = smartPlan,
            seriesTitle = work.title,
            onDismiss = { chooserOpen = false },
            onSelect = { option ->
                chooserOpen = false
                onResumeChoice(option)
                onPlay(option.mediaFileId, null, null)
            },
        )
    }
    if (television) {
        // Web `movieActionLabel`: a film says "Resume from m:ss" or "Play"; only series use the smart plan's label.
        val playLabel = if (smartPlan != null && work.kind != WorkKind.Movie) {
            playarrString(smartPlan.buttonLabel())
        } else if (progress?.state == WatchState.PartWatched) {
            playarrString(PlayarrString.DetailResumeFrom, "position" to formatPlayarrPlayerTime(progress.positionMs))
        } else {
            playarrString(PlayarrString.DetailPlay)
        }
        // Web dwell prefetch: negotiate the playback info shortly after Play gains focus so Select only prepares the player.
        // Only the plain Play of a film or episode (no custom launch settings, no stacked chooser) is the request play() makes.
        val playPrewarm = LocalPlayPrewarm.current
        // A film's launch settings arrive with its playback options (a separate request): negotiating before they are known
        // would open a second session once they land (the two requests differ), so wait for them.
        val settingsPending = work.kind == WorkKind.Movie && episode == null && onPlaybackSettings == null
        val prewarmTarget = if (settingsPending || (smartPlan != null && smartPlan.isStacked)) null
            else smartPlan?.target?.mediaFileId?.let { it to null } ?: (mediaFileId to launchSettings)
        var playFocused by remember { mutableStateOf(false) }
        if (playPrewarm != null && prewarmTarget != null) {
            LaunchedEffect(playFocused, prewarmTarget) {
                if (playFocused) {
                    kotlinx.coroutines.delay(PLAY_PREWARM_DWELL_MS)
                    playPrewarm.prewarm(prewarmTarget.first, prewarmTarget.second)
                }
            }
            DisposableEffect(playFocused, prewarmTarget.first) {
                onDispose { if (playFocused) playPrewarm.release(prewarmTarget.first) }
            }
        }
        val prewarmFocus = Modifier.onFocusChanged { playFocused = it.hasFocus }
        val playPill: @Composable () -> Unit = {
            WebDetailPill(
                label = playLabel,
                glyph = "\u25B6",
                primary = true,
                // Web `.tv-detail-play`: the ink pill for films and series alike.
                ink = true,
                onClick = {
                    val target = smartPlan?.target
                    when {
                        smartPlan != null && smartPlan.isStacked -> chooserOpen = true
                        target != null -> onPlay(target.mediaFileId, null, null)
                        else -> onPlay(mediaFileId, null, launchSettings)
                    }
                },
                exportLabel = smartDescription ?: "Play $title",
                exportRole = if (work.kind == WorkKind.Movie && episode == null) "link" else "button",
                modifier = Modifier.focusRequester(playFocus).then(prewarmFocus).then(
                    if (smartDescription != null) Modifier.semantics { contentDescription = smartDescription } else Modifier,
                ),
            )
        }
        val downloadPill: @Composable () -> Unit = {
            val downloadDescription = playarrString(PlayarrString.DetailDownloadTitle, "title" to title)
            WebDetailPill(
                label = playarrString(PlayarrString.DetailDownloadButton),
                glyph = "\u21E9",
                onClick = {
                    onDownload(
                        listOf(
                            DownloadCandidate(
                                mediaFileId, work.id, title, work.title, posterUrl,
                                if (episode == null) "movie" else "episode",
                            ),
                        ),
                    )
                },
                exportLabel = downloadDescription,
                modifier = Modifier.semantics { contentDescription = downloadDescription },
            )
        }
        Column(modifier.then(if (episode == null) Modifier.offset(y = (-2).dp) else Modifier), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (episode == null && work.kind == WorkKind.Movie) {
                // Web `.tv-detail-actions` is `width: max-content`: the pills overflow the 455 column rather than squeezing
                // (and clipping "Resume from m:ss" to "Resume").
                Row(
                    Modifier.wrapContentWidth(Alignment.Start, unbounded = true),
                    horizontalArrangement = Arrangement.spacedBy(webVw(10f, 0.9f, 16f)),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (canDownload) downloadPill()
                    onPlaybackSettings?.let { openSettings ->
                        WebDetailPill(label = playarrString(PlayarrString.DetailPlayback), glyph = "\u2637", onClick = openSettings, exportLabel = "Playback settings for $title")
                    }
                    playPill()
                }
            }
            // Web `.tv-detail-actions` is 472 wide inside a 455 column: let the pills overflow instead of squeezing.
            Row(
                Modifier.wrapContentWidth(Alignment.Start, unbounded = true),
                horizontalArrangement = Arrangement.spacedBy(webVw(10f, 0.9f, 16f)),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (episode != null || work.kind != WorkKind.Movie) playPill()
                // Web: "Ask again" beside Start/Resume once the plan rests on a remembered answer (any action but start).
                val askAgain = LocalResumeAskAgain.current
                if (smartPlan != null && smartPlan.action != io.playarr.shared.data.model.ResumeAction.Start && askAgain != null) {
                    WebDetailPill(label = playarrString(PlayarrString.DetailResumeAskAgain), glyph = "\u21BA", onClick = { askAgain(work.id) })
                }
                WatchlistToggleButton(work, television = true)
                // Android-only entry points, kept after the web pills: web adds to playlists from the context menu.
                WebDetailPill(
                    label = playarrString(PlayarrString.ContextAddToPlaylist),
                    glyph = "+",
                    onClick = { onAddToPlaylist(episode?.episode?.id) },
                )
            }
        }
        return
    }
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        PlayarrButton(
            onClick = {
                val target = smartPlan?.target
                when {
                    smartPlan != null && smartPlan.isStacked -> chooserOpen = true
                    target != null -> onPlay(target.mediaFileId, null, null)
                    else -> onPlay(mediaFileId, null, launchSettings)
                }
            },
            modifier = Modifier.focusRequester(playFocus).then(
                if (smartDescription != null) {
                    Modifier.semantics { contentDescription = smartDescription }
                } else {
                    Modifier
                },
            ),
        ) {
            Icon(Icons.Outlined.PlayArrow, contentDescription = null)
            Text(
                if (smartPlan != null) {
                    playarrString(smartPlan.buttonLabel())
                } else if (progress?.state == WatchState.PartWatched) {
                    playarrString(
                        PlayarrString.DetailResumeFrom,
                        "position" to formatPlayarrPlayerTime(progress.positionMs),
                    )
                } else {
                    playarrString(PlayarrString.DetailPlay)
                },
            )
        }
        HeroOutlinedButton(onClick = { onAddToPlaylist(episode?.episode?.id) }) {
            Icon(Icons.Outlined.Add, contentDescription = null)
            Text(playarrString(PlayarrString.ContextAddToPlaylist))
        }
        WatchlistToggleButton(work)
        onPlaybackSettings?.let { openSettings ->
            HeroOutlinedButton(onClick = openSettings) { Text(playarrString(PlayarrString.DetailPlayback)) }
        }
        if (canDownload) {
            PlayarrIconButton(
                onClick = {
                    onDownload(
                        listOf(
                            DownloadCandidate(
                                mediaFileId,
                                work.id,
                                title,
                                work.title,
                                posterUrl,
                                if (episode == null) "movie" else "episode",
                            ),
                        ),
                    )
                },
                contentDescription = playarrString(PlayarrString.DetailDownloadTitle, "title" to title),
            ) {
                Icon(
                    Icons.Outlined.Download,
                    contentDescription = null,
                    tint = WebInk)
            }
        }
    }
}

@Composable
private fun MoviePlaybackOptionsDialog(
    options: MediaPlaybackOptionsResponse,
    onDismiss: () -> Unit,
    onSave: (UpdateMediaPlaybackPreferencesRequest) -> Unit,
) {
    var qualityId by remember(options) { mutableStateOf(options.preferences.qualityId) }
    var audioTrackId by remember(options) { mutableStateOf(options.preferences.audioTrackId) }
    var subtitleTrackId by remember(options) { mutableStateOf(options.preferences.subtitleTrackId) }
    PlayarrPanel(
        onDismissRequest = onDismiss,
        title = { Text(playarrString(PlayarrString.DetailPlaybackSettingsTitle)) },
        text = {
            Column(
                Modifier.fillMaxWidth().height(420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                MoviePlaybackChoiceGroup(
                    title = playarrString(PlayarrString.DetailQuality),
                    choices = options.qualityOptions.map { it.id to it.label },
                    selected = qualityId,
                    onSelected = { qualityId = it },
                )
                MoviePlaybackChoiceGroup(
                    title = playarrString(PlayarrString.DetailAudio),
                    choices = listOf("" to playarrString(PlayarrString.DetailAutomatic)) + options.audioTracks.map {
                        it.id to playarrAudioTrackLabel(
                            it,
                            LocalPlayarrLanguage.current.locale,
                            playarrString(PlayarrString.PlayerChannelsMono),
                            playarrString(PlayarrString.PlayerChannelsStereo),
                        )
                    },
                    selected = audioTrackId.orEmpty(),
                    onSelected = { audioTrackId = it.ifBlank { null } },
                )
                MoviePlaybackChoiceGroup(
                    title = playarrString(PlayarrString.DetailSubtitles),
                    choices = listOf("" to playarrString(PlayarrString.DetailSubtitlesOff)) + options.subtitleTracks.map {
                        it.id to playarrSubtitleTrackLabel(
                            it,
                            LocalPlayarrLanguage.current.locale,
                            playarrString(PlayarrString.PlayerSubtitleForced),
                        )
                    },
                    selected = subtitleTrackId.orEmpty(),
                    onSelected = { subtitleTrackId = it.ifBlank { null } },
                )
            }
        },
        confirmButton = {
            PlayarrButton(
                onClick = {
                    onSave(
                        UpdateMediaPlaybackPreferencesRequest(
                            qualityId = qualityId,
                            audioTrackId = audioTrackId,
                            subtitleTrackId = subtitleTrackId,
                        ),
                    )
                },
            ) { Text(playarrString(PlayarrString.DetailSave)) }
        },
        dismissButton = { PlayarrButton(onClick = onDismiss, variant = PlayarrButtonVariant.Ghost) { Text(playarrString(PlayarrString.CommonCancel)) } },
    )
}

@Composable
private fun MoviePlaybackChoiceGroup(
    title: String,
    choices: List<Pair<String, String>>,
    selected: String,
    onSelected: (String) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, color = WebInk, fontWeight = FontWeight.SemiBold)
        choices.forEach { (id, label) ->
            PlayarrButton(
                onClick = { onSelected(id) },
                enabled = id != selected,
                modifier = Modifier.fillMaxWidth(),
                variant = PlayarrButtonVariant.Secondary,
            ) {
                Text(label, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun SeriesEpisodeBrowser(
    seasons: List<SeasonDetail>,
    selectedEpisodeId: String?,
    work: Work,
    progressByMedia: Map<String, WatchProgress>,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    onSelect: (EpisodeDetail, Int) -> Unit,
    onPlay: (String) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    credits: WorkCreditsResponse,
    similarWorks: List<Work>,
    onOpenWork: (String) -> Unit,
    focusEpisodeId: String? = null,
    playFocus: FocusRequester? = null,
    modifier: Modifier = Modifier,
) {
    if (seasons.isEmpty()) {
        PlayarrEmptyState(playarrString(PlayarrString.DetailNoPlayableMedia))
        return
    }
    // Web series rules (PlayarrTvNavigation.kt): every season is a track; UP/DOWN land on the closest tile by x.
    val scope = rememberCoroutineScope()
    val tvRails = remember { TvRails(scope, TvRails.Vertical.ClosestX) }
    val columnState = androidx.compose.foundation.lazy.rememberLazyListState()
    // Seasons are rails 0..n-1; the similar titles are the last rail (the cast row has nothing to focus).
    val similarRail = seasons.size
    tvRails.sizes = seasons.map { it.episodes.size } + (if (similarWorks.isNotEmpty()) listOf(similarWorks.size) else emptyList())
    tvRails.columnState = columnState
    tvRails.columnIndexOfRail = { rail -> if (rail == similarRail) seasons.size + (if (credits.cast.isNotEmpty()) 1 else 0) else rail }
    val navEntry = LocalTvNavEntry.current
    tvRails.onLeftEdge = {
        // Web: LEFT from the first tile reaches the nearest control on the left, the Play pill.
        (playFocus ?: navEntry)?.let { runCatching { it.requestFocus() }.getOrDefault(false) } ?: false
    }
    if (isTelevision && focusEpisodeId != null) {
        // Open with focus on the selected (next-up) tile, its season track scrolled into view.
        TvDefaultFocusEffect(Unit) {
            val season = seasons.indexOfFirst { s -> s.episodes.any { it.episode.id == focusEpisodeId } }
            if (season >= 0) tvRails.focus(season, seasons[season].episodes.indexOfFirst { it.episode.id == focusEpisodeId })
        }
    }
    val posterUrl = work.images.firstOrNull { it.kind == ImageKind.Poster }?.url
    // Measured against web at 1280 x 800: the season block starts 16.5 dp lower and each rail pitch is 24 dp longer than the 1080 values give.
    val tabletDetail = if (isTelevision && LocalStageScale.current != 1f) 1f else 0f
    // TV: web layout, seasons sit directly on the rail gradient; phones keep the glass panel.
    Column(
        modifier = modifier
            .then(
                if (isTelevision) {
                    // The web centres the first track in its scroll box (a short stack sits lower than a tall one); that content-dependent offset is not reproduced, so no static-seed shortcut is applied.
                    Modifier.background(webRailSurfaceBrush()).padding(start = 152.dp + 16.5.dp * tabletDetail, top = 357.dp)
                } else {
                    Modifier.glass(RoundedCornerShape(16.dp), WebGlass.Panel).padding(14.dp)
                },
            ),
        verticalArrangement = Arrangement.spacedBy(18.dp + 49.4.dp * tabletDetail),
    ) {
        if (!isTelevision) Text(
            playarrString(PlayarrString.DetailTitleSeasonsAndEpisodes, "title" to work.title),
            color = WebInk,
            fontSize = 20.sp,
            fontWeight = FontWeight.SemiBold,
        )
        val content: @Composable (SeasonDetail) -> Unit = { season ->
            val candidates = season.episodes.mapNotNull { episode ->
                episode.mediaFileId?.let { mediaId ->
                    DownloadCandidate(
                        mediaId,
                        work.id,
                        episode.episode.title ?: playarrString(
                            PlayarrString.DetailEpisodeNumber,
                            "number" to episode.episode.episodeNumber,
                        ),
                        work.title,
                        posterUrl,
                        "episode",
                    )
                }
            }
            if (isTelevision) {
                WebSeasonHeading(
                    title = season.season.title ?: playarrString(
                        PlayarrString.DetailSeasonNumber,
                        "number" to season.season.seasonNumber,
                    ),
                    count = playarrString(PlayarrString.DetailEpisodeCount, "count" to season.episodes.size),
                )
            } else SectionHeaderRow(
                season.season.title ?: playarrString(
                    PlayarrString.DetailSeasonNumber,
                    "number" to season.season.seasonNumber,
                ),
                if (canDownload) candidates else emptyList(),
                subtitle = null,
                onDownloadAll = onDownload,
            )
            val seasonIndex = seasons.indexOf(season)
            LazyRow(
                state = if (isTelevision) tvRails.rowState(seasonIndex) else androidx.compose.foundation.lazy.rememberLazyListState(),
                // The viewport reaches 40 dp left of the heading line so a focused first tile's ring, corner and glow are not clipped (web's track left gutter).
                modifier = if (isTelevision) Modifier.padding(top = 18.3.dp + 13.85.dp * tabletDetail).extendStart(40.dp) else Modifier,
                horizontalArrangement = Arrangement.spacedBy(if (isTelevision) 25.dp - 1.dp * tabletDetail else 12.dp),
                contentPadding = if (isTelevision) PaddingValues(start = 40.dp + 1.dp * tabletDetail, top = 18.dp, end = tabletTrackEnd(24.dp), bottom = 24.dp * tabletDetail) else PaddingValues(vertical = 6.dp),
            ) {
                itemsIndexed(season.episodes, key = { _, it -> it.episode.id }) { episodeIndex, episode ->
                    EpisodeDetailCard(
                        modifier = if (isTelevision) Modifier.tvRailItem(tvRails, seasonIndex, episodeIndex) else Modifier,
                        episode = episode,
                        seasonNumber = season.season.seasonNumber,
                        work = work,
                        progress = episode.mediaFileId?.let(progressByMedia::get),
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        selected = episode.episode.id == selectedEpisodeId,
                        isTelevision = isTelevision,
                        onSelect = { onSelect(episode, season.season.seasonNumber) },
                        onPlay = {
                            onSelect(episode, season.season.seasonNumber)
                            episode.mediaFileId?.let(onPlay)
                        },
                    )
                }
            }
        }
        if (isTelevision) {
            // Tablet: the taller card block (art 8.25 dp lower, 270 dp card, 36.7 dp copy row) takes 17.25 dp from the gap, so the season headings stay where web puts them.
            LazyColumn(Modifier.weight(1f).then(if (tabletDetail == 1f) Modifier.playarrEdgeFades(columnState.canScrollBackward, columnState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical, panel = PlayarrWebTheme.palette.let { if (it.dark) Color(0xFF1A171A) else Color(0xFFF2F0F0) }) else Modifier.playarrEdgeFades(columnState.canScrollBackward, columnState.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical)), state = columnState, verticalArrangement = Arrangement.spacedBy(54.dp - 17.25.dp * tabletDetail), contentPadding = PaddingValues(top = if (tabletDetail == 0f) 182.dp else 0.dp, bottom = 80.dp)) {
                items(seasons, key = { it.season.id }) { content(it) }
                if (credits.cast.isNotEmpty()) {
                    item { Box(Modifier.padding(top = 55.dp * tabletDetail)) { DetailCreditsRail(credits.cast) } }
                }
                if (similarWorks.isNotEmpty()) {
                    item {
                        // TV: the web section gap (8.4 vu) sits above Similar titles, 36.7 dp more than the related-track gap between seasons.
                        Box(Modifier.padding(top = if (tabletDetail == 0f) webVu(62f, 8.4f, 108f) - webVu(38f, 5f, 64f) else if (credits.cast.isEmpty()) 43.dp else 0.dp)) {
                            WebSimilarTrack(similarWorks, serverUrl, accessToken, onOpenWork, tvRails, similarRail, tabletDetail != 0f)
                        }
                    }
                }
            }
        } else {
            for (season in seasons) content(season)
            if (credits.cast.isNotEmpty()) DetailCreditsRail(credits.cast)
            if (similarWorks.isNotEmpty()) SimilarWorksRail(similarWorks, serverUrl, accessToken, onOpenWork)
        }
    }
}

@Composable
private fun EpisodeDetailCard(
    episode: EpisodeDetail,
    seasonNumber: Int,
    work: Work,
    progress: WatchProgress?,
    serverUrl: String,
    accessToken: String?,
    selected: Boolean,
    isTelevision: Boolean,
    onSelect: () -> Unit,
    onPlay: () -> Unit,
    modifier: Modifier = Modifier,
    onLongPress: (() -> Unit)? = null,
) {
    if (!isTelevision) {
        PhoneEpisodeCard(episode, seasonNumber, work, progress, serverUrl, accessToken, onSelect, onPlay, onLongPress)
        return
    }
    WebEpisodeDetailCard(episode, seasonNumber, work, progress, serverUrl, accessToken, selected, onSelect, onPlay, modifier)
}

/** Web season heading: 17.664 px / 610 title and the count line; whole-season download lives in the card actions, as web. */
@Composable
private fun WebSeasonHeading(
    title: String,
    count: String,
) {
    Row(Modifier.fillMaxWidth().height(46.dp)) {
        Column(Modifier.weight(1f)) {
            Text(title, color = WebInk, fontSize = 17.664.sp, fontWeight = FontWeight(610), letterSpacing = (-0.53).sp, lineHeight = 26.5.sp, modifier = Modifier.semantics { heading() })
            Text(count, color = WebInkMuted, fontSize = 9.984.sp, lineHeight = 15.sp, modifier = Modifier.padding(top = 4.dp))
        }
    }
}

/** Web `.tv-episode-card`: 268 dp art (13.44 radius), lifted 7 dp with the art at 1.025 when selected, over a 28.8 dp copy row. */
@Composable
private fun WebEpisodeDetailCard(
    episode: EpisodeDetail,
    seasonNumber: Int,
    work: Work,
    progress: WatchProgress?,
    serverUrl: String,
    accessToken: String?,
    selected: Boolean,
    onSelect: () -> Unit,
    onPlay: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var focused by remember(episode.episode.id) { mutableStateOf(false) }
    val available = episode.mediaFileId != null
    val lift = focused || selected
    val artScale = rememberPlayarrFocusScale(focused = lift, focusedScale = 1.025f, label = "episodeArtFocus")
    // Measured against web at 1280 x 800 (css px = dp * stage scale): 180 css card, 7 css lift, 11.52 css copy gap, no focus wash.
    val stage = LocalStageScale.current
    val tablet = stage != 1f
    val copyFont = webVw(8.64f, 0.6f, 11.84f).value
    val cardLabel = episode.episode.episodeNumber.let { n ->
        "${n.toString().padStart(2, '0')} S${seasonNumber.toString().padStart(2, '0')} \u00B7 E${n.toString().padStart(2, '0')} " +
            (episode.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to n))
    }
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.foundation.LocalIndication provides (if (tablet) CalendarNoFocusFill else androidx.compose.foundation.LocalIndication.current),
    ) {
    Box(
        modifier
            .width(if (tablet) 270.dp else 268.dp)
            .onFocusChanged { state -> focused = state.isFocused; if (state.isFocused) onSelect() }
            .clickable(enabled = available, onClick = onPlay)
            // The card reads as its visible copy (number, code, title), not as the artwork under it.
            .semantics { contentDescription = cardLabel },
    ) {
    val episodeCode = "S${seasonNumber.toString().padStart(2, '0')} \u00B7 E${episode.episode.episodeNumber.toString().padStart(2, '0')}"
    val episodeTitle = episode.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to episode.episode.episodeNumber)
    Column(Modifier.fillMaxWidth().mediaCardLift(lift, PlayarrCardMotions.Card.copy(lift = (7f / stage).dp))) {
        // `.tv-episode-art` box-shadow: a resting pair, and the larger pair while the episode is selected.
        WebShadowedBox(
            shadows = if (lift) webCardFocusShadows else webCardRestShadows,
            shape = RoundedCornerShape(13.44.dp),
            focusGlow = focused,
            modifier = Modifier.fillMaxWidth().height(if (tablet) 151.9.dp else 150.8.dp).scale(artScale),
            innerModifier = Modifier.parityBackground("container", WebSurfaceSoft, radius = 13.44f),
        ) {
            WebEpisodeArt {
                AuthenticatedArtwork(
                    work = work,
                    kinds = listOf(ImageKind.Backdrop, ImageKind.Thumb, ImageKind.Poster),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
                // Web `MediaThumbnailArtwork`: the episode's own still when it has one, else the frame thumbnail, over the
                // series backdrop fallback; each shows through if the one above fails.
                episode.mediaFileId?.let { mediaFileId ->
                    AuthenticatedMediaThumbnail(
                        mediaFileId = mediaFileId, serverUrl = serverUrl, accessToken = accessToken, contentDescription = "",
                        modifier = Modifier.fillMaxSize(),
                    )
                    if (episode.episode.images.any { it.kind == ImageKind.Thumb }) {
                        AuthenticatedMediaThumbnail(
                            mediaFileId = mediaFileId, serverUrl = serverUrl, accessToken = accessToken, contentDescription = "",
                            modifier = Modifier.fillMaxSize(),
                            artworkUrl = { base -> resolveEpisodeArtworkUrl(base, work.id, episode.episode.id) },
                        )
                    }
                }
            }
            Text(
                episode.episode.episodeNumber.toString().padStart(2, '0'),
                color = Color.White,
                fontSize = 19.2.sp,
                fontWeight = FontWeight(560),
                lineHeight = 28.8.sp,
                modifier = Modifier.align(Alignment.BottomEnd).padding(end = 11.5.dp, bottom = 8.8.dp),
            )
            progress?.takeIf { it.state != WatchState.Unseen }?.let {
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(3.dp).parityBackground("image", Color.White.copy(alpha = 0.28f)).semantics { role = Role.Image }) {
                    Box(Modifier.fillMaxWidth(it.fraction).fillMaxHeight().parityBackground("container", WebAccent))
                }
            }
            if (available && shouldShowPlayarrUnwatchedDot(progress, progressLoaded = true)) {
                PlayarrUnwatchedDot(Modifier.align(Alignment.TopEnd).padding(10.5.dp), size = 13.dp)
            }
        }
        val code = "S${seasonNumber.toString().padStart(2, '0')} \u00B7 E${episode.episode.episodeNumber.toString().padStart(2, '0')}"
        val title = episode.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to episode.episode.episodeNumber)
        // Web `.tv-episode-copy`: 0.72rem (11.52 css px) above one 1.5 line; the 46.6 dp code column grows with its font and the 0.55rem gap.
        Row(Modifier.fillMaxWidth().height((11.52f / stage + copyFont * 1.5f).dp).padding(top = (11.52f / stage - (if (tablet) 6f else 0f)).dp).offset(y = if (tablet) 0.dp else (-4).dp), verticalAlignment = Alignment.CenterVertically) {
            Text(code, color = WebInkMuted, fontSize = webVw(6.8f, 0.46f, 8.832f).value.sp, fontWeight = FontWeight.Bold, maxLines = 1, modifier = Modifier.width(if (tablet) 58.5.dp else 46.6.dp))
            Text(
                title,
                color = if (available) WebInk else WebInkMuted,
                fontSize = copyFont.sp,
                fontWeight = FontWeight(610),
                letterSpacing = (-0.173).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = if (tablet) Modifier else Modifier.offset(y = (-1).dp),
            )
        }
    }
    }
    }
}

/** Web phone `.tv-episode-card`: 179.4 px wide art tile with the episode number, then code and title on one baseline. */
@Composable
private fun PhoneEpisodeCard(
    episode: EpisodeDetail,
    seasonNumber: Int,
    work: Work,
    progress: WatchProgress?,
    serverUrl: String,
    accessToken: String?,
    onSelect: () -> Unit,
    onPlay: () -> Unit,
    onLongPress: (() -> Unit)? = null,
) {
    val available = episode.mediaFileId != null
    val code = "S${seasonNumber.toString().padStart(2, '0')} · E${episode.episode.episodeNumber.toString().padStart(2, '0')}"
    val title = episode.episode.title ?: playarrString(PlayarrString.DetailEpisodeNumber, "number" to episode.episode.episodeNumber)
    Column(Modifier.width(179.4.dp).combinedClickable(enabled = available, onLongClick = onLongPress, onClick = { onSelect(); onPlay() })) {
        PhoneEpisodeArt(
            badge = {
                Text(
                    episode.episode.episodeNumber.toString().padStart(2, '0'),
                    color = Color.White, fontSize = 12.8.sp, lineHeight = 19.2.sp, fontWeight = FontWeight(560), style = WebTextStyle,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(end = 11.5.dp, bottom = 8.7.dp),
                )
                progress?.takeIf { it.state != WatchState.Unseen }?.let {
                    Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(3.dp).background(Color.White.copy(alpha = 0.28f))) {
                        Box(Modifier.fillMaxWidth(it.fraction).fillMaxHeight().background(WebAccent))
                    }
                }
                if (available && shouldShowPlayarrUnwatchedDot(progress, progressLoaded = true)) {
                    PlayarrUnwatchedDot(Modifier.align(Alignment.TopEnd).padding(7.dp), size = 9.dp)
                }
            },
        ) {
            AuthenticatedArtwork(
                work = work,
                kinds = listOf(ImageKind.Backdrop, ImageKind.Thumb, ImageKind.Poster),
                serverUrl = serverUrl, accessToken = accessToken, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize(),
            )
            // Bottom to top: series art, frame thumbnail, the episode's own still; each shows through if the one above fails.
            episode.mediaFileId?.let { mediaFileId ->
                AuthenticatedMediaThumbnail(
                    mediaFileId = mediaFileId, serverUrl = serverUrl, accessToken = accessToken, contentDescription = "",
                    modifier = Modifier.fillMaxSize(),
                )
                if (episode.episode.images.any { it.kind == ImageKind.Thumb }) {
                    AuthenticatedMediaThumbnail(
                        mediaFileId = mediaFileId, serverUrl = serverUrl, accessToken = accessToken, contentDescription = "",
                        modifier = Modifier.fillMaxSize(),
                        artworkUrl = { base -> resolveEpisodeArtworkUrl(base, work.id, episode.episode.id) },
                    )
                }
            }
        }
        Row(Modifier.padding(top = 11.5.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.8.dp)) {
            Text(code, color = WebInkMuted, fontSize = 9.92.sp, lineHeight = 14.88.sp, fontWeight = FontWeight.Bold, style = WebTextStyle, maxLines = 1, modifier = Modifier)
            Text(
                title, color = if (available) WebInk else WebInkMuted, fontSize = 12.48.sp, lineHeight = 18.72.sp,
                fontWeight = FontWeight(610), letterSpacing = (-0.1872).sp, style = WebTextStyle, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier,
            )
        }
        if (!available) Text(playarrString(PlayarrString.DetailUnavailable), color = WebInkMuted, fontSize = 10.sp)
    }
}

@Composable
internal fun MovieDetailBrowser(
    workTitle: String,
    mediaFileId: String,
    chapters: List<MediaChapter>,
    credits: WorkCreditsResponse,
    similarWorks: List<Work>,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    launchSettings: PlayarrPlaybackLaunchSettings?,
    onPlay: (String, Long?, PlayarrPlaybackLaunchSettings?) -> Unit,
    onOpenWork: (String) -> Unit,
    modifier: Modifier = Modifier,
    playFocus: FocusRequester? = null,
    generatedChapters: Boolean = false,
) {
    if (chapters.isEmpty() && credits.cast.isEmpty() && similarWorks.isEmpty()) return
    // Web tracks: chapters then similar titles (the cast row has nothing to focus); UP/DOWN land on the closest tile by x,
    // RIGHT stops at the end, LEFT from the first tile and UP from the first track reach the Play pill.
    val scope = rememberCoroutineScope()
    val tvRails = remember { TvRails(scope, TvRails.Vertical.ClosestX) }
    val chaptersRail = if (chapters.isNotEmpty()) 0 else -1
    val similarRail = if (similarWorks.isNotEmpty()) (if (chapters.isNotEmpty()) 1 else 0) else -1
    tvRails.sizes = listOfNotNull(chapters.size.takeIf { chapters.isNotEmpty() }, similarWorks.size.takeIf { similarWorks.isNotEmpty() })
    tvRails.onLeftEdge = { playFocus?.let { runCatching { it.requestFocus() }.getOrDefault(false) } ?: false }
    tvRails.onUpEdge = { _ -> playFocus?.let { runCatching { it.requestFocus() }.getOrDefault(false) } ?: false }
    if (isTelevision) {
        // Web `.tv-media-track` stack: the caller draws the panel; sections start at y = 540 and repeat every 314.3 dp.
        Column(
            // Web's track stack starts at half the viewport height; a tablet's rails are 28 css px further apart than the 1080 gap gives.
            modifier.run { val trackScroll = rememberScrollState(); this.playarrEdgeFades(trackScroll.canScrollBackward, trackScroll.canScrollForward, androidx.compose.foundation.gestures.Orientation.Vertical,
                // The page behind the stack (measured on the tablet refs): lighter than the library panel colour.
                panel = if (LocalStageScale.current != 1f) PlayarrWebTheme.palette.let { if (it.dark) Color(0xFF1A171A) else Color(0xFFF2F0F0) } else null).verticalScroll(trackScroll) }
                .padding(top = 540.dp * homeStageVerticalScale(), bottom = 120.dp),
            // Web `--tv-track-gap-section` (8.4 vu) above Cast and Similar titles, every track here.
            verticalArrangement = Arrangement.spacedBy(if (LocalStageScale.current != 1f) 96.dp else webVu(62f, 8.4f, 108f) - 1.dp),
        ) {
            if (chapters.isNotEmpty()) {
                WebMediaTrack(
                    title = playarrString(PlayarrString.DetailChapters),
                    count = playarrString(if (generatedChapters) PlayarrString.DetailSceneMarkersCount else PlayarrString.DetailChaptersCount, "count" to chapters.size),
                    state = tvRails.rowState(chaptersRail),
                    tabletStartInset = 12.5.dp,
                ) {
                    itemsIndexed(chapters, key = { _, it -> it.index }) { chapterIndex, chapter ->
                        val label = chapter.title ?: playarrString(PlayarrString.DetailChapterNumber, "number" to chapter.index + 1)
                        WebEpisodeCard(
                            modifier = Modifier.tvRailItem(tvRails, chaptersRail, chapterIndex),
                            // Tablet static refs: the chapter label sits 7 px lower than an episode card's (measured on the 1280 x 800 web).
                            copyTopInset = if (LocalStageScale.current != 1f) 13.6.dp else 0.dp,
                            onClick = { onPlay(mediaFileId, chapter.startMs, launchSettings) },
                            lead = formatPlayarrPlayerTime(chapter.startMs),
                            title = label,
                            exportLabel = playarrString(PlayarrString.DetailPlayTitleFrom, "title" to workTitle, "position" to playarrString(PlayarrString.DetailChapterNumber, "number" to chapter.index + 1)),
                            badge = (chapter.index + 1).toString().padStart(2, '0'),
                        ) {
                            AuthenticatedMediaThumbnail(
                                mediaFileId = mediaFileId,
                                serverUrl = serverUrl,
                                accessToken = accessToken,
                                contentDescription = "",
                                positionMs = chapter.startMs,
                                fallbackLabel = label,
                                modifier = Modifier.fillMaxSize(),
                            )
                        }
                    }
                }
            }
            if (credits.cast.isNotEmpty()) DetailCreditsRail(credits.cast, television = true)
            if (similarWorks.isNotEmpty()) WebSimilarTrack(similarWorks, serverUrl, accessToken, onOpenWork, tvRails, similarRail, LocalStageScale.current != 1f, tabletStartInset = 11.5.dp)
        }
        return
    }
    val container = modifier
        .glass(RoundedCornerShape(16.dp), WebGlass.Panel)
        .then(if (isTelevision) Modifier.verticalScroll(rememberScrollState()) else Modifier)
        .padding(if (isTelevision) 22.dp else 14.dp)
    Column(container, verticalArrangement = Arrangement.spacedBy(22.dp)) {
        if (chapters.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(playarrString(PlayarrString.DetailChapters), color = WebInk, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp), contentPadding = PaddingValues(vertical = 4.dp)) {
                    items(chapters, key = MediaChapter::index) { chapter ->
                        Surface(
                            onClick = { onPlay(mediaFileId, chapter.startMs, launchSettings) },
                            color = WebSurfaceSoft,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.width(if (isTelevision) 260.dp else 188.dp),
                        ) {
                            Column {
                                Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(WebSurfaceSoft)) {
                                    AuthenticatedMediaThumbnail(
                                        mediaFileId = mediaFileId,
                                        serverUrl = serverUrl,
                                        accessToken = accessToken,
                                        contentDescription = "",
                                        positionMs = chapter.startMs,
                                        fallbackLabel = chapter.title ?: playarrString(
                                            PlayarrString.DetailChapterNumber,
                                            "number" to chapter.index + 1,
                                        ),
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                    Text(
                                        (chapter.index + 1).toString().padStart(2, '0'),
                                        color = Color.White,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier
                                            .align(Alignment.TopStart)
                                            .padding(8.dp)
                                            .background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(6.dp))
                                            .padding(horizontal = 7.dp, vertical = 2.dp),
                                    )
                                }
                                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(formatPlayarrPlayerTime(chapter.startMs), color = WebInkMuted, fontSize = 11.sp)
                                    Text(
                                        chapter.title ?: playarrString(
                                            PlayarrString.DetailChapterNumber,
                                            "number" to chapter.index + 1,
                                        ),
                                        color = WebInk,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        if (credits.cast.isNotEmpty()) DetailCreditsRail(credits.cast)
        if (similarWorks.isNotEmpty()) SimilarWorksRail(similarWorks, serverUrl, accessToken, onOpenWork)
    }
}

/**
 * Web `.tv-media-track`: heading (17.664 px / 610) with a count line, then a row of cards starting 62.7 dp below
 * the heading top; the whole section is 260.3 dp tall.
 */
@Composable
private fun WebMediaTrack(
    title: String,
    count: String,
    state: androidx.compose.foundation.lazy.LazyListState? = null,
    tabletStartInset: Dp = 4.dp,
    cards: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    val tabletTrack = if (LocalStageScale.current != 1f) 1f else 0f
    Column {
        Column(Modifier.padding(start = 0.dp).height(45.5.dp)) {
            Text(title, color = WebInk, fontSize = 17.664.sp, fontWeight = FontWeight(610), letterSpacing = (-0.53).sp, lineHeight = 26.5.sp, modifier = Modifier.semantics { heading() })
            Text(count, color = WebInkMuted, fontSize = 9.984.sp, lineHeight = 15.sp, modifier = Modifier.padding(top = 4.dp))
        }
        run {
        LazyRow(
            state = state ?: androidx.compose.foundation.lazy.rememberLazyListState(),
            // Measured against web at 1280 x 800: 10 css px more under the heading; the viewport reaches left so a focused first tile is not clipped.
            modifier = Modifier.padding(top = 17.2.dp + 15.dp * tabletTrack).extendStart(40.dp),
            // Tablet tracks start 4 dp further in than the TV ones (measured on the 1280 x 800 web).
            contentPadding = PaddingValues(start = 40.dp + tabletStartInset * tabletTrack, top = 18.dp, end = tabletTrackEnd(24.dp)),
            horizontalArrangement = Arrangement.spacedBy(25.dp),
            content = cards,
        )
        }
    }
}

/** Web similar-titles track: the library cards are 320 x 180 on the tablet's 1280 x 800 web, and its track starts at the TV inset. */
@Composable
private fun WebSimilarTrack(
    similarWorks: List<Work>,
    serverUrl: String,
    accessToken: String?,
    onOpenWork: (String) -> Unit,
    tvRails: TvRails,
    similarRail: Int,
    tablet: Boolean,
    tabletStartInset: Dp = 0.dp,
) {
    WebMediaTrack(
        title = playarrString(PlayarrString.DetailSimilarTitles),
        count = playarrString(
            if (similarWorks.size == 1) PlayarrString.DetailTitlesCountOne else PlayarrString.DetailTitlesCountOther,
            "count" to similarWorks.size,
        ),
        state = tvRails.rowState(similarRail),
        tabletStartInset = tabletStartInset,
    ) {
        itemsIndexed(similarWorks, key = { _, it -> it.id }) { similarIndex, work ->
            if (!tablet) {
                // TV web `.tv-title-card` (the library card, 327 dp) with its kind line.
                Column {
                    ExperienceLandscapeCard(
                        modifier = Modifier.tvRailItem(tvRails, similarRail, similarIndex),
                        work = work,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        width = 327.dp,
                        selected = false,
                        onSelected = {},
                        onClick = { onOpenWork(work.id) },
                        webTvStyle = true,
                        webTvLibrary = true,
                    )
                    Text(work.kind.playarrSingularLabel(), color = WebInkMuted, fontSize = 8.64.sp, lineHeight = 13.sp, maxLines = 1, modifier = Modifier.padding(top = 2.6.dp))
                }
                return@itemsIndexed
            }
            WebEpisodeCard(
                cardWidth = if (tablet) 320.dp else 268.dp,
                artHeight = if (tablet) 180.dp else 150.8.dp,
                modifier = Modifier.tvRailItem(tvRails, similarRail, similarIndex),
                onClick = { onOpenWork(work.id) },
                lead = null,
                title = work.title,
                exportLabel = playarrString(PlayarrString.LibraryOpenWork, "title" to work.title),
                badge = null,
            ) {
                AuthenticatedArtwork(
                    work = work,
                    kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
    }
}

/** Web `.tv-episode-card`: a 268 x 150.8 art (radius 13.44) over a 28.8 dp copy row. */
@Composable
private fun WebEpisodeCard(
    onClick: () -> Unit,
    lead: String?,
    title: String,
    badge: String?,
    modifier: Modifier = Modifier,
    cardWidth: Dp = 268.dp,
    artHeight: Dp = 150.8.dp,
    copyTopInset: Dp = 0.dp,
    exportLabel: String? = null,
    art: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    Box(
        modifier
            .width(cardWidth)
            .onFocusChanged { focused = it.isFocused }
            .clickable(onClick = onClick)
            // The card reads as its visible copy: number, lead and title.
            .semantics { contentDescription = listOfNotNull(badge, lead, title).joinToString(" ") },
    ) {
    Column(Modifier.fillMaxWidth().mediaCardLift(focused)) {
        WebShadowedBox(
            shadows = if (focused) webCardFocusShadows else webCardRestShadows,
            shape = RoundedCornerShape(13.44.dp),
            focusGlow = focused,
            modifier = Modifier.fillMaxWidth().height(artHeight),
            innerModifier = Modifier.parityBackground("container", WebSurfaceSoft, radius = 13.44f),
        ) {
            WebEpisodeArt { art() }
            badge?.let {
                Text(
                    it,
                    color = Color.White,
                    fontSize = 19.2.sp,
                    fontWeight = FontWeight(560),
                    lineHeight = 28.8.sp,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(end = 11.5.dp, bottom = 8.8.dp),
                )
            }
        }
        Row(Modifier.padding(top = copyTopInset).height(28.8.dp).offset(y = if (copyTopInset == 0.dp) 4.dp else 0.dp), verticalAlignment = Alignment.CenterVertically) {
            if (lead != null) {
                Text(lead, color = if (focused) WebInkMax else WebInkMuted, fontSize = 8.832.sp, fontWeight = FontWeight.Bold, modifier = Modifier.width(26.5.dp).offset(y = if (copyTopInset == 0.dp) 1.dp else 0.dp))
            } else {
                Spacer(Modifier.width(33.dp))
            }
            Text(title, color = if (focused) WebInkMax else WebInk, fontSize = 11.52.sp, fontWeight = FontWeight(610), letterSpacing = (-0.17).sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
    }
}

/** [pageInset]: the phone page gutter; the row then scrolls to the screen edges, as web's `.tv-media-track-scroll` does. */
@Composable
private fun DetailCreditsRail(credits: List<CreditResponse>, television: Boolean = false, pageInset: Dp = 0.dp) {
    if (television) {
        // Web `.tv-cast-track`: 152 dp cards 25 dp apart under the track heading, 103 dp headshots, 36 dp further below the chapters track.
        Box(Modifier.padding(top = 36.dp)) {
            WebMediaTrack(playarrString(PlayarrString.DetailCast), playarrString(PlayarrString.DetailCastCount, "count" to credits.size)) {
                items(credits, key = CreditResponse::id) { credit -> DetailCreditCard(credit, 152.dp, 103.dp) }
            }
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(playarrString(PlayarrString.DetailCast), color = WebInk, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = pageInset))
        LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(horizontal = pageInset, vertical = 4.dp)) {
            items(credits, key = CreditResponse::id) { credit ->
                DetailCreditCard(credit, 104.dp, 78.dp)
            }
        }
    }
}

@Composable
private fun DetailCreditCard(credit: CreditResponse, width: androidx.compose.ui.unit.Dp, avatar: androidx.compose.ui.unit.Dp) {
    Column(Modifier.width(width), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            Modifier
                .size(avatar)
                .clip(CircleShape)
                .background(WebSurfaceSoft),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                credit.person.name.firstOrNull()?.uppercase() ?: "?",
                color = WebInkMuted,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
            )
            credit.person.headshotUrl?.let { url ->
                AsyncImage(
                    model = url,
                    contentDescription = credit.person.name,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
        Text(
            credit.person.name,
            color = WebInk,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 7.dp),
        )
        credit.character?.let {
            Text(it, color = WebInkMuted, fontSize = 9.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun SimilarWorksRail(
    works: List<Work>,
    serverUrl: String,
    accessToken: String?,
    onOpenWork: (String) -> Unit,
    /** Television: the detail page's D-pad rails, with this rail at [railIndex]. */
    rails: TvRails? = null,
    railIndex: Int = 0,
    /** The phone page gutter; the row then scrolls to the screen edges, as web's `.tv-media-track-scroll` does. */
    pageInset: Dp = 0.dp,
) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(playarrString(PlayarrString.DetailSimilarTitles), color = WebInk, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = pageInset))
        LazyRow(
            state = rails?.rowState(railIndex) ?: androidx.compose.foundation.lazy.rememberLazyListState(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(start = maxOf(pageInset, 4.dp), top = 4.dp, end = maxOf(pageInset, 4.dp), bottom = 4.dp),
        ) {
            itemsIndexed(works, key = { _, work -> work.id }) { index, work ->
                var tileFocused by remember { mutableStateOf(false) }
                // The focus target is the outer box; the lift and shadow are drawn on the content inside it.
                Box(
                    (if (rails != null) Modifier.tvRailItem(rails, railIndex, index) else Modifier)
                        .width(150.dp)
                        .onFocusChanged { tileFocused = it.isFocused }
                        .clickable { onOpenWork(work.id) },
                ) {
                    Column(Modifier.fillMaxWidth().mediaCardLift(tileFocused)) {
                        WebShadowedBox(
                            shadows = if (tileFocused) webCardFocusShadows else webCardRestShadows,
                            shape = RoundedCornerShape(10.dp),
                            focusGlow = tileFocused,
                            modifier = Modifier.fillMaxWidth().aspectRatio(16f / 9f),
                            innerModifier = Modifier.background(WebSurfaceSoft),
                        ) {
                            AuthenticatedArtwork(
                                work = work,
                                kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                                serverUrl = serverUrl,
                                accessToken = accessToken,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.fillMaxSize(),
                            )
                        }
                        Text(
                            work.title,
                            color = WebInk,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(top = 7.dp),
                        )
                    }
                }
            }
        }
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun ExperienceMusicDetailContent(
    detail: WorkDetail,
    children: WorkChildren.Artist,
    progressByMedia: Map<String, WatchProgress>,
    initialMediaFileId: String?,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    canDownload: Boolean,
    onPlay: (mediaFileId: String, albumId: String) -> Unit,
    onAddToPlaylist: (trackId: String) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    musicTransport: MusicInlineTransportState? = null,
) {
    val language = LocalPlayarrLanguage.current
    val colors = resolveMusicDetailThemeColors(PlayarrWebTheme.palette)
    ReportDetailSection(detail.work.kind)
    val albums = remember(children) {
        children.albums.filter { album -> album.tracks.any { it.mediaFileId != null } }
    }
    val artistAlbumIds = remember(albums) { albums.mapTo(hashSetOf()) { it.album.id } }
    val initialSelection = remember(detail.work.id, albums, initialMediaFileId) {
        resolvePlayarrMusicSelection(albums, initialMediaFileId)
    }
    var selectedAlbumId by remember(detail.work.id, albums, initialMediaFileId) {
        mutableStateOf(initialSelection?.albumId)
    }
    var selectedTrackId by remember(detail.work.id, albums, initialMediaFileId) {
        mutableStateOf(initialSelection?.trackId)
    }
    val selectedAlbumIndex = remember(albums, selectedAlbumId) {
        resolveInitialFocusedAlbumIndex(albums.map { it.album.id }, selectedAlbumId).coerceAtLeast(0)
    }
    val selectedAlbum = albums.getOrNull(selectedAlbumIndex)
    val selectedTracks = selectedAlbum?.tracks?.filter { it.mediaFileId != null }.orEmpty()
    val selectedTrack = selectedTracks.firstOrNull { it.track.id == selectedTrackId } ?: selectedTracks.firstOrNull()
    val posterUrl = remember(detail.work.id) {
        detail.work.images.firstOrNull { it.kind == ImageKind.Poster }?.url
    }

    // Web `MusicDetail`: each album carries a focus target and the selected album carries data-tv-focus-default.
    val albumFocusRequesters = remember(detail.work.id, albums.map { it.album.id }) {
        albums.associate { it.album.id to FocusRequester() }
    }
    val transportScrubberFocus = remember { FocusRequester() }
    val transportPlayFocus = remember { FocusRequester() }
    val firstTrackFocus = remember(selectedAlbum?.album?.id) { FocusRequester() }
    val artistTransportActive = isArtistTransportActive(artistAlbumIds, musicTransport)
    val coroutineScope = androidx.compose.runtime.rememberCoroutineScope()
    var transportBandHasFocus by remember { mutableStateOf(false) }
    var previousTransportActive by remember { mutableStateOf(artistTransportActive) }
    LaunchedEffect(artistTransportActive) {
        val transitioned = previousTransportActive != artistTransportActive
        previousTransportActive = artistTransportActive
        if (transitioned && isTelevision && transportBandHasFocus) {
            withFrameNanos { }
            runCatching { transportPlayFocus.requestFocus() }
        }
    }

    if (isTelevision && albums.isNotEmpty()) {
        TvDefaultFocusEffect(detail.work.id) {
            withFrameNanos { }
            val targetId = selectedAlbum?.album?.id ?: albums.firstOrNull()?.album?.id
            if (targetId != null) {
                runCatching { albumFocusRequesters[targetId]?.requestFocus() }
            }
        }
    }

    val selectAlbumAtIndex: (Int, Boolean) -> Unit = { targetIndex, moveFocus ->
        val nextAlbum = albums.getOrNull(targetIndex)
        if (nextAlbum != null) {
            selectedAlbumId = nextAlbum.album.id
            selectedTrackId = nextAlbum.tracks.firstOrNull { it.mediaFileId != null }?.track?.id
            if (moveFocus) {
                runCatching { albumFocusRequesters[nextAlbum.album.id]?.requestFocus() }
            }
        }
    }

    val playSelectedTrack: () -> Unit = {
        val album = selectedAlbum
        val track = selectedTrack ?: selectedTracks.firstOrNull()
        val mediaFileId = track?.mediaFileId
        if (album != null && mediaFileId != null) {
            selectedAlbumId = album.album.id
            selectedTrackId = track.track.id
            onPlay(mediaFileId, album.album.id)
        }
    }

    val albumDownloads = remember(selectedAlbum, detail.work.id, detail.work.title, posterUrl) {
        selectedAlbum?.tracks?.mapNotNull { track ->
            track.mediaFileId?.let {
                DownloadCandidate(it, detail.work.id, track.track.title, detail.work.title, posterUrl, "track")
            }
        }.orEmpty()
    }

    Box(Modifier.fillMaxSize().background(colors.surface)) {
        HeroBackdropStack {
            if (detail.work.images.any { it.kind == ImageKind.Backdrop }) {
                AuthenticatedArtwork(
                    work = detail.work,
                    kinds = listOf(ImageKind.Backdrop),
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.heroBackdrop(isTelevision, 0.58f, 0.42f),
                    heroStyle = true,
                )
            } else if (selectedAlbum != null) {
                AuthenticatedAlbumArtwork(
                    artistWork = detail.work,
                    albumId = selectedAlbum.album.id,
                    serverUrl = serverUrl,
                    accessToken = accessToken,
                    modifier = Modifier.heroBackdrop(isTelevision, 0.58f, 0.42f),
                    heroStyle = true,
                )
            }
            Box(Modifier.fillMaxSize().heroScrim(isTelevision))
        }

        val headerClear = if (isTelevision) 138.dp else webPhoneInsets().asPaddingValues().calculateTopPadding() + 46.dp
        val density = LocalDensity.current

        if (albums.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        start = playarrPageMetrics(isTelevision).start,
                        end = if (isTelevision) 64.dp else 16.dp,
                        top = headerClear + 24.dp,
                    ),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        playarrString(PlayarrString.MusicNoAlbumsTitle),
                        color = colors.ink,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(
                        playarrString(PlayarrString.MusicNoAlbumsDescription),
                        color = colors.inkMuted,
                    )
                }
            }
        } else if (isTelevision) {
            // TV layout mirrors web MusicDetail.tsx: album details sit in the left column beside the cover flow,
            // inline transport band, and scrollable track list on the right.
            val trackListState = androidx.compose.foundation.lazy.rememberLazyListState()
            val trackSpec = remember(density) {
                MinimalBringIntoViewSpec(with(density) { 8.dp.toPx() }, with(density) { 64.dp.toPx() })
            }
            LaunchedEffect(selectedAlbum?.album?.id) {
                trackListState.scrollToItem(0)
            }
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        start = playarrPageMetrics(true).start,
                        end = 48.dp,
                        top = headerClear,
                        bottom = 24.dp,
                    ),
                horizontalArrangement = Arrangement.spacedBy(28.dp),
            ) {
                Box(
                    modifier = Modifier
                        .weight(0.32f)
                        .widthIn(max = 440.dp)
                        .fillMaxHeight()
                        .padding(top = 54.dp),
                ) {
                    MusicAlbumDetailsCopy(
                        detail = detail,
                        selectedAlbum = selectedAlbum,
                        selectedTrack = selectedTrack,
                        trackCount = selectedTracks.size,
                        colors = colors,
                        isTelevision = true,
                        language = language,
                    )
                }
                Column(
                    modifier = Modifier.weight(0.68f).fillMaxHeight(),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    MusicAlbumCoverFlow(
                        albums = albums,
                        artist = detail.work,
                        artistAlbumIds = artistAlbumIds,
                        selectedIndex = selectedAlbumIndex,
                        transport = musicTransport,
                        colors = colors,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        isTelevision = true,
                        albumFocusRequesters = albumFocusRequesters,
                        onSelectIndex = { nextIndex, moveFocus -> selectAlbumAtIndex(nextIndex, moveFocus) },
                        onPlayAlbum = { album ->
                            val firstTrack = album.tracks.firstOrNull { it.mediaFileId != null }
                            selectedAlbumId = album.album.id
                            selectedTrackId = firstTrack?.track?.id
                            firstTrack?.mediaFileId?.let { onPlay(it, album.album.id) }
                        },
                        onMoveDown = {
                            if (artistTransportActive) {
                                runCatching { transportScrubberFocus.requestFocus() }
                            } else {
                                runCatching { transportPlayFocus.requestFocus() }
                            }
                        },
                        modifier = Modifier.fillMaxWidth().height(330.dp),
                    )
                    MusicInlineTransportBand(
                        selectedAlbum = selectedAlbum,
                        selectedTrack = selectedTrack,
                        artistTransportActive = artistTransportActive,
                        transport = musicTransport,
                        colors = colors,
                        isTelevision = true,
                        canDownload = canDownload,
                        albumDownloads = albumDownloads,
                        scrubberFocusRequester = transportScrubberFocus,
                        playFocusRequester = transportPlayFocus,
                        onPlaySelected = playSelectedTrack,
                        onDownloadAlbum = { onDownload(albumDownloads) },
                        onMoveUp = {
                            selectedAlbum?.album?.id?.let { id ->
                                runCatching { albumFocusRequesters[id]?.requestFocus() }
                            }
                        },
                        onMoveDown = {
                            coroutineScope.launch {
                                if (trackListState.firstVisibleItemIndex > 0 || trackListState.firstVisibleItemScrollOffset > 0) {
                                    trackListState.scrollToItem(0)
                                    withFrameNanos { }
                                }
                                runCatching { firstTrackFocus.requestFocus() }
                            }
                        },
                        onFocusChanged = { transportBandHasFocus = it },
                        modifier = Modifier.fillMaxWidth().widthIn(max = 720.dp).align(Alignment.CenterHorizontally),
                    )
                    selectedAlbum?.let { album ->
                        androidx.compose.runtime.CompositionLocalProvider(
                            androidx.compose.foundation.gestures.LocalBringIntoViewSpec provides trackSpec,
                        ) {
                            LazyColumn(
                                state = trackListState,
                                modifier = Modifier.fillMaxWidth().weight(1f),
                                contentPadding = PaddingValues(top = 4.dp, bottom = 52.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                item(key = "album-header-${album.album.id}") {
                                    MusicTrackListHeader(
                                        album = album,
                                        trackCount = selectedTracks.size,
                                        colors = colors,
                                        canDownload = canDownload,
                                        albumDownloads = albumDownloads,
                                        onDownload = { onDownload(albumDownloads) },
                                    )
                                }
                                itemsIndexed(selectedTracks, key = { _, track -> track.track.id }) { index, track ->
                                    MusicTrackRow(
                                        track = track,
                                        artistWorkId = detail.work.id,
                                        artistTitle = detail.work.title,
                                        posterUrl = posterUrl,
                                        canDownload = canDownload,
                                        progress = track.mediaFileId?.let(progressByMedia::get),
                                        selected = track.track.id == selectedTrack?.track?.id,
                                        colors = colors,
                                        focusRequester = if (index == 0) firstTrackFocus else null,
                                        onMoveUp = if (index == 0) {
                                            { runCatching { transportPlayFocus.requestFocus() } }
                                        } else {
                                            null
                                        },
                                        onSelect = { selectedTrackId = track.track.id },
                                        onPlay = {
                                            selectedTrackId = track.track.id
                                            track.mediaFileId?.let { onPlay(it, album.album.id) }
                                        },
                                        onAddToPlaylist = { onAddToPlaylist(track.track.id) },
                                        onDownload = { candidate -> onDownload(listOf(candidate)) },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        } else {
            // Phone layout mirrors web MusicDetail.tsx mobile rules: cover flow first, inline transport band,
            // album details below the art (so switching albums never moves the art), then the track list.
            val contentTop = headerClear + 12.dp
            val pageState = androidx.compose.foundation.lazy.rememberLazyListState()
            val pageSpec = remember(density, contentTop) {
                MinimalBringIntoViewSpec(with(density) { contentTop.toPx() }, with(density) { 118.dp.toPx() })
            }
            val phoneGutter = 16.dp
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.foundation.gestures.LocalBringIntoViewSpec provides pageSpec,
            ) {
                LazyColumn(
                    state = pageState,
                    modifier = Modifier.fillMaxSize().maskedUnderHeader(pageState, headerClear),
                    contentPadding = PaddingValues(top = contentTop, bottom = 110.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    item(key = "cover-flow") {
                        MusicAlbumCoverFlow(
                            albums = albums,
                            artist = detail.work,
                            artistAlbumIds = artistAlbumIds,
                            selectedIndex = selectedAlbumIndex,
                            transport = musicTransport,
                            colors = colors,
                            serverUrl = serverUrl,
                            accessToken = accessToken,
                            isTelevision = false,
                            albumFocusRequesters = albumFocusRequesters,
                            onSelectIndex = { nextIndex, _ -> selectAlbumAtIndex(nextIndex, false) },
                            onPlayAlbum = { album ->
                                val firstTrack = album.tracks.firstOrNull { it.mediaFileId != null }
                                selectedAlbumId = album.album.id
                                selectedTrackId = firstTrack?.track?.id
                                firstTrack?.mediaFileId?.let { onPlay(it, album.album.id) }
                            },
                            onMoveDown = {
                                if (artistTransportActive) {
                                    runCatching { transportScrubberFocus.requestFocus() }
                                } else {
                                    runCatching { transportPlayFocus.requestFocus() }
                                }
                            },
                            modifier = Modifier.fillMaxWidth().height(290.dp),
                        )
                    }
                    item(key = "transport-band") {
                        MusicInlineTransportBand(
                            selectedAlbum = selectedAlbum,
                            selectedTrack = selectedTrack,
                            artistTransportActive = artistTransportActive,
                            transport = musicTransport,
                            colors = colors,
                            isTelevision = false,
                            canDownload = canDownload,
                            albumDownloads = albumDownloads,
                            scrubberFocusRequester = transportScrubberFocus,
                            playFocusRequester = transportPlayFocus,
                            onPlaySelected = playSelectedTrack,
                            onDownloadAlbum = { onDownload(albumDownloads) },
                            onMoveUp = null,
                            onMoveDown = null,
                            modifier = Modifier.fillMaxWidth().padding(horizontal = phoneGutter),
                        )
                    }
                    item(key = "album-details") {
                        Box(Modifier.fillMaxWidth().padding(horizontal = phoneGutter)) {
                            MusicAlbumDetailsCopy(
                                detail = detail,
                                selectedAlbum = selectedAlbum,
                                selectedTrack = selectedTrack,
                                trackCount = selectedTracks.size,
                                colors = colors,
                                isTelevision = false,
                                language = language,
                            )
                        }
                    }
                    selectedAlbum?.let { album ->
                        item(key = "album-header-${album.album.id}") {
                            Box(Modifier.fillMaxWidth().padding(horizontal = phoneGutter)) {
                                MusicTrackListHeader(
                                    album = album,
                                    trackCount = selectedTracks.size,
                                    colors = colors,
                                    canDownload = canDownload,
                                    albumDownloads = albumDownloads,
                                    onDownload = { onDownload(albumDownloads) },
                                )
                            }
                        }
                        itemsIndexed(selectedTracks, key = { _, track -> track.track.id }) { _, track ->
                            Box(Modifier.fillMaxWidth().padding(horizontal = phoneGutter)) {
                                MusicTrackRow(
                                    track = track,
                                    artistWorkId = detail.work.id,
                                    artistTitle = detail.work.title,
                                    posterUrl = posterUrl,
                                    canDownload = canDownload,
                                    progress = track.mediaFileId?.let(progressByMedia::get),
                                    selected = track.track.id == selectedTrack?.track?.id,
                                    colors = colors,
                                    onSelect = { selectedTrackId = track.track.id },
                                    onPlay = {
                                        selectedTrackId = track.track.id
                                        track.mediaFileId?.let { onPlay(it, album.album.id) }
                                    },
                                    onAddToPlaylist = { onAddToPlaylist(track.track.id) },
                                    onDownload = { candidate -> onDownload(listOf(candidate)) },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun MusicAlbumDetailsCopy(
    detail: WorkDetail,
    selectedAlbum: AlbumDetail?,
    selectedTrack: TrackDetail?,
    trackCount: Int,
    colors: MusicDetailThemeColors,
    isTelevision: Boolean,
    language: PlayarrLanguageState,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            (
                selectedAlbum?.album?.albumType?.name?.replace('_', ' ')
                    ?: detail.work.genres.firstOrNull()
                    ?: playarrString(PlayarrString.MusicArtist)
                ).uppercase(language.locale),
            color = colors.kicker,
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
        )
        Text(
            selectedAlbum?.album?.title ?: detail.work.title,
            color = colors.ink,
            fontSize = if (isTelevision) 42.sp else 28.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(detail.work.title, color = colors.inkSoft, fontWeight = FontWeight.SemiBold, fontSize = 12.sp)
            selectedAlbum?.album?.let { album ->
                val label = album.releaseDate?.year?.toString()
                    ?: album.albumType.name.replace('_', ' ')
                Text(label, color = colors.inkMuted, fontSize = 12.sp)
                Text(
                    playarrString(
                        PlayarrString.MusicTrackCount,
                        "count" to trackCount,
                        "unit" to playarrString(
                            if (trackCount == 1) PlayarrString.MusicTrackSingular else PlayarrString.MusicTrackPlural,
                        ),
                    ),
                    color = colors.inkMuted,
                    fontSize = 12.sp,
                )
            }
            detail.work.genres.take(3).forEach { genre ->
                Text(genre, color = colors.inkMuted, fontSize = 12.sp)
            }
        }
        selectedTrack?.let { track ->
            Text(
                "${track.track.title} · ${formatMusicDurationLabel(track.track.durationSeconds)}",
                color = colors.inkSoft,
                fontSize = if (isTelevision) 16.sp else 15.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text(
            detail.work.overview?.takeIf(String::isNotBlank)
                ?: playarrString(PlayarrString.MusicOverviewFallback),
            color = colors.inkSoft,
            fontSize = 13.sp,
            maxLines = 4,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun MusicAlbumCoverFlow(
    albums: List<AlbumDetail>,
    artist: Work,
    artistAlbumIds: Set<String>,
    selectedIndex: Int,
    transport: MusicInlineTransportState?,
    colors: MusicDetailThemeColors,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    albumFocusRequesters: Map<String, FocusRequester>,
    onSelectIndex: (index: Int, moveFocus: Boolean) -> Unit,
    onPlayAlbum: (AlbumDetail) -> Unit,
    onMoveDown: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val cardSize = if (isTelevision) 196.dp else 158.dp
    val cardSizePx = with(density) { cardSize.toPx() }
    var dragAccumulated by remember { mutableStateOf(0f) }
    val swipeThresholdPx = with(density) { 40.dp.toPx() }

    BoxWithConstraints(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .pointerInput(albums.size, selectedIndex) {
                if (albums.size <= 1) return@pointerInput
                detectHorizontalDragGestures(
                    onDragStart = { dragAccumulated = 0f },
                    onDragEnd = { dragAccumulated = 0f },
                    onDragCancel = { dragAccumulated = 0f },
                    onHorizontalDrag = { _, dragAmount ->
                        dragAccumulated += dragAmount
                        if (dragAccumulated <= -swipeThresholdPx) {
                            dragAccumulated = 0f
                            onSelectIndex(stepMusicAlbumIndex(selectedIndex, 1, albums.size), false)
                        } else if (dragAccumulated >= swipeThresholdPx) {
                            dragAccumulated = 0f
                            onSelectIndex(stepMusicAlbumIndex(selectedIndex, -1, albums.size), false)
                        }
                    },
                )
            },
        contentAlignment = Alignment.Center,
    ) {
        albums.forEachIndexed { index, album ->
            val transform = musicCoverFlowTransform(index, selectedIndex, albums.size)
            if (transform.distance > 4) return@forEachIndexed
            androidx.compose.runtime.key(album.album.id) {
            val isPlaying = isMusicAlbumPlaying(album.album.id, artistAlbumIds, transport)
            val animSpec = tween<Float>(durationMillis = if (isTelevision) 220 else 300, easing = PlayarrFocusEasing)
            val translationX by animateFloatAsState(
                targetValue = transform.xFraction * cardSizePx,
                animationSpec = animSpec,
                label = "coverFlowX-${album.album.id}",
            )
            val rotationY by animateFloatAsState(
                targetValue = transform.rotationYDeg,
                animationSpec = animSpec,
                label = "coverFlowRot-${album.album.id}",
            )
            val scale by animateFloatAsState(
                targetValue = transform.scale,
                animationSpec = animSpec,
                label = "coverFlowScale-${album.album.id}",
            )
            val alpha by animateFloatAsState(
                targetValue = transform.alpha,
                animationSpec = tween<Float>(durationMillis = if (isTelevision) 140 else 240),
                label = "coverFlowAlpha-${album.album.id}",
            )
            var focused by remember(album.album.id) { mutableStateOf(false) }
            val requester = albumFocusRequesters[album.album.id]

            Column(
                modifier = Modifier
                    .width(cardSize)
                    .zIndex(transform.zIndex)
                    .graphicsLayer {
                        this.translationX = translationX
                        this.rotationY = rotationY
                        this.scaleX = scale
                        this.scaleY = scale
                        this.alpha = alpha
                        cameraDistance = 12f * density.density
                    }
                    .then(if (requester != null) Modifier.focusRequester(requester) else Modifier)
                    .onFocusChanged { state ->
                        focused = state.isFocused
                        if (state.isFocused && !transform.isSelected) {
                            onSelectIndex(index, false)
                        }
                    }
                    .onPreviewKeyEvent { event ->
                        if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                        when (event.key) {
                            Key.DirectionLeft -> {
                                onSelectIndex(stepMusicAlbumIndex(selectedIndex, -1, albums.size), true)
                                true
                            }
                            Key.DirectionRight -> {
                                onSelectIndex(stepMusicAlbumIndex(selectedIndex, 1, albums.size), true)
                                true
                            }
                            Key.DirectionDown -> {
                                onMoveDown()
                                true
                            }
                            else -> false
                        }
                    }
                    .clickable(enabled = transform.isInteractive) {
                        if (transform.isSelected) {
                            onPlayAlbum(album)
                        } else {
                            onSelectIndex(index, isTelevision)
                        }
                    },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                WebShadowedBox(
                    shadows = if (focused && transform.isSelected) webCardFocusShadows else webCardRestShadows,
                    shape = RoundedCornerShape(12.dp),
                    focusGlow = focused && transform.isSelected,
                    modifier = Modifier
                        .fillMaxWidth()
                        .aspectRatio(1f)
                        .mediaCardLift(focused && transform.isSelected),
                    innerModifier = Modifier.background(colors.coverFallback),
                ) {
                    AuthenticatedAlbumArtwork(
                        artistWork = artist,
                        albumId = album.album.id,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        modifier = Modifier.fillMaxSize(),
                    )
                    if (isPlaying) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .background(
                                    Brush.verticalGradient(
                                        listOf(Color.Transparent, colors.visualiserScrimTop, colors.visualiserScrimBottom),
                                    ),
                                ),
                            contentAlignment = Alignment.BottomCenter,
                        ) {
                            PlayarrMusicVisualiser(
                                active = true,
                                modifier = Modifier.padding(bottom = 14.dp),
                            )
                        }
                    }
                }
                if (transform.isSelected) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        Text(
                            album.album.title,
                            color = colors.selectedCaption,
                            fontSize = if (isTelevision) 14.sp else 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            album.album.releaseDate?.year?.toString()
                                ?: album.album.albumType.name.replace('_', ' '),
                            color = colors.inkMuted,
                            fontSize = 11.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
            }
        }
    }
}

@Composable
private fun MusicInlineTransportBand(
    selectedAlbum: AlbumDetail?,
    selectedTrack: TrackDetail?,
    artistTransportActive: Boolean,
    transport: MusicInlineTransportState?,
    colors: MusicDetailThemeColors,
    isTelevision: Boolean,
    canDownload: Boolean,
    albumDownloads: List<DownloadCandidate>,
    scrubberFocusRequester: FocusRequester,
    playFocusRequester: FocusRequester,
    onPlaySelected: () -> Unit,
    onDownloadAlbum: () -> Unit,
    onMoveUp: (() -> Unit)?,
    onMoveDown: (() -> Unit)?,
    onFocusChanged: (Boolean) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    val active = artistTransportActive && transport != null
    val title = if (active) {
        transport?.activeTitle ?: selectedTrack?.track?.title ?: selectedAlbum?.album?.title.orEmpty()
    } else {
        selectedTrack?.track?.title ?: selectedAlbum?.album?.title.orEmpty()
    }
    val progress = if (active) musicTransportProgress(transport!!.positionMs, transport.durationMs) else 0f
    var scrubbing by remember { mutableStateOf(false) }
    var scrubValue by remember { mutableStateOf(0f) }
    val displayProgress = if (scrubbing) scrubValue else progress

    Surface(
        color = colors.transportBackground,
        shape = RoundedCornerShape(14.dp),
        modifier = modifier
            .onFocusChanged { onFocusChanged(it.hasFocus) }
            .border(1.dp, colors.transportBorder, RoundedCornerShape(14.dp)),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (active && transport != null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        formatMusicTransportTime(transport.positionMs),
                        color = colors.inkMuted,
                        fontSize = 11.sp,
                    )
                    androidx.compose.material3.Slider(
                        value = displayProgress,
                        onValueChange = { next ->
                            scrubbing = true
                            scrubValue = next
                        },
                        onValueChangeFinished = {
                            val seekMs = resolveMusicScrubSeekMs(scrubbing, scrubValue, transport.durationMs)
                            scrubbing = false
                            if (seekMs != null) {
                                transport.onSeekTo(seekMs)
                            }
                        },
                        colors = androidx.compose.material3.SliderDefaults.colors(
                            thumbColor = colors.transportFill,
                            activeTrackColor = colors.transportFill,
                            inactiveTrackColor = colors.transportTrack,
                        ),
                        modifier = Modifier
                            .weight(1f)
                            .focusRequester(scrubberFocusRequester)
                            .onPreviewKeyEvent { event ->
                                if (event.type == KeyEventType.KeyUp) {
                                    return@onPreviewKeyEvent event.key == Key.DirectionUp || event.key == Key.DirectionDown
                                }
                                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                                when (event.key) {
                                    Key.DirectionUp -> {
                                        onMoveUp?.invoke()
                                        onMoveUp != null
                                    }
                                    Key.DirectionDown -> {
                                        runCatching { playFocusRequester.requestFocus() }
                                        true
                                    }
                                    else -> false
                                }
                            },
                    )
                    Text(
                        formatMusicTransportTime(transport.durationMs),
                        color = colors.inkMuted,
                        fontSize = 11.sp,
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        title,
                        color = colors.ink,
                        fontSize = if (isTelevision) 14.sp else 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    PlayarrIconButton(
                        onClick = transport.onPrevious,
                        enabled = transport.canPrevious,
                        contentDescription = playarrString(PlayarrString.CalendarPrevious),
                    ) {
                        Icon(
                            Icons.Outlined.SkipPrevious,
                            contentDescription = null,
                            tint = if (transport.canPrevious) colors.ink else colors.inkMuted.copy(alpha = 0.4f),
                        )
                    }
                    PlayarrIconButton(
                        onClick = transport.onTogglePlayback,
                        contentDescription = playarrString(
                            if (transport.isPlaying) PlayarrString.PlayerPause else PlayarrString.PlayerPlay,
                        ),
                        modifier = Modifier
                            .focusRequester(playFocusRequester)
                            .onPreviewKeyEvent { event ->
                                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                                when (event.key) {
                                    Key.DirectionUp -> {
                                        runCatching { scrubberFocusRequester.requestFocus() }
                                        true
                                    }
                                    Key.DirectionDown -> {
                                        onMoveDown?.invoke()
                                        onMoveDown != null
                                    }
                                    else -> false
                                }
                            },
                    ) {
                        Icon(
                            if (transport.isPlaying) Icons.Outlined.Pause else Icons.Outlined.PlayArrow,
                            contentDescription = null,
                            tint = colors.accent,
                        )
                    }
                    PlayarrIconButton(
                        onClick = transport.onNext,
                        enabled = transport.canNext,
                        contentDescription = playarrString(PlayarrString.CalendarNext),
                    ) {
                        Icon(
                            Icons.Outlined.SkipNext,
                            contentDescription = null,
                            tint = if (transport.canNext) colors.ink else colors.inkMuted.copy(alpha = 0.4f),
                        )
                    }
                }
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            title,
                            color = colors.ink,
                            fontSize = if (isTelevision) 14.sp else 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        selectedTrack?.let { track ->
                            Text(
                                formatMusicDurationLabel(track.track.durationSeconds),
                                color = colors.inkMuted,
                                fontSize = 11.sp,
                            )
                        }
                    }
                    if (canDownload && albumDownloads.isNotEmpty() && selectedAlbum != null) {
                        PlayarrIconButton(
                            onClick = onDownloadAlbum,
                            contentDescription = playarrString(
                                PlayarrString.DetailDownloadTitle,
                                "title" to selectedAlbum.album.title,
                            ),
                        ) {
                            Icon(Icons.Outlined.Download, contentDescription = null, tint = colors.inkMuted)
                        }
                    }
                    PlayarrIconButton(
                        onClick = onPlaySelected,
                        contentDescription = playarrString(PlayarrString.DetailPlayTitle, "title" to title),
                        modifier = Modifier
                            .focusRequester(playFocusRequester)
                            .onPreviewKeyEvent { event ->
                                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                                when (event.key) {
                                    Key.DirectionUp -> {
                                        onMoveUp?.invoke()
                                        onMoveUp != null
                                    }
                                    Key.DirectionDown -> {
                                        onMoveDown?.invoke()
                                        onMoveDown != null
                                    }
                                    else -> false
                                }
                            },
                    ) {
                        Icon(Icons.Outlined.PlayArrow, contentDescription = null, tint = colors.accent)
                    }
                }
            }
        }
    }
}

@Composable
private fun MusicTrackListHeader(
    album: AlbumDetail,
    trackCount: Int,
    colors: MusicDetailThemeColors,
    canDownload: Boolean,
    albumDownloads: List<DownloadCandidate>,
    onDownload: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                album.album.title,
                color = colors.ink,
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                playarrString(
                    PlayarrString.MusicTrackCount,
                    "count" to trackCount,
                    "unit" to playarrString(
                        if (trackCount == 1) PlayarrString.MusicTrackSingular else PlayarrString.MusicTrackPlural,
                    ),
                ),
                color = colors.inkMuted,
                fontSize = 11.sp,
            )
        }
        if (canDownload && albumDownloads.isNotEmpty()) {
            PlayarrIconButton(
                onClick = onDownload,
                contentDescription = playarrString(
                    PlayarrString.DetailDownloadTitle,
                    "title" to album.album.title,
                ),
            ) {
                Icon(Icons.Outlined.Download, contentDescription = null, tint = colors.ink)
            }
        }
    }
}

/** Phone search: how far "Other sources" moves from its grid row, under the results or as the only section. */
internal fun phoneSearchExtrasShift(hasResults: Boolean): Dp = if (hasResults) (-15).dp else 6.dp

@Composable
private fun MusicTrackRow(
    track: TrackDetail,
    artistWorkId: String,
    artistTitle: String,
    posterUrl: String?,
    canDownload: Boolean,
    progress: WatchProgress?,
    selected: Boolean,
    colors: MusicDetailThemeColors = resolveMusicDetailThemeColors(PlayarrWebTheme.palette),
    focusRequester: FocusRequester? = null,
    onMoveUp: (() -> Unit)? = null,
    onSelect: () -> Unit,
    onPlay: () -> Unit,
    onAddToPlaylist: () -> Unit,
    onDownload: (DownloadCandidate) -> Unit,
) {
    val mediaFileId = track.mediaFileId ?: return
    var focused by remember(track.track.id) { mutableStateOf(false) }
    Surface(
        onClick = onPlay,
        color = if (selected && !focused) colors.trackRowSelected else colors.trackRowRest,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .webFocusRing(focused, radius = 12.dp, offset = -3.dp)
            .onFocusChanged {
                focused = it.isFocused
                if (it.isFocused) onSelect()
            }
            .onPreviewKeyEvent { event ->
                if (onMoveUp != null && event.type == KeyEventType.KeyDown && event.key == Key.DirectionUp) {
                    onMoveUp()
                    true
                } else {
                    false
                }
            },
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(track.track.trackNumber.toString().padStart(2, '0'), color = colors.inkMuted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            Text(track.track.title, color = colors.ink, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(formatMusicDurationLabel(track.track.durationSeconds), color = colors.inkMuted, fontSize = 11.sp)
            if (shouldShowPlayarrUnwatchedDot(progress, progressLoaded = true)) {
                PlayarrUnwatchedDot(Modifier.size(8.dp))
            }
            PlayarrIconButton(onClick = onAddToPlaylist, contentDescription = playarrString(
                        PlayarrString.MusicAddTrackToPlaylist,
                        "title" to track.track.title,
                    )) {
                Icon(
                    Icons.Outlined.Add,
                    contentDescription = null,
                    tint = colors.inkMuted)
            }
            if (canDownload) {
                PlayarrIconButton(
                    onClick = {
                        onDownload(DownloadCandidate(mediaFileId, artistWorkId, track.track.title, artistTitle, posterUrl, "track"))
                    },
                    contentDescription = playarrString(
                            PlayarrString.DetailDownloadTitle,
                            "title" to track.track.title,
                        ),
                ) {
                    Icon(
                        Icons.Outlined.Download,
                        contentDescription = null,
                        tint = colors.inkMuted)
                }
            }
            Icon(
                Icons.Outlined.PlayArrow,
                contentDescription = playarrString(PlayarrString.DetailPlayTitle, "title" to track.track.title),
                tint = colors.accent,
            )
        }
    }
}

@Composable
private fun formatMusicDurationLabel(seconds: Int?): String =
    if (seconds == null || seconds <= 0) {
        playarrString(PlayarrString.MusicDurationUnavailable)
    } else {
        formatMusicDuration(seconds)
    }

internal fun formatMusicDuration(seconds: Int?): String {
    if (seconds == null || seconds <= 0) return "--:--"
    return "${seconds / 60}:${(seconds % 60).toString().padStart(2, '0')}"
}

internal data class PlayarrMusicSelection(val albumId: String, val trackId: String)

internal fun resolvePlayarrMusicSelection(
    albums: List<AlbumDetail>,
    requestedMediaFileId: String?,
): PlayarrMusicSelection? {
    val requested = requestedMediaFileId?.let { mediaFileId ->
        albums.firstNotNullOfOrNull { album ->
            album.tracks.firstOrNull { it.mediaFileId == mediaFileId }?.let { track ->
                PlayarrMusicSelection(album.album.id, track.track.id)
            }
        }
    }
    if (requested != null) return requested
    return albums.firstNotNullOfOrNull { album ->
        album.tracks.firstOrNull { it.mediaFileId != null }?.let { track ->
            PlayarrMusicSelection(album.album.id, track.track.id)
        }
    }
}

@Composable
private fun DetailChildren(
    detail: WorkDetail,
    onPlay: (String) -> Unit,
    onAddToPlaylist: (String?) -> Unit,
    onDownload: (List<DownloadCandidate>) -> Unit,
    canDownload: Boolean,
    padding: PaddingValues,
    scrollable: Boolean,
) {
    val posterUrl = remember(detail.work.id) { detail.work.images.firstOrNull { it.kind == ImageKind.Poster }?.url }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (scrollable) Modifier.fillMaxHeight().verticalScroll(rememberScrollState()) else Modifier)
            .padding(padding),
        verticalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        when (val children = detail.children) {
            WorkChildren.Movie -> detail.mediaFileId?.let { id ->
                PlayRow(
                    title = playarrString(PlayarrString.DetailPlayTitle, "title" to detail.work.title),
                    available = true,
                    onAddToPlaylist = { onAddToPlaylist(null) },
                    onDownload = if (canDownload) {
                        {
                            onDownload(
                                listOf(DownloadCandidate(id, detail.work.id, detail.work.title, detail.work.title, posterUrl, "movie")),
                            )
                        }
                    } else {
                        null
                    },
                ) { onPlay(id) }
            } ?: Text(playarrString(PlayarrString.DetailNoPlayableMedia), color = WebInkMuted)
            is WorkChildren.Series -> children.seasons.forEach { season ->
                val seasonCandidates = season.episodes.mapNotNull { episode ->
                    episode.mediaFileId?.let {
                        DownloadCandidate(
                            it,
                            detail.work.id,
                            episode.episode.title ?: playarrString(
                                PlayarrString.DetailEpisodeNumber,
                                "number" to episode.episode.episodeNumber,
                            ),
                            detail.work.title,
                            posterUrl,
                            "episode",
                        )
                    }
                }
                SectionHeaderRow(
                    season.season.title ?: playarrString(
                        PlayarrString.DetailSeasonNumber,
                        "number" to season.season.seasonNumber,
                    ),
                    if (canDownload) seasonCandidates else emptyList(),
                ) { onDownload(it) }
                season.episodes.forEach { episode ->
                    val episodeTitle = episode.episode.title ?: playarrString(
                        PlayarrString.DetailEpisodeNumber,
                        "number" to episode.episode.episodeNumber,
                    )
                    PlayRow(
                        title = episodeTitle,
                        available = episode.mediaFileId != null,
                        onAddToPlaylist = { onAddToPlaylist(episode.episode.id) },
                        onDownload = episode.mediaFileId?.takeIf { canDownload }?.let { id ->
                            {
                                onDownload(
                                    listOf(
                                        DownloadCandidate(
                                            id, detail.work.id,
                                            episodeTitle,
                                            detail.work.title, posterUrl, "episode",
                                        ),
                                    ),
                                )
                            }
                        },
                    ) { episode.mediaFileId?.let(onPlay) }
                }
            }
            is WorkChildren.Artist -> children.albums.forEach { album ->
                val albumCandidates = album.tracks.mapNotNull { track ->
                    track.mediaFileId?.let { DownloadCandidate(it, detail.work.id, track.track.title, detail.work.title, posterUrl, "track") }
                }
                SectionHeaderRow(album.album.title, if (canDownload) albumCandidates else emptyList()) { onDownload(it) }
                album.tracks.forEach { track ->
                    PlayRow(
                        title = track.track.title,
                        available = track.mediaFileId != null,
                        onAddToPlaylist = { onAddToPlaylist(track.track.id) },
                        onDownload = track.mediaFileId?.takeIf { canDownload }?.let { id ->
                            { onDownload(listOf(DownloadCandidate(id, detail.work.id, track.track.title, detail.work.title, posterUrl, "track"))) }
                        },
                    ) { track.mediaFileId?.let(onPlay) }
                }
            }
            is WorkChildren.Author -> children.books.forEach { book ->
                PlayRow(
                    title = book.book.title,
                    available = book.mediaFileId != null,
                    onAddToPlaylist = { onAddToPlaylist(book.book.id) },
                    onDownload = book.mediaFileId?.takeIf { canDownload }?.let { id ->
                        { onDownload(listOf(DownloadCandidate(id, detail.work.id, book.book.title, detail.work.title, posterUrl, "book"))) }
                    },
                ) { book.mediaFileId?.let(onPlay) }
            }
        }
    }
}

/** Season/album header, with a "download all" action when at least one child has a resolved `mediaFileId`. */
@Composable
private fun SectionHeaderRow(
    title: String,
    candidates: List<DownloadCandidate>,
    subtitle: String? = null,
    onDownloadAll: (List<DownloadCandidate>) -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = WebInk, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
            if (subtitle != null) Text(subtitle, color = WebInkMuted, fontSize = 10.sp, modifier = Modifier.padding(top = 2.dp))
        }
        if (candidates.isNotEmpty()) {
            PlayarrIconButton(onClick = { onDownloadAll(candidates) }, contentDescription = playarrString(
                        PlayarrString.ContextDownloadCount,
                        "count" to candidates.size,
                    )) {
                Icon(
                    Icons.Outlined.Download,
                    contentDescription = null,
                    tint = WebInkMuted)
            }
        }
    }
}

@Composable
private fun PlayRow(
    title: String,
    available: Boolean,
    onAddToPlaylist: (() -> Unit)? = null,
    onDownload: (() -> Unit)? = null,
    onClick: () -> Unit,
) {
    Surface(
        onClick = onClick,
        enabled = available,
        modifier = Modifier.fillMaxWidth(),
        color = WebSurfaceSoft.copy(alpha = if (available) 0.88f else 0.42f),
        contentColor = WebInk,
        shape = RoundedCornerShape(12.dp),
    ) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, modifier = Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis)
            onAddToPlaylist?.let { add ->
                PlayarrIconButton(onClick = add, contentDescription = playarrString(PlayarrString.ContextAddToPlaylist)) {
                    Icon(
                        Icons.Outlined.Add,
                        contentDescription = null,
                        tint = WebInkMuted)
                }
            }
            onDownload?.let { download ->
                PlayarrIconButton(onClick = download, contentDescription = playarrString(PlayarrString.ContextDownload)) {
                    Icon(
                        Icons.Outlined.Download,
                        contentDescription = null,
                        tint = WebInkMuted)
                }
            }
            Icon(
                Icons.Outlined.PlayArrow,
                contentDescription = playarrString(
                    if (available) PlayarrString.DetailPlay else PlayarrString.DetailUnavailable,
                ),
                tint = if (available) WebAccent else WebInkMuted,
            )
        }
    }
}

/** The sender only ever sends *intent* over Playarr Cast, never a raw negotiated URL -- the receiver does its own negotiation, so no local/on-demand session or transcode profile carries over. */
private fun PlayarrPlaybackQueueItem.playarrCastItemKind(): PlayarrCastItemKind = when {
    music -> PlayarrCastItemKind.Track
    seasonNumber != null && episodeNumber != null -> PlayarrCastItemKind.Episode
    artworkWork?.kind == WorkKind.Movie -> PlayarrCastItemKind.Movie
    else -> PlayarrCastItemKind.Other
}

private fun PlayarrPlaybackQueueItem.toPlayarrCastItem(language: PlayarrLanguageState): PlayarrCastItem = PlayarrCastItem(
    mediaFileId = mediaFileId,
    workId = artworkWork?.id,
    kind = playarrCastItemKind(),
    title = displayTitle(language),
    subtitle = subtitle,
    seasonNumber = seasonNumber,
    episodeNumber = episodeNumber,
    releaseDate = artworkWork?.releaseDate?.toString(),
)

private fun PlayarrPlaybackQueueItem.toPlayarrCastQueueEntry(language: PlayarrLanguageState): PlayarrCastQueueEntry = PlayarrCastQueueEntry(
    mediaFileId = mediaFileId,
    workId = artworkWork?.id,
    kind = playarrCastItemKind(),
    title = displayTitle(language),
    subtitle = subtitle,
    seasonNumber = seasonNumber,
    episodeNumber = episodeNumber,
)

@HiltViewModel
internal class ExperiencePlayerViewModel @Inject constructor(
    val player: PlayarrPlayer,
    private val getPlaybackInfo: GetPlaybackInfoUseCase,
    private val api: PlayarrApi,
    private val serverAccessResolver: PlayarrServerAccessResolver,
    private val downloadRepository: DownloadRepository,
    private val offlineProgressRepository: OfflineProgressRepository,
    private val castSession: PlayarrCastSession,
    private val delegatedDeviceAuth: PlayarrDelegatedDeviceAuth,
) : ViewModel() {
    private val _state = MutableStateFlow<ExperienceLoad<Unit>>(ExperienceLoad.Loading)
    val state = _state.asStateFlow()
    private val _controls = MutableStateFlow(PlayarrPlaybackControls())
    val controls = _controls.asStateFlow()
    private val _suggestions = MutableStateFlow<List<Work>>(emptyList())

    /** End-of-playback suggestions for [suggestionsWorkId]. */
    val suggestions = _suggestions.asStateFlow()
    private var suggestionsWorkId: String? = null
    val castAvailable: Boolean get() = castSession.isAvailable
    val castConnection: StateFlow<PlayarrCastConnectionState> = castSession.connectionState
    val castRoutes: StateFlow<List<PlayarrCastRoute>> = castSession.routes
    private val castReceiverState: StateFlow<PlayarrCastStateMessage?> = castSession.receiverState
    private val _castError = MutableStateFlow<String?>(null)

    /** The receiver's last error (for example `insecure_server`, with its one-step remedy), shown in the cast dialog so a failed cast is never silent. */
    val castError: StateFlow<String?> = _castError.asStateFlow()
    fun clearCastError() { _castError.value = null }
    private val _castingMediaFileId = MutableStateFlow<String?>(null)
    val castingMediaFileId: StateFlow<String?> = _castingMediaFileId.asStateFlow()

    /** While casting a currently-loaded item, shows the RECEIVER's reported track/quality options instead of this device's own (never-negotiated, for this item) local ones -- see this file's Ground Truth notes on the receiver owning negotiation while a cast is active. */
    val effectiveControls: StateFlow<PlayarrPlaybackControls> = combine(
        _controls,
        _castingMediaFileId,
        castReceiverState,
    ) { local, castingId, receiverState ->
        if (castingId != null && receiverState != null && receiverState.mediaFileId == castingId) {
            PlayarrPlaybackControls(
                qualityOptions = receiverState.qualityOptions.map { option ->
                    io.playarr.shared.data.model.PlaybackQualityOption(
                        id = option.id,
                        label = option.label,
                        height = option.height,
                        videoBitrateBps = option.videoBitrateBps,
                    )
                },
                activeQualityId = receiverState.selectedQualityId,
                audioTracks = receiverState.audioTracks.map { track ->
                    io.playarr.shared.data.model.PlaybackAudioTrackOption(
                        id = track.id,
                        streamIndex = 0,
                        label = track.label,
                        language = track.language,
                        isDefault = track.isDefault,
                    )
                },
                selectedAudioTrackId = receiverState.selectedAudioTrackId,
                subtitleTracks = receiverState.subtitleTracks.map { track ->
                    io.playarr.shared.data.model.PlaybackSubtitleTrackOption(
                        id = track.id,
                        streamIndex = 0,
                        label = track.label,
                        language = track.language,
                        // Not used by the remote-controls dialog while
                        // casting (only .id/.label/.language/.isDefault are
                        // ever read there) -- codec/url are local-only
                        // concepts fed to player.prepare(...), which never
                        // runs while a Playarr Cast session is active.
                        codec = "",
                        url = "",
                        isDefault = track.isDefault,
                        forced = track.forced,
                    )
                },
                selectedSubtitleTrackId = receiverState.selectedSubtitleTrackId,
                switching = receiverState.negotiating,
            )
        } else {
            local
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), PlayarrPlaybackControls())
    private var activeMediaFileId: String? = null
    private var activeRequest: PlayarrPlayRequest? = null
    private var activeServerUrl = ""
    private var activeDefaults = PlayarrPlayerDefaults()
    private var activeSessionId: String? = null
    private var activeSourceOffsetMs = 0L
    private var activeSourceDurationMs = 0L
    private var activeOnDemandHls = false
    private var activePlaybackUrl = ""
    private var automaticRecoveryUrl: String? = null
    private var activeDirectPlay = false
    private var decoderFallbackAttempted = false

    /** True once this media actually played; until then closing must not write progress (see PlayarrProgressGuard). */
    private var playbackReached = false
    private var autoRetryAttempts = 0
    private var capacityRetryAttempts = 0
    private var stallJob: Job? = null
    private var retryJob: Job? = null
    private val _notice = MutableStateFlow<PlayarrString?>(null)

    /** A transient explanation for an automatic change, such as the converted-stream fallback. */
    val notice: StateFlow<PlayarrString?> = _notice.asStateFlow()
    private var prepareJob: Job? = null
    private var switchJob: Job? = null
    private var previousPlayerState = player.state.value
    private val telemetryMutex = Mutex()

    init {
        viewModelScope.launch {
            player.state.collect { current ->
                val previous = previousPlayerState
                val currentError = current.error
                previousPlayerState = current
                if (current.isPlaying) {
                    playbackReached = true
                    autoRetryAttempts = 0
                    stallJob?.cancel()
                }
                if (activeSessionId == null) return@collect

                when {
                    current.hasEnded && !previous.hasEnded -> {
                        persistProgress(completed = true)
                        closeActiveSession(PlaybackStopReason.Completed)
                    }
                    currentError != null && previous.error == null -> {
                        if (
                            shouldRecoverPlayarrHlsSession(
                                activeOnDemandHls,
                                currentError.httpStatus,
                                currentError.requestUri,
                            ) && automaticRecoveryUrl != activePlaybackUrl
                        ) {
                            automaticRecoveryUrl = activePlaybackUrl
                            recoverExpiredHlsSession(currentError.message)
                        } else if (shouldFallBackToTranscodeAfterDecodeFailure(
                                playarrPlaysSourceVideo(activeDirectPlay, _controls.value.activeQualityId),
                                currentError.message,
                                decoderFallbackAttempted,
                            )
                        ) {
                            decoderFallbackAttempted = true
                            fallBackToTranscode(currentError.message)
                        } else if (!scheduleAutoRetry(currentError.message)) {
                            failPlayback(currentError.message)
                        }
                    }
                    previous.isPlaying && !current.isPlaying && !current.isBuffering -> checkpoint()
                }
            }
        }
        viewModelScope.launch {
            castSession.events.collect { message ->
                // Refresh tokens are rotate-on-use -- without persisting a
                // rotation the receiver reports mid-session, the next
                // obtainCredentials() call would redeem an already-consumed
                // token and be forced into a needless full re-mint.
                if (message is PlayarrCastAuthRotatedMessage) {
                    delegatedDeviceAuth.onCredentialsRotated(message.credentials)
                }
                if (message is PlayarrCastErrorMessage) {
                    _castError.value = message.message
                }
            }
        }
        viewModelScope.launch {
            castSession.connectionState.collect { connection ->
                if (connection !is PlayarrCastConnectionState.Connected && connection !is PlayarrCastConnectionState.Connecting) {
                    _castingMediaFileId.value = null
                }
            }
        }
    }

    /** Call once the owning screen enters composition. */
    fun startCastSession() = castSession.start()

    /** Call from the owning screen's teardown. */
    fun stopCastSession() = castSession.stop()

    fun startCastDiscovery(receiverAppId: String) = castSession.startDiscovery(receiverAppId)

    fun stopCastDiscovery() = castSession.stopDiscovery()

    fun selectCastRoute(routeId: String) = castSession.selectRoute(routeId)

    /**
     * Stops local playback (per the design's Ground Truth: the sender must
     * end its own session, reason `user_stopped`, BEFORE handing off, so
     * the receiver -- not this device -- is the only writer of
     * watch-progress/events from this point on) then sends a fully
     * self-negotiating load intent to the connected receiver. Never
     * resolves or sends a raw playback URL itself.
     */
    fun startCasting(
        item: PlayarrPlaybackQueueItem,
        queue: List<PlayarrPlaybackQueueItem>,
        sender: PlayarrCastSender,
        language: PlayarrLanguageState,
    ) {
        val mediaFileId = item.mediaFileId
        val startPositionMs = if (activeMediaFileId == mediaFileId) {
            currentSourcePositionMs()
        } else {
            item.startPositionMs ?: 0L
        }
        viewModelScope.launch {
            val serverUrlForItem = runCatching { serverAccessResolver.forMedia(mediaFileId).serverUrl }
                .getOrDefault(activeServerUrl)
            stopPlayback()
            val credentials = runCatching { delegatedDeviceAuth.obtainCredentials() }.getOrNull() ?: return@launch
            _castError.value = null
            val loaded = castSession.loadMedia(
                PlayarrCastLoadRequest(
                    server = PlayarrCastServer(baseUrl = serverUrlForItem),
                    credentials = credentials,
                    item = item.toPlayarrCastItem(language),
                    playback = PlayarrCastPlaybackIntent(startPositionMs = startPositionMs, autoplay = true),
                    sender = sender,
                    queue = queue.map { queueItem -> queueItem.toPlayarrCastQueueEntry(language) },
                ),
            )
            _castingMediaFileId.value = if (loaded) mediaFileId else null
        }
    }

    /** Ends the cast session entirely (both the custom-protocol intent and the underlying Cast SDK session). */
    fun stopCasting() {
        castSession.send(PlayarrCastEndSessionMessage(reason = PlayarrCastStopReason.UserStopped))
        castSession.endSession(stopCasting = true)
        _castingMediaFileId.value = null
    }

    fun play(
        mediaFileId: String,
        defaults: PlayarrPlayerDefaults,
        requestedStartPositionMs: Long? = null,
        launchSettings: PlayarrPlaybackLaunchSettings? = null,
        force: Boolean = false,
    ) {
        val request = PlayarrPlayRequest(mediaFileId, requestedStartPositionMs, launchSettings)
        if (!shouldRestartPlayarrPlayback(
                activeRequest,
                request,
                hasEnded = player.state.value.hasEnded,
                hasFailed = _state.value is ExperienceLoad.Failed || player.state.value.error != null,
                force = force,
            )
        ) {
            Log.i(PLAYBACK_STATS_TAG, "event=reprepare_skipped reason=same_request media_file_id=$mediaFileId")
            return
        }
        activeRequest = request
        android.os.Trace.beginSection("pl:play_entered"); android.os.Trace.endSection()
        prepareJob?.cancel()
        switchJob?.cancel()
        prepareJob = viewModelScope.launch {
            // The saved position and the server lookup are independent network calls: start both now, not one after the other.
            val progressCall = async(PlayarrFetchDispatcher) { runCatching { api.getWatchProgress(mediaFileId) }.getOrNull() }
            val serverCall = async(PlayarrFetchDispatcher) { runCatching { serverAccessResolver.forMedia(mediaFileId).serverUrl }.getOrNull() }
            if (activeMediaFileId != null) persistProgress(ensureCompletion = true)
            closeActiveSessionAndWait(PlaybackStopReason.UserStopped)
            activeMediaFileId = mediaFileId
            playbackReached = false
            _notice.value = null
            // Offline, a downloaded file must still play: the lookup is a network call, so fall back to the last known server.
            activeServerUrl = serverCall.await() ?: activeServerUrl
            activeDefaults = defaults
            activeSourceOffsetMs = 0L
            activeSourceDurationMs = 0L
            activeOnDemandHls = false
            activePlaybackUrl = ""
            automaticRecoveryUrl = null
            activeDirectPlay = false
            decoderFallbackAttempted = false
            _controls.value = PlayarrPlaybackControls()
            _state.value = ExperienceLoad.Loading
            val resumePosition = requestedStartPositionMs ?: progressCall.await()
                ?.takeIf { it.state == WatchState.PartWatched }
                ?.positionMs
                ?: 0L

            // Local-download short-circuit: a completed, contiguously-cached
            // download plays straight from disk without ever touching
            // GetPlaybackInfoUseCase/the network -- the whole point of
            // downloading being able to watch fully offline.
            val localFile = runCatching { downloadRepository.localFile(mediaFileId) }.getOrNull()
            if (localFile != null) {
                player.prepare(Uri.fromFile(localFile).toString(), StreamFormat.Direct, resumePosition)
                player.play()
                armStartStallWatchdog()
                _state.value = ExperienceLoad.Ready(Unit)
                return@launch
            }

            // Fully downloaded but stored as several cache spans: play it from the cache, still without a network.
            if (runCatching { downloadRepository.isDownloaded(mediaFileId) }.getOrDefault(false)) {
                player.prepare("http://offline.invalid/$mediaFileId", StreamFormat.Direct, resumePosition, cacheKey = mediaFileId)
                player.play()
                armStartStallWatchdog()
                _state.value = ExperienceLoad.Ready(Unit)
                return@launch
            }

            val selectedQuality = launchSettings?.qualityId ?: parsePlayarrQualityDefault(defaults.qualityId)
            val prewarmed = takePrewarm(mediaFileId, resumePosition, launchSettings)
            _state.value = when (val result = prewarmed ?: withContext(PlayarrFetchDispatcher) {
                getPlaybackInfo(
                    mediaFileId = mediaFileId,
                    containers = playarrAndroidContainers,
                    videoCodecs = playarrAndroidVideoCodecs,
                    audioCodecs = playarrAndroidAudioCodecs,
                    profile = launchSettings?.profile ?: selectedQuality.takeUnless { it == "original" },
                    forceTranscode = launchSettings?.forceTranscode ?: (selectedQuality != "original"),
                    startPositionMs = resumePosition,
                    audioStreamIndex = launchSettings?.audioStreamIndex,
                    ignoreSavedPreferences = launchSettings == null && selectedQuality == "original",
                )
            }) {
                is PlayarrResult.Success -> {
                    prepareNegotiatedPlayback(
                        result.value,
                        resumePosition,
                        shouldPlay = true,
                        preferredSubtitleId = launchSettings?.subtitleTrackId,
                    )
                    ExperienceLoad.Ready(Unit)
                }
                is PlayarrResult.Failure ->
                    if (scheduleCapacityRetry(mediaFileId, result.error) {
                            play(mediaFileId, activeDefaults, resumePosition, launchSettings, force = true)
                        }
                    ) {
                        ExperienceLoad.Loading
                    } else {
                        ExperienceLoad.Failed(result.error.userMessageForExperience(PlayarrString.ErrorSubjectMedia))
                    }
            }
            if (_state.value is ExperienceLoad.Ready<*>) capacityRetryAttempts = 0
        }
    }

    /** A full node refuses with 503 and Retry-After: stay on the loading state and ask again with backoff. */
    private fun scheduleCapacityRetry(mediaFileId: String, error: PlayarrError, retry: () -> Unit): Boolean {
        if (!isTranscodeCapacityError(error)) return false
        val delayMs = playarrCapacityRetryDelayMs(capacityRetryAttempts) ?: return false
        capacityRetryAttempts += 1
        Log.i(PLAYBACK_STATS_TAG, "event=capacity_retry attempt=$capacityRetryAttempts delay_ms=$delayMs")
        retryJob?.cancel()
        retryJob = viewModelScope.launch {
            delay(delayMs)
            if (activeMediaFileId != mediaFileId) return@launch
            retry()
        }
        return true
    }

    private data class PlayarrPrewarmed(
        val resumePositionMs: Long,
        val result: PlayarrResult<PlaybackInfoResponse>?,
    )

    private class PlayarrPrewarm(val mediaFileId: String, val launchSettings: PlayarrPlaybackLaunchSettings?, val deferred: kotlinx.coroutines.Deferred<PlayarrPrewarmed>)

    private var prewarm: PlayarrPrewarm? = null
    private var prewarmEpoch = 0

    /**
     * During the up-next countdown (never before STATE_ENDED, so it cannot
     * compete with the ending item for bandwidth) negotiates the next item's
     * playback info ahead of time. This is the normal playback-info call, so it
     * opens the new item's own fresh session; [play] consumes it, anything
     * else closes it ([discardPrewarm]). Local downloads need no negotiation.
     */
    fun prewarmNext(mediaFileId: String, defaults: PlayarrPlayerDefaults, launchSettings: PlayarrPlaybackLaunchSettings? = null) {
        prewarmEpoch++
        if (prewarm?.mediaFileId == mediaFileId && prewarm?.launchSettings == launchSettings) return
        if (castingMediaFileId.value != null) return
        discardPrewarm()
        val deferred = viewModelScope.async(PlayarrFetchDispatcher) {
            val resume = runCatching { api.getWatchProgress(mediaFileId) }.getOrNull()
                ?.takeIf { it.state == WatchState.PartWatched }?.positionMs ?: 0L
            if (runCatching { downloadRepository.localFile(mediaFileId) }.getOrNull() != null) {
                return@async PlayarrPrewarmed(resume, null)
            }
            // The same request play() makes for these launch settings.
            val quality = launchSettings?.qualityId ?: parsePlayarrQualityDefault(defaults.qualityId)
            PlayarrPrewarmed(
                resume,
                getPlaybackInfo(
                    mediaFileId = mediaFileId,
                    containers = playarrAndroidContainers,
                    videoCodecs = playarrAndroidVideoCodecs,
                    audioCodecs = playarrAndroidAudioCodecs,
                    profile = launchSettings?.profile ?: quality.takeUnless { it == "original" },
                    forceTranscode = launchSettings?.forceTranscode ?: (quality != "original"),
                    startPositionMs = resume,
                    audioStreamIndex = launchSettings?.audioStreamIndex,
                    ignoreSavedPreferences = launchSettings == null && quality == "original",
                ),
            )
        }
        prewarm = PlayarrPrewarm(mediaFileId, launchSettings, deferred)
    }

    /**
     * The Play pill lost focus or left the screen: close its negotiation unless play() takes it. Select navigates away in the
     * same frame, so the release waits for play() to claim it first.
     */
    fun releasePrewarmLater(mediaFileId: String) {
        val epoch = prewarmEpoch
        viewModelScope.launch {
            delay(PREWARM_RELEASE_GRACE_MS)
            // A re-focus (the pill briefly loses focus while the page lays out again) asks for it again and keeps it.
            if (prewarm?.mediaFileId == mediaFileId && prewarmEpoch == epoch) discardPrewarm()
        }
    }

    /** Drops an unused prewarmed negotiation and closes the session it opened. */
    fun discardPrewarm() {
        val pending = prewarm ?: return
        prewarm = null
        viewModelScope.launch {
            val result = runCatching { pending.deferred.await() }.getOrNull()?.result
            (result as? PlayarrResult.Success)?.value?.sessionId?.let {
                recordEvent(it, PlaybackEventRequest.stop(PlaybackStopReason.UserStopped, 0L))
            }
        }
    }

    private suspend fun takePrewarm(
        mediaFileId: String,
        resumePositionMs: Long,
        launchSettings: PlayarrPlaybackLaunchSettings?,
    ): PlayarrResult<PlaybackInfoResponse>? {
        val pending = prewarm ?: return null
        prewarm = null
        val got = runCatching { pending.deferred.await() }.getOrNull()
        val result = got?.result
        if (got != null && result is PlayarrResult.Success &&
            playarrPrewarmUsable(pending.mediaFileId, got.resumePositionMs, mediaFileId, resumePositionMs, pending.launchSettings != launchSettings)
        ) {
            Log.i(PLAYBACK_STATS_TAG, "event=prewarm_used media_file_id=$mediaFileId")
            return result
        }
        (result as? PlayarrResult.Success)?.value?.sessionId?.let {
            recordEvent(it, PlaybackEventRequest.stop(PlaybackStopReason.UserStopped, 0L))
        }
        return null
    }

    /** Loads (once per work) similar titles for the end card; falls back to genre/new rows. */
    fun loadSuggestions(work: Work) {
        if (suggestionsWorkId == work.id) return
        suggestionsWorkId = work.id
        _suggestions.value = emptyList()
        viewModelScope.launch {
            val loaded = runCatching { loadPlayarrSimilarWorks(api, work) }.getOrDefault(emptyList())
                .filterNot { it.id == work.id }.take(PLAYER_SUGGESTION_LIMIT)
            if (suggestionsWorkId == work.id) _suggestions.value = loaded
        }
    }

    /**
     * Replays the active item from 0 (end card Replay). Starts a fresh playback
     * session through the normal playback-info negotiation: the ended session was
     * already closed as completed, so seeking it back to 0 would report nothing.
     */
    fun replay() {
        val request = activeRequest ?: return
        play(
            request.mediaFileId,
            activeDefaults,
            requestedStartPositionMs = 0L,
            launchSettings = request.launchSettings,
            force = true,
        )
    }

    fun selectQuality(qualityId: String) {
        if (castingMediaFileId.value != null) {
            castSession.send(PlayarrCastSelectQualityMessage(qualityId = qualityId))
            return
        }
        val option = _controls.value.qualityOptions.firstOrNull { it.id == qualityId } ?: return
        if (_controls.value.switching || _controls.value.activeQualityId == qualityId) return
        switchNegotiatedPlayback(
            profile = option.profile ?: option.id.takeUnless { it == "original" },
            forceTranscode = option.id != "original",
            audioStreamIndex = selectedAudioStreamIndex(),
            ignoreSavedPreferences = option.id == "original",
        )
    }

    fun selectAudioTrack(trackId: String) {
        if (castingMediaFileId.value != null) {
            castSession.send(PlayarrCastSelectTracksMessage(audioTrackId = trackId))
            return
        }
        val track = _controls.value.audioTracks.firstOrNull { it.id == trackId } ?: return
        if (_controls.value.switching || _controls.value.selectedAudioTrackId == trackId) return
        val quality = _controls.value.qualityOptions
            .firstOrNull { it.id == _controls.value.activeQualityId }
        switchNegotiatedPlayback(
            profile = quality?.profile ?: quality?.id?.takeUnless { it == "original" },
            forceTranscode = quality?.id != null && quality.id != "original",
            audioStreamIndex = track.streamIndex,
            ignoreSavedPreferences = false,
        )
    }

    fun selectSubtitleTrack(trackId: String?) {
        if (castingMediaFileId.value != null) {
            castSession.send(PlayarrCastSelectTracksMessage(subtitleTrackId = trackId))
            return
        }
        if (trackId != null && _controls.value.subtitleTracks.none { it.id == trackId }) return
        player.selectSubtitleTrack(trackId)
        _controls.value = _controls.value.copy(selectedSubtitleTrackId = trackId)
    }

    private fun switchNegotiatedPlayback(
        profile: String?,
        forceTranscode: Boolean,
        audioStreamIndex: Int?,
        ignoreSavedPreferences: Boolean,
        requestedSourcePositionMs: Long? = null,
        stopReason: PlaybackStopReason = PlaybackStopReason.UserStopped,
        errorMessage: String? = null,
        shouldPlayOverride: Boolean? = null,
    ) {
        val mediaFileId = activeMediaFileId ?: return
        prepareJob?.cancel()
        switchJob?.cancel()
        switchJob = viewModelScope.launch {
            val sourcePosition = requestedSourcePositionMs ?: currentSourcePositionMs()
            val shouldPlay = shouldPlayOverride ?: player.state.value.playWhenReady
            persistProgress(ensureCompletion = true)
            player.pause()
            _controls.value = _controls.value.copy(switching = true)
            closeActiveSessionAndWait(stopReason, errorMessage)
            when (val result = getPlaybackInfo(
                mediaFileId = mediaFileId,
                containers = playarrAndroidContainers,
                videoCodecs = playarrAndroidVideoCodecs,
                audioCodecs = playarrAndroidAudioCodecs,
                profile = profile,
                forceTranscode = forceTranscode,
                startPositionMs = sourcePosition,
                audioStreamIndex = audioStreamIndex,
                ignoreSavedPreferences = ignoreSavedPreferences,
            )) {
                is PlayarrResult.Success -> {
                    val preferredSubtitleId = _controls.value.selectedSubtitleTrackId
                    prepareNegotiatedPlayback(
                        result.value,
                        sourcePosition,
                        shouldPlay,
                        preferredSubtitleId,
                    )
                    _state.value = ExperienceLoad.Ready(Unit)
                    capacityRetryAttempts = 0
                }
                is PlayarrResult.Failure -> {
                    // A seek, quality or audio switch, or the recovery of a dropped session, that meets a full
                    // node keeps the switching state and asks again with backoff.
                    val retrying = scheduleCapacityRetry(mediaFileId, result.error) {
                        switchNegotiatedPlayback(
                            profile = profile,
                            forceTranscode = forceTranscode,
                            audioStreamIndex = audioStreamIndex,
                            ignoreSavedPreferences = ignoreSavedPreferences,
                            requestedSourcePositionMs = sourcePosition,
                            stopReason = stopReason,
                            errorMessage = errorMessage,
                            shouldPlayOverride = shouldPlay,
                        )
                    }
                    if (!retrying) {
                        val message = result.error.userMessageForExperience(PlayarrString.ErrorSubjectMedia)
                        _controls.value = _controls.value.copy(switching = false)
                        _state.value = ExperienceLoad.Failed(message)
                    }
                }
            }
        }
    }

    private fun selectedAudioStreamIndex(): Int? = _controls.value.audioTracks
        .firstOrNull { it.id == _controls.value.selectedAudioTrackId }
        ?.streamIndex

    private fun prepareNegotiatedPlayback(
        playback: PlaybackInfoResponse,
        sourcePositionMs: Long,
        shouldPlay: Boolean,
        preferredSubtitleId: String? = null,
    ) {
        activeSessionId = playback.sessionId
        activeSourceOffsetMs = playback.sourceOffsetMs.coerceAtLeast(0L)
        activeSourceDurationMs = playback.durationMs.coerceAtLeast(0L)
        activeOnDemandHls = playback.mode == io.playarr.shared.data.model.PlaybackMode.Hls &&
            isPlayarrOnDemandHls(playback.url)
        activePlaybackUrl = playback.url
        activeDirectPlay = playback.mode != io.playarr.shared.data.model.PlaybackMode.Hls
        val selectedSubtitleId = preferredSubtitleId
            ?.takeIf { selected -> playback.subtitleTracks.any { it.id == selected } }
            ?: playback.selectedSubtitleTrackId
            ?: selectPlayarrDefaultSubtitleTrackId(playback.subtitleTracks, activeDefaults)
        val selectedAudioLanguage = playback.audioTracks
            .firstOrNull { it.id == playback.selectedAudioTrackId }
            ?.language
        android.os.Trace.beginSection("pl:player_prepare"); android.os.Trace.endSection()
        player.prepare(
            resolvePlayarrPlaybackUrl(activeServerUrl, playback.url),
            if (playback.mode == io.playarr.shared.data.model.PlaybackMode.Hls) StreamFormat.Hls else StreamFormat.Direct,
            playarrEnginePositionMs(sourcePositionMs, activeSourceOffsetMs),
            subtitles = playback.subtitleTracks.map { subtitle ->
                PlayarrSubtitleTrack(
                    id = subtitle.id,
                    url = resolvePlayarrPlaybackUrl(activeServerUrl, subtitle.url),
                    label = subtitle.label,
                    language = subtitle.language,
                    isDefault = subtitle.isDefault,
                    forced = subtitle.forced,
                )
            },
            selectedSubtitleId = selectedSubtitleId,
            preferredAudioLanguage = selectedAudioLanguage,
            preferredSubtitleLanguage = activeDefaults.subtitleLanguage,
        )
        previousPlayerState = player.state.value
        _controls.value = PlayarrPlaybackControls(
            qualityOptions = playback.qualityOptions,
            activeQualityId = playback.selectedQualityId,
            audioTracks = playback.audioTracks,
            selectedAudioTrackId = playback.selectedAudioTrackId,
            subtitleTracks = playback.subtitleTracks,
            selectedSubtitleTrackId = selectedSubtitleId,
        )
        if (shouldPlay) player.play()
        armStartStallWatchdog()
    }

    private fun failPlayback(rawMessage: String) {
        Log.w(PLAYBACK_STATS_TAG, "event=playback_failed message=$rawMessage")
        stallJob?.cancel()
        retryJob?.cancel()
        persistProgress()
        closeActiveSession(PlaybackStopReason.Error, rawMessage)
        _state.value = ExperienceLoad.Failed(PlayarrMessage.Localized(PlayarrString.PlayerStartStalled))
    }

    /**
     * Retries the same title with backoff (resuming where it got to) before the error shows. Returns false
     * once the attempts are used up.
     */
    private fun scheduleAutoRetry(reason: String): Boolean {
        val mediaFileId = activeMediaFileId ?: return false
        val delayMs = playarrAutoRetryDelayMs(autoRetryAttempts) ?: return false
        autoRetryAttempts += 1
        Log.i(PLAYBACK_STATS_TAG, "event=auto_retry attempt=$autoRetryAttempts delay_ms=$delayMs reason=$reason")
        stallJob?.cancel()
        retryJob?.cancel()
        val resumeAt = if (playbackReached) currentSourcePositionMs() else null
        val launchSettings = playarrAutoRetryLaunchSettings(activeRequest?.launchSettings, decoderFallbackAttempted)
        _state.value = ExperienceLoad.Loading
        retryJob = viewModelScope.launch {
            delay(delayMs)
            if (activeMediaFileId != mediaFileId) return@launch
            play(mediaFileId, activeDefaults, resumeAt, launchSettings, force = true)
        }
        return true
    }

    /** A start that buffers with no frame played for too long is treated as an error. */
    private fun armStartStallWatchdog() {
        stallJob?.cancel()
        val mediaFileId = activeMediaFileId ?: return
        stallJob = viewModelScope.launch {
            // A transcode that is still filling its buffer is slow, not stalled (a 4K re-encode needs about 25 s to warm up):
            // restarting it would throw the work away, so extend the wait while the buffer ahead keeps growing.
            var extensions = 0
            var lastBufferedMs = 0L
            while (true) {
                delay(PLAYER_START_STALL_TIMEOUT_MS)
                if (activeMediaFileId != mediaFileId || playbackReached || player.state.value.isPlaying) return@launch
                val buffered = timelineSnapshot().let { it.bufferedPositionMs - it.positionMs }
                if (buffered > lastBufferedMs && extensions++ < PLAYER_START_STALL_MAX_EXTENSIONS) { lastBufferedMs = buffered; continue }
                if (!scheduleAutoRetry("start_stalled")) failPlayback("start_stalled")
                return@launch
            }
        }
    }

    /** Background: pause and write progress so the title comes back paused at the same place. */
    fun pauseForBackground() {
        if (activeMediaFileId == null || castingMediaFileId.value != null) return
        player.pause()
        persistProgress(ensureCompletion = true)
        val sessionId = activeSessionId ?: return
        recordEvent(sessionId, PlaybackEventRequest.heartbeat(currentSourcePositionMs()))
    }

    fun persistProgress(completed: Boolean = false, ensureCompletion: Boolean = false): Job? {
        val mediaFileId = activeMediaFileId ?: return null
        val position = currentSourcePositionMs()
        val duration = currentSourceDurationMs()
        if (duration <= 0L) return null
        if (!shouldPersistPlayarrProgress(
                positionMs = position,
                playbackReached = playbackReached,
                sourceSwitching = _controls.value.switching,
                completed = completed,
            )
        ) return null
        val context = if (ensureCompletion) Dispatchers.IO + NonCancellable else Dispatchers.IO
        return viewModelScope.launch(context) {
            // Buffers locally (see OfflineProgressRepository) rather than
            // silently dropping the update when this device has no
            // network right now -- the expected case while watching a
            // downloaded file offline.
            offlineProgressRepository.record(mediaFileId, position, duration, completed || position >= duration - 5_000L)
        }
    }

    fun checkpoint() {
        persistProgress()
        val sessionId = activeSessionId ?: return
        recordEvent(sessionId, PlaybackEventRequest.heartbeat(currentSourcePositionMs()))
    }

    /** True once this player has begun [mediaFileId] (a playback session exists), not merely still holds it. */
    fun hasActiveSessionFor(mediaFileId: String): Boolean = activeMediaFileId == mediaFileId && activeSessionId != null

    /** Leaving the app while a video plays (HOME, screen off): pause and save the position; not while in PiP. */
    fun pauseAndSaveForBackground() {
        if (castingMediaFileId.value != null) return
        if (player.state.value.playWhenReady) player.pause()
        persistProgress()
    }

    /** Stops playback; the returned job completes once the final progress write has finished (null when none). */
    fun stopPlayback(): Job? {
        discardPrewarm()
        prepareJob?.cancel()
        switchJob?.cancel()
        prepareJob = null
        switchJob = null
        stallJob?.cancel()
        retryJob?.cancel()
        autoRetryAttempts = 0
        capacityRetryAttempts = 0
        val saved = persistProgress(ensureCompletion = true)
        closeActiveSession(PlaybackStopReason.UserStopped)
        player.pause()
        activeMediaFileId = null
        playbackReached = false
        activeRequest = null
        activePlaybackUrl = ""
        automaticRecoveryUrl = null
        return saved
    }

    fun togglePlayback() {
        if (castingMediaFileId.value != null) {
            // Standard Cast media-protocol transport control, handled
            // natively by the receiver's PlayerManager -- not reinvented on
            // the custom namespace; see PlayarrCastSession.togglePlayback.
            castSession.togglePlayback()
            return
        }
        if (player.state.value.playWhenReady) {
            player.pause()
        } else {
            player.play()
        }
    }

    fun seekBy(deltaMs: Long) {
        val currentPositionMs = if (castingMediaFileId.value != null) {
            castReceiverState.value?.positionMs ?: 0L
        } else {
            currentSourcePositionMs()
        }
        seekToSourcePosition(currentPositionMs + deltaMs)
    }

    fun seekToSourcePosition(positionMs: Long) {
        val castingId = castingMediaFileId.value
        if (castingId != null) {
            val receiverState = castReceiverState.value
            val duration = receiverState?.durationMs ?: 0L
            val coerced = if (duration > 0L) positionMs.coerceIn(0L, duration) else positionMs.coerceAtLeast(0L)
            castSession.seekTo(playarrEnginePositionMs(coerced, receiverState?.sourceOffsetMs ?: 0L))
            return
        }
        val sourceDuration = currentSourceDurationMs()
        val sourcePosition = if (sourceDuration > 0L) {
            positionMs.coerceIn(0L, sourceDuration)
        } else {
            positionMs.coerceAtLeast(0L)
        }
        if (activeOnDemandHls) {
            val quality = _controls.value.qualityOptions
                .firstOrNull { it.id == _controls.value.activeQualityId }
            switchNegotiatedPlayback(
                profile = quality?.profile ?: quality?.id?.takeUnless { it == "original" },
                forceTranscode = quality?.id != null && quality.id != "original",
                audioStreamIndex = selectedAudioStreamIndex(),
                ignoreSavedPreferences = false,
                requestedSourcePositionMs = sourcePosition,
            )
            return
        }
        player.seekTo(playarrEnginePositionMs(sourcePosition, activeSourceOffsetMs))
        checkpoint()
    }

    /**
     * The device's decoders (after the player's own decoder retries) cannot
     * decode the direct-played source, e.g. 4K HEVC Main 10 / Dolby Vision on
     * an emulator or a low-end box. Ask the server for a 1080p H.264 transcode
     * at the same position instead of surfacing "decoding failed".
     */
    private fun fallBackToTranscode(errorMessage: String) {
        _notice.value = PlayarrString.PlayerStreamConverted
        viewModelScope.launch {
            delay(PLAYER_NOTICE_MS)
            _notice.value = null
        }
        switchNegotiatedPlayback(
            profile = DECODE_FALLBACK_PROFILE,
            forceTranscode = true,
            audioStreamIndex = selectedAudioStreamIndex(),
            ignoreSavedPreferences = false,
            requestedSourcePositionMs = currentSourcePositionMs(),
            stopReason = PlaybackStopReason.Error,
            errorMessage = errorMessage,
            shouldPlayOverride = playarrShouldPlayAfterRecovery(player.state.value.playWhenReady),
        )
    }

    private fun recoverExpiredHlsSession(errorMessage: String) {
        val quality = _controls.value.qualityOptions
            .firstOrNull { it.id == _controls.value.activeQualityId }
        switchNegotiatedPlayback(
            profile = quality?.profile ?: quality?.id?.takeUnless { it == "original" },
            forceTranscode = quality?.id != null && quality.id != "original",
            audioStreamIndex = selectedAudioStreamIndex(),
            ignoreSavedPreferences = false,
            requestedSourcePositionMs = currentSourcePositionMs(),
            stopReason = PlaybackStopReason.Error,
            errorMessage = errorMessage,
            shouldPlayOverride = playarrShouldPlayAfterRecovery(player.state.value.playWhenReady),
        )
    }

    fun timelineSnapshot(): PlayarrPlayerTimeline {
        // While casting, position/duration must come from the receiver's
        // reported state, not this (paused, stopped) local player's raw
        // position -- per the design's Ground Truth. No second player
        // instance is introduced: this reads the same single `player`
        // binding's local timeline otherwise, below.
        val castingId = castingMediaFileId.value
        if (castingId != null) {
            castReceiverState.value?.takeIf { it.mediaFileId == castingId }?.let { state ->
                return PlayarrPlayerTimeline(state.positionMs, state.durationMs, state.positionMs)
            }
        }
        val durationMs = currentSourceDurationMs()
        val positionMs = currentSourcePositionMs()
        val bufferedPositionMs = playarrSourcePositionMs(
            enginePositionMs = player.rawPlayer.bufferedPosition,
            sourceOffsetMs = activeSourceOffsetMs,
            sourceDurationMs = durationMs,
        ).coerceAtLeast(positionMs)
        return PlayarrPlayerTimeline(positionMs, durationMs, bufferedPositionMs)
    }

    internal fun currentSourcePositionMs(): Long = playarrSourcePositionMs(
        enginePositionMs = player.rawPlayer.currentPosition,
        sourceOffsetMs = activeSourceOffsetMs,
        sourceDurationMs = currentSourceDurationMs(),
    )

    internal fun currentSourceDurationMs(): Long =
        playarrSourceDurationMs(activeSourceDurationMs, player.rawPlayer.duration, activeSourceOffsetMs)

    /** Throughput from the last connection test; folded into the next health report. */
    @Volatile
    private var lastConnectionTestBps: Long? = null

    /**
     * Playback health for the current session (`docs/architecture/playback-health.md`):
     * loads the server's explanation with what this player measured, and runs
     * the short bounded connection test. Both read the active session lazily,
     * so the dialog always reflects the item playing when it was opened.
     */
    fun playbackHealth(displayHdrFormats: List<String>): PlayarrPlayerHealth = PlayarrPlayerHealth(
        load = {
            val sessionId = activeSessionId
                ?: return@PlayarrPlayerHealth Result.failure(PlayarrHealthException(PlayarrHealthError.NoSession))
            runCatching {
                api.getPlaybackHealth(
                    sessionId,
                    playarrBuildHealthRequest(player.diagnostics(), displayHdrFormats, lastConnectionTestBps),
                )
            }
        },
        runConnectionTest = {
            runCatching {
                withContext(Dispatchers.IO) {
                    kotlinx.coroutines.withTimeout(PLAYARR_CONNECTION_TEST_TIMEOUT_MS) {
                        val started = android.os.SystemClock.elapsedRealtime()
                        val body = api.connectionTest(PLAYARR_CONNECTION_TEST_BYTES)
                        val headersAt = android.os.SystemClock.elapsedRealtime()
                        val bytes = body.use { it.source().readAll(okio.blackholeSink()) }
                        val finished = android.os.SystemClock.elapsedRealtime()
                        val seconds = ((finished - headersAt).coerceAtLeast(1L)) / 1000.0
                        PlayarrConnectionTestResult(
                            bytes = bytes,
                            latencyMs = headersAt - started,
                            throughputBps = (bytes * 8 / seconds).toLong(),
                        ).also { lastConnectionTestBps = it.throughputBps }
                    }
                }
            }
        },
    )

    private fun recordEvent(sessionId: String, event: PlaybackEventRequest) {
        viewModelScope.launch(Dispatchers.IO) {
            telemetryMutex.withLock {
                runCatching { api.recordPlaybackEvent(sessionId, event) }
            }
        }
    }

    private fun closeActiveSession(reason: PlaybackStopReason, errorMessage: String? = null) {
        val closure = takeActiveSession(reason, errorMessage) ?: return
        viewModelScope.launch(Dispatchers.IO + NonCancellable) { sendSessionClosure(closure) }
    }

    private suspend fun closeActiveSessionAndWait(
        reason: PlaybackStopReason,
        errorMessage: String? = null,
    ) {
        val closure = takeActiveSession(reason, errorMessage) ?: return
        withContext(Dispatchers.IO + NonCancellable) { sendSessionClosure(closure) }
    }

    private fun takeActiveSession(
        reason: PlaybackStopReason,
        errorMessage: String?,
    ): PlayarrSessionClosure? {
        val sessionId = activeSessionId ?: return null
        activeSessionId = null
        val position = currentSourcePositionMs()
        val terminal = if (reason == PlaybackStopReason.Error) {
            PlaybackEventRequest.error(errorMessage ?: "Player entered a terminal error state")
        } else {
            PlaybackEventRequest.stop(reason, position)
        }
        return PlayarrSessionClosure(sessionId, position, terminal)
    }

    private suspend fun sendSessionClosure(closure: PlayarrSessionClosure) {
        telemetryMutex.withLock {
            runCatching {
                api.recordPlaybackEvent(
                    closure.sessionId,
                    PlaybackEventRequest.heartbeat(closure.positionMs),
                )
            }
            runCatching { api.recordPlaybackEvent(closure.sessionId, closure.terminal) }
        }
    }

    override fun onCleared() {
        stopPlayback()
    }
}

/** Placeholder shown in place of the (paused) local player surface while a Playarr Cast session is actively driving this item -- no second player instance is ever created for this. */
@Composable
private fun PlayarrCastingVisual(deviceName: String?, title: String) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(
            Icons.Outlined.CastConnected,
            contentDescription = null,
            tint = Color.White.copy(alpha = 0.85f),
            modifier = Modifier.size(64.dp),
        )
        Text(
            playarrString(
                PlayarrString.CastButtonConnectedLabel,
                "device" to (deviceName ?: playarrString(PlayarrString.CastButtonLabel)),
            ),
            color = Color.White,
            fontSize = 18.sp,
            fontWeight = FontWeight.Medium,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
        if (title.isNotBlank()) {
            Text(title, color = WebInkMuted, fontSize = 13.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
    }
}

@Composable
private fun ExperiencePlayerScreen(
    mediaFileId: String,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    playbackQueue: PlayarrPlaybackQueue,
    onMovePlayback: (Int) -> Unit,
    onSelectPlayback: (Int) -> Unit,
    onBack: () -> Unit,
    onMinimise: () -> Unit,
    onClosePictureInPicture: () -> Unit,
    onOpenWork: (String) -> Unit,
    viewModel: ExperiencePlayerViewModel = hiltViewModel(),
) {
    val activeMediaFileId = playbackQueue.currentMediaFileId ?: mediaFileId
    val playerDefaults = LocalPlayarrDisplayPreferences.current.playerDefaults
    val state by viewModel.state.collectAsState()
    val controls by viewModel.effectiveControls.collectAsState()
    val playerNotice by viewModel.notice.collectAsState()
    val playbackState by viewModel.player.state.collectAsState()
    val castConnection by viewModel.castConnection.collectAsState()
    val castError by viewModel.castError.collectAsState()
    val castRoutes by viewModel.castRoutes.collectAsState()
    var showPlayOnDevice by remember { mutableStateOf(false) }
    val castingMediaFileId by viewModel.castingMediaFileId.collectAsState()
    val language = LocalPlayarrLanguage.current
    val suggestions by viewModel.suggestions.collectAsState()
    var endCard by remember { mutableStateOf(PlayarrEndCardState()) }
    var endCardIdleExpired by remember { mutableStateOf(false) }
    LaunchedEffect(endCard.mode) {
        endCardIdleExpired = false
        if (endCard.mode == PlayarrEndCardMode.Standalone) {
            kotlinx.coroutines.delay(PLAYER_END_CARD_KEEP_AWAKE_MS)
            endCardIdleExpired = true
        }
    }
    var timeline by remember(activeMediaFileId) { mutableStateOf(PlayarrPlayerTimeline()) }
    if (!isTelevision) PhonePlayerSystemBars()
    DisposableEffect(Unit) {
        viewModel.startCastSession()
        onDispose { viewModel.stopCastSession() }
    }
    PlayarrKeepScreenOn(
        shouldKeepScreenOn(
            playWhenReady = playbackState.playWhenReady,
            hasEnded = playbackState.hasEnded,
            hasError = playbackState.error != null,
            showsLocalVideo = state is ExperienceLoad.Ready &&
                playbackQueue.currentItem?.music != true &&
                castingMediaFileId == null,
            endCardHeld = shouldHoldScreenForEndCard(endCard, endCardIdleExpired),
        ),
    )
    LaunchedEffect(state, activeMediaFileId) {
        val pauseAt = parityPauseAtMs ?: return@LaunchedEffect
        if (state !is ExperienceLoad.Ready) return@LaunchedEffect
        // Parity captures: never play-then-pause. Pause at once, seek to exactly the target and hold it there until the player reports
        // that position, so the frame and the progress fill are the same on every run (the web ref shows frame 30 at 0:02.000).
        viewModel.player.pause()
        viewModel.player.seekTo(pauseAt)
        var held = 0
        while (held < 20) {
            kotlinx.coroutines.delay(50)
            if (viewModel.timelineSnapshot().positionMs == pauseAt) held++ else { held = 0; viewModel.player.pause(); viewModel.player.seekTo(pauseAt) }
        }
    }
    LaunchedEffect(state, activeMediaFileId) {
        if (state !is ExperienceLoad.Ready) return@LaunchedEffect
        var tick = 0
        while (true) {
            timeline = viewModel.timelineSnapshot()
            if (++tick % 4 == 0) {
                parityLog("player positionMs=${timeline.positionMs}")
                parityLog("player bufferedMs=${timeline.bufferedPositionMs}")
            }
            kotlinx.coroutines.delay(250)
        }
    }
    LaunchedEffect(castConnection, playbackQueue.currentItem) {
        if (castConnection !is PlayarrCastConnectionState.Connected) return@LaunchedEffect
        val item = playbackQueue.currentItem ?: return@LaunchedEffect
        if (castingMediaFileId == item.mediaFileId) return@LaunchedEffect
        viewModel.startCasting(
            item = item,
            queue = playbackQueue.items,
            sender = PlayarrCastSender(
                platform = PlayarrCastSenderPlatform.AndroidMobile,
                appVersion = BuildConfig.VERSION_NAME,
                deviceName = android.os.Build.MODEL ?: "Android",
                language = language.locale.toLanguageTag(),
            ),
            language = language,
        )
    }
    val endCardWork = playbackQueue.currentItem?.takeIf { !it.music }?.artworkWork
    val nearEnd = playbackState.hasEnded ||
        (timeline.durationMs > 0L && timeline.durationMs - timeline.positionMs <= PLAYER_SUGGESTION_PREFETCH_MS)
    LaunchedEffect(endCardWork?.id, nearEnd) {
        if (nearEnd && endCardWork != null) viewModel.loadSuggestions(endCardWork)
    }
    val healthContext = LocalContext.current
    val currentItem = playbackQueue.currentItem
    val localVideoShown = currentItem != null && !currentItem.music && castingMediaFileId != currentItem.mediaFileId
    val pipSupported = remember { PlayarrPictureInPicture.supported }
    val inPip by PlayarrPictureInPicture.inPip.collectAsState()
    var videoSize by remember { mutableStateOf(androidx.media3.common.VideoSize.UNKNOWN) }
    DisposableEffect(viewModel) {
        val raw = viewModel.player.rawPlayer
        videoSize = raw.videoSize
        val listener = object : androidx.media3.common.Player.Listener {
            override fun onVideoSizeChanged(size: androidx.media3.common.VideoSize) { videoSize = size }
        }
        raw.addListener(listener)
        onDispose { raw.removeListener(listener) }
    }
    val pipLabels = PlayarrPipLabels(
        play = playarrString(PlayarrString.PlayerPlay),
        pause = playarrString(PlayarrString.PlayerPause),
        skipBack = playarrString(PlayarrString.PlayerPipSkipBack),
        skipForward = playarrString(PlayarrString.PlayerPipSkipForward),
    )
    val pipEligible = playarrPipEligible(
        supported = pipSupported,
        localVideoShown = localVideoShown,
        ready = state is ExperienceLoad.Ready,
        hasEnded = playbackState.hasEnded,
        hasError = playbackState.error != null,
    )
    LaunchedEffect(pipEligible, playbackState.playWhenReady, videoSize, pipLabels) {
        PlayarrPictureInPicture.publish(
            PlayarrPipState(
                eligible = pipEligible,
                playing = playbackState.playWhenReady,
                aspect = playarrPipAspectRatio(videoSize.width, videoSize.height, videoSize.pixelWidthHeightRatio),
                labels = pipLabels,
            ),
        )
    }
    val latestViewModel by rememberUpdatedState(viewModel)
    val latestClose by rememberUpdatedState(onClosePictureInPicture)
    // Leaving the app (Home, screen off) pauses and saves, unless the video continues in Picture-in-Picture.
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_STOP) {
        if (!PlayarrPictureInPicture.inPip.value) latestViewModel.pauseForBackground()
    }
    DisposableEffect(Unit) {
        PlayarrPictureInPicture.onControl = { control ->
            when (control) {
                PlayarrPipControl.SkipBack -> latestViewModel.seekBy(-PIP_SEEK_STEP_MS)
                PlayarrPipControl.PlayPause -> latestViewModel.togglePlayback()
                PlayarrPipControl.SkipForward -> latestViewModel.seekBy(PIP_SEEK_STEP_MS)
            }
        }
        PlayarrPictureInPicture.onWindowClosed = { latestClose() }
        onDispose {
            PlayarrPictureInPicture.onControl = null
            PlayarrPictureInPicture.onWindowClosed = null
            PlayarrPictureInPicture.clear()
        }
    }
    // Video minimises to Picture-in-Picture; Back closes the player (progress recorded).
    BackHandler(enabled = (localVideoShown || state is ExperienceLoad.Loading) && !inPip) { onBack() }
    Box(Modifier.fillMaxSize().parityBackground("container", Color.Black), contentAlignment = Alignment.Center) {
        when (val current = state) {
            // Play opens the player straight away: a black stage with only the standard buffering spinner.
            ExperienceLoad.Loading -> CircularProgressIndicator(color = Color.White, modifier = Modifier.size(38.dp))
            is ExperienceLoad.Failed -> PlayarrPlayerStatus(
                loading = false,
                kicker = playarrString(PlayarrString.PlayerPlaybackUnavailable),
                title = playarrString(PlayarrString.PlayerCouldNotStart),
                message = playarrText(current.message),
                onRetry = { viewModel.play(activeMediaFileId, playerDefaults, force = true) },
                onBack = onBack,
            )
            is ExperienceLoad.Ready -> {
                val item = playbackQueue.currentItem
                val castedDeviceName = (castConnection as? PlayarrCastConnectionState.Connected)?.deviceName
                if (item != null && castingMediaFileId == item.mediaFileId) {
                    PlayarrCastingVisual(
                        deviceName = castedDeviceName,
                        title = item.displayTitle(language),
                    )
                } else if (item?.music == true) {
                    PlayarrMusicPlayerVisual(
                        item = item,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        isTelevision = isTelevision,
                        playing = playbackState.playWhenReady,
                    )
                } else {
                    // The surface is named for accessibility (release builds too): once on the Compose node and once on the native view TalkBack reaches.
                    val videoSurfaceName = playarrString(PlayarrString.PlayerVideoSurface)
                    androidx.compose.ui.viewinterop.AndroidView(
                        modifier = Modifier.fillMaxSize().semantics { contentDescription = videoSurfaceName }.parityBox("video"),
                        factory = { context ->
                            androidx.media3.ui.PlayerView(context).apply {
                                player = viewModel.player.rawPlayer
                                useController = false
                                contentDescription = videoSurfaceName
                            }
                        },
                        // Re-bind on every recomposition (layout and PiP size changes) so the surface
                        // never stays attached to a stale or detached player.
                        update = { view ->
                            if (view.player !== viewModel.player.rawPlayer) view.player = viewModel.player.rawPlayer
                            if (view.contentDescription != videoSurfaceName) view.contentDescription = videoSurfaceName
                        },
                    )
                }
            }
        }
        if (inPip) {
            // Picture-in-Picture shows the video only: no controls, close button or end card.
        } else if (state is ExperienceLoad.Ready && !endCard.visible) {
            PlayarrPlayerChrome(
                playbackState = playbackState,
                timeline = timeline,
                controls = controls,
                isTelevision = isTelevision,
                queue = playbackQueue,
                serverUrl = serverUrl,
                accessToken = accessToken,
                canPrevious = playbackQueue.canPrevious,
                canNext = playbackQueue.canNext,
                onPrevious = { onMovePlayback(-1) },
                onNext = { onMovePlayback(1) },
                onSelectQueueItem = onSelectPlayback,
                onBack = onBack,
                onMinimise = when (playarrMinimiseTarget(playbackQueue.currentItem?.music == true, pipSupported)) {
                    PlayarrMinimiseTarget.PictureInPicture -> ({
                        // Fall back to the in-app mini player if the system refuses PiP right now.
                        if (!PlayarrPictureInPicture.enter()) onMinimise()
                    })
                    PlayarrMinimiseTarget.MiniPlayer -> onMinimise
                },
                onTogglePlayback = viewModel::togglePlayback,
                onSeek = viewModel::seekToSourcePosition,
                onQuality = viewModel::selectQuality,
                onAudio = viewModel::selectAudioTrack,
                onSubtitle = viewModel::selectSubtitleTrack,
                cast = PlayarrPlayerCastState(
                    visible = shouldOfferPlayarrCast(
                        isTelevision = isTelevision,
                        playServicesAvailable = viewModel.castAvailable,
                        receiverAppIdConfigured = BuildConfig.CAST_RECEIVER_APP_ID.isNotBlank(),
                    ),
                    connectionState = castConnection,
                    error = castError,
                    onDismissError = viewModel::clearCastError,
                    routes = castRoutes,
                    onStartDiscovery = { viewModel.startCastDiscovery(BuildConfig.CAST_RECEIVER_APP_ID) },
                    onStopDiscovery = viewModel::stopCastDiscovery,
                    onSelectRoute = viewModel::selectCastRoute,
                    onStopCasting = viewModel::stopCasting,
                ),
                onPlayOnDevice = { showPlayOnDevice = true },
                notice = playerNotice,
                health = remember(viewModel, healthContext) {
                    viewModel.playbackHealth(playarrDisplayHdrFormats(healthContext))
                },
            )
            if (showPlayOnDevice) PlayOnDeviceDialog(onDismiss = { showPlayOnDevice = false })
        } else if (state is ExperienceLoad.Loading) {
            // The normal chrome's close control (top right) is available while the session is negotiated.
            PlayarrPlayerLoadingClose(isTelevision = isTelevision, onClose = onBack)
        } else {
            // Errors show inside the player with the same X close at the top right.
            PlayarrPlayerLoadingClose(isTelevision = isTelevision, onClose = onBack)
        }
        if (state is ExperienceLoad.Ready && !inPip) {
            PlayarrEndOfPlaybackHost(
                state = endCard,
                onStateChange = { endCard = it },
                playbackState = playbackState,
                item = playbackQueue.currentItem,
                nextItem = playbackQueue.items.getOrNull(playbackQueue.currentIndex + 1)
                    ?.takeIf { playbackQueue.canNext && !it.music },
                casting = castingMediaFileId != null,
                suggestions = suggestions,
                isTelevision = isTelevision,
                serverUrl = serverUrl,
                accessToken = accessToken,
                onPlayNext = { onMovePlayback(1) },
                onReplay = viewModel::replay,
                onPrewarmNext = { viewModel.prewarmNext(it, playerDefaults) },
                onDiscardPrewarm = viewModel::discardPrewarm,
                onExit = onBack,
                onOpenWork = onOpenWork,
            )
        }
    }
}

@Composable
private fun PlayarrPlayerStatus(
    loading: Boolean,
    kicker: String,
    title: String,
    message: String,
    onRetry: (() -> Unit)? = null,
    onBack: (() -> Unit)? = null,
) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (loading) {
            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(38.dp))
        } else {
            Icon(
                Icons.Outlined.ErrorOutline,
                contentDescription = null,
                tint = Color(0xFFEE9297),
                modifier = Modifier.size(42.dp),
            )
        }
        Text(
            kicker.uppercase(LocalPlayarrLanguage.current.locale),
            color = WebInkMuted,
            fontSize = 10.sp,
            fontWeight = FontWeight.ExtraBold,
            letterSpacing = 1.7.sp,
        )
        Text(
            title,
            color = Color.White,
            fontSize = 28.sp,
            fontWeight = FontWeight.Medium,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
        Text(
            message,
            color = WebInkSoft,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier.fillMaxWidth(0.8f),
        )
        if (onRetry != null || onBack != null) {
            Row(
                modifier = Modifier.padding(top = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                onRetry?.let {
                    PlayarrButton(onClick = it) { Text(playarrString(PlayarrString.CommonTryAgain)) }
                }
                onBack?.let {
                    PlayarrButton(onClick = it, variant = PlayarrButtonVariant.Secondary) {
                        Text(playarrString(PlayarrString.PlayerBackToDetails), color = Color.White)
                    }
                }
            }
        }
    }
}

@Composable
private fun PlayarrMusicPlayerVisual(
    item: PlayarrPlaybackQueueItem,
    serverUrl: String,
    accessToken: String?,
    isTelevision: Boolean,
    playing: Boolean,
) {
    val work = item.artworkWork
    val displayTitle = item.displayTitle(LocalPlayarrLanguage.current)
    Box(Modifier.fillMaxSize().parityBackground("container", Color.Black)) {
        work?.let {
            AuthenticatedArtwork(
                work = it,
                kinds = listOf(ImageKind.Backdrop, ImageKind.Poster),
                serverUrl = serverUrl,
                accessToken = accessToken,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.radialGradient(
                        listOf(Color.Black.copy(alpha = 0.28f), Color.Black.copy(alpha = 0.88f)),
                    ),
                ),
        )
        Column(
            modifier = Modifier
                .align(Alignment.Center)
                .padding(bottom = if (isTelevision) 72.dp else 92.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(if (isTelevision) 390.dp else 260.dp)
                    .clip(RoundedCornerShape(if (isTelevision) 12.dp else 18.dp))
                    .background(WebSurfaceStrong),
            ) {
                work?.let {
                    AuthenticatedAlbumArtwork(
                        artistWork = it,
                        albumId = item.albumId,
                        serverUrl = serverUrl,
                        accessToken = accessToken,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                PlayarrMusicVisualiser(
                    active = playing,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(18.dp),
                )
            }
            Text(
                displayTitle,
                color = Color.White,
                fontSize = if (isTelevision) 30.sp else 22.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
            )
            item.subtitle?.let { subtitle ->
                Text(
                    subtitle,
                    color = Color.White.copy(alpha = 0.7f),
                    fontSize = if (isTelevision) 16.sp else 13.sp,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun AuthenticatedAlbumArtwork(
    artistWork: Work,
    albumId: String?,
    serverUrl: String,
    accessToken: String?,
    modifier: Modifier = Modifier,
    heroStyle: Boolean = false,
) {
    val context = LocalContext.current
    val serverAccess = rememberPlayarrWorkServerAccess(artistWork.id, serverUrl, accessToken)
    val dark = webIsDark
    Box(
        if (heroStyle) {
            // Filter the poster + album stack as one image so the key-art look matches the other heroes.
            modifier.drawWithContent {
                drawIntoCanvas { canvas ->
                    val paint = Paint().apply {
                        colorFilter = heroArtFilter(dark)
                        alpha = heroArtOpacity(dark)
                    }
                    canvas.saveLayer(Rect(Offset.Zero, size), paint)
                    drawContent()
                    canvas.restore()
                }
            }
        } else {
            modifier
        },
    ) {
        AuthenticatedArtwork(
            work = artistWork,
            kinds = listOf(ImageKind.Poster, ImageKind.Backdrop),
            serverUrl = serverUrl,
            accessToken = accessToken,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize(),
        )
        if (albumId != null && serverAccess != null) {
            val resolved = remember(serverAccess.serverUrl, artistWork.id, albumId) {
                resolveAlbumArtworkUrl(serverAccess.serverUrl, artistWork.id, albumId)
            }
            val requestToken = playarrAccessTokenForUrl(serverAccess, resolved)
            val request = remember(resolved, requestToken) {
                ImageRequest.Builder(context)
                    .data(resolved)
                    .apply {
                        if (!requestToken.isNullOrBlank()) {
                            httpHeaders(
                                NetworkHeaders.Builder()
                                    .set("Authorization", "Bearer $requestToken")
                                    .build(),
                            )
                        }
                    }
                    .build()
            }
            AsyncImage(
                model = request,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

internal fun resolveAlbumArtworkUrl(serverUrl: String, artistWorkId: String, albumId: String): String =
    "${serverUrl.trimEnd('/')}/api/v1/artwork/album/${artistWorkId.asUrlPathSegment()}/${albumId.asUrlPathSegment()}/poster"

/** `GET /api/v1/artwork/episode/{series}/{episode}/thumb`: the server-cached episode still. */
internal fun resolveEpisodeArtworkUrl(serverUrl: String, seriesWorkId: String, episodeId: String): String =
    "${serverUrl.trimEnd('/')}/api/v1/artwork/episode/${seriesWorkId.asUrlPathSegment()}/${episodeId.asUrlPathSegment()}/thumb"

internal fun String.asUrlPathSegment(): String =
    URLEncoder.encode(this, StandardCharsets.UTF_8.name()).replace("+", "%20")

@Composable
private fun PlayarrMusicVisualiser(active: Boolean, modifier: Modifier = Modifier) {
    val transition = rememberInfiniteTransition(label = "music visualiser")
    val levels = listOf(410, 570, 460, 630, 520).mapIndexed { index, duration ->
        transition.animateFloat(
            initialValue = 0.24f + (index * 0.04f),
            targetValue = 1f - (index * 0.05f),
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = duration),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "music bar $index",
        ).value
    }
    Row(
        modifier = modifier.height(56.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.Bottom,
    ) {
        levels.forEach { level ->
            Box(
                Modifier
                    .width(5.dp)
                    .height(if (active) 50.dp * level else 10.dp)
                    .background(WebAccent, RoundedCornerShape(3.dp)),
            )
        }
    }
}

internal fun resolvePlayarrPlaybackUrl(serverUrl: String, playbackUrl: String): String =
    runCatching {
        val base = URI(if (serverUrl.endsWith('/')) serverUrl else "$serverUrl/")
        base.resolve(playbackUrl).toString()
    }.getOrDefault(playbackUrl)

private const val HERO_LUMA_SAMPLE_SIZE = 32

/**
 * Android-only enhancement: sample the decoded hero art and lift near-black art (or fall back to the next artwork
 * kind). Web applies the plain `grayscale contrast brightness` filter with no lift, so it is off for pixel parity;
 * the helper functions and their tests remain.
 */
internal const val HERO_ART_LIFT_NEAR_BLACK = false

/** The widths web requests from the artwork endpoint (`defaultArtworkWidth`); hero backdrops ask for 1920. */
internal fun playarrWebArtworkUrl(url: String, hero: Boolean): String {
    if (!url.contains("/api/v1/artwork/work/") || url.contains('?')) return url
    val width = when {
        hero -> 1920
        url.endsWith("/poster") -> 360
        url.endsWith("/thumb") || url.endsWith("/logo") -> 540
        else -> 780
    }
    return "$url?w=$width"
}

@Composable
internal fun AuthenticatedArtwork(
    work: Work,
    kinds: List<ImageKind>,
    serverUrl: String,
    accessToken: String?,
    contentScale: ContentScale,
    modifier: Modifier = Modifier,
    heroStyle: Boolean = false,
    placeholderSize: androidx.compose.ui.unit.TextUnit = 12.sp,
    /** Overrides the hero opacity (the phone key art is drawn at 0.42 in the light theme). */
    artAlpha: Float? = null,
    artAlignment: androidx.compose.ui.Alignment = androidx.compose.ui.Alignment.Center,
    /** Web `artWidth`: the requested width for every kind (the title detail backdrop asks for 1920); null uses the card default per kind. */
    artWidth: Int? = null,
) {
    val context = LocalContext.current
    val captureToken = parityCaptureGenerationToken()
    val serverAccess = rememberPlayarrWorkServerAccess(work.id, serverUrl, accessToken)
    // Per kind: the server artwork endpoint (cached, authenticated), then the provider URL; a
    // failed load moves on to the next candidate instead of leaving the hero/tile empty.
    val candidateGroups = remember(work.id, work.images, kinds, serverAccess?.serverUrl, artWidth) {
        serverAccess?.let { access ->
            kinds.distinct().map { playarrArtworkCandidates(work.id, work.images, listOf(it), access.serverUrl) { kind -> artWidth ?: playarrDefaultArtworkWidth(kind) } }
        }.orEmpty()
    }
    val candidates = remember(candidateGroups) { candidateGroups.flatten().distinct() }
    var failed by remember(candidates) { mutableStateOf(0) }
    // Web asks the artwork endpoint for a fixed width per kind (hero backdrops 1920) and scales that image itself.
    val resolved = candidates.getOrNull(failed)?.let { playarrWebArtworkUrl(it, heroStyle) }
    val captureKey = remember(captureToken, work.id, kinds, artWidth, serverAccess?.serverUrl, resolved) { if (captureToken == null) "" else java.util.UUID.randomUUID().toString() }
    // Near-black art (e.g. a dark film still) is sampled once from the decoded bitmap and lifted.
    var exposureGain by remember(resolved) { mutableStateOf(1f) }
    if (serverAccess == null || resolved == null) {
        if (serverAccess != null && resolved == null && captureToken != null) androidx.compose.runtime.SideEffect { PlayarrCaptureReadiness.imageFinished(captureToken, captureKey) }
        androidx.compose.runtime.CompositionLocalProvider(io.playarr.shared.designsystem.page.LocalParityImagePlaceholder provides true) {
            Box(modifier.parityCaptureArtwork(captureToken, captureKey).background(WebSurfaceSoft), contentAlignment = Alignment.Center) {
                Text(work.title, color = WebInkMuted, fontSize = placeholderSize, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(12.dp))
            }
        }
        return
    }
    val requestToken = playarrAccessTokenForUrl(serverAccess, resolved)
    val request = remember(resolved, requestToken, heroStyle) {
        ImageRequest.Builder(context)
            .data(resolved)
            // Decode at the served width and scale once at draw time, as the browser does.
            .size(coil3.size.Size.ORIGINAL)
            // Hero art is sampled for luminance once decoded; hardware bitmaps cannot be read back.
            .apply { if (heroStyle) allowHardware(false) }
            .apply {
                if (!requestToken.isNullOrBlank()) {
                    httpHeaders(
                        NetworkHeaders.Builder()
                            .set("Authorization", "Bearer $requestToken")
                            .build(),
                    )
                }
            }
            .build()
    }
    AsyncImage(
        model = request,
        contentDescription = work.title,
        contentScale = contentScale,
        filterQuality = androidx.compose.ui.graphics.FilterQuality.High,
        onError = {
            if (failed + 1 >= candidates.size) PlayarrCaptureReadiness.imageFinished(captureToken, captureKey, failed = true)
            failed += 1
        },
        onSuccess = { state ->
            PlayarrCaptureReadiness.imageFinished(captureToken, captureKey)
            if (heroStyle && HERO_ART_LIFT_NEAR_BLACK) {
                val gain = runCatching {
                    val bitmap = state.result.image.toBitmap(HERO_LUMA_SAMPLE_SIZE, HERO_LUMA_SAMPLE_SIZE)
                    val pixels = IntArray(HERO_LUMA_SAMPLE_SIZE * HERO_LUMA_SAMPLE_SIZE)
                    bitmap.getPixels(pixels, 0, HERO_LUMA_SAMPLE_SIZE, 0, 0, HERO_LUMA_SAMPLE_SIZE, HERO_LUMA_SAMPLE_SIZE)
                    heroArtExposureGain(heroArtMeanLuma(pixels))
                }.getOrDefault(1f)
                // Near-black art: prefer the next artwork kind (backdrop -> poster) when the work has one,
                // otherwise keep this art and lift its exposure.
                val next = if (gain > 1f) playarrDimArtFallbackIndex(candidateGroups.map { it.size }, failed) else null
                if (next != null) failed = next else exposureGain = gain
            }
        },
        modifier = modifier.parityCaptureArtwork(captureToken, captureKey),
        alignment = artAlignment,
        colorFilter = if (heroStyle) heroArtFilter(webIsDark, exposureGain) else null,
        alpha = if (heroStyle) (artAlpha ?: heroArtOpacity(webIsDark)) else 1f,
    )
}

@Composable
internal fun AuthenticatedMediaThumbnail(
    mediaFileId: String,
    serverUrl: String,
    accessToken: String?,
    contentDescription: String,
    modifier: Modifier = Modifier,
    positionMs: Long? = null,
    /** Overrides the frame-thumbnail URL (e.g. the episode still); receives the resolved server URL. */
    artworkUrl: ((String) -> String)? = null,
    /** Shown centred behind the image while it loads and when it fails, so a tile is never an empty box. */
    fallbackLabel: String? = null,
    /** Called once the picture has loaded and covers whatever is drawn under it. */
    onLoaded: () -> Unit = {},
) {
    val context = LocalContext.current
    val captureToken = parityCaptureGenerationToken()
    val serverAccess = rememberPlayarrMediaServerAccess(mediaFileId, serverUrl, accessToken)
    val captureKey = remember(captureToken, mediaFileId, serverAccess?.serverUrl, positionMs, artworkUrl) { if (captureToken == null) "" else java.util.UUID.randomUUID().toString() }
    if (serverAccess == null) {
        Box(modifier.parityCaptureArtwork(captureToken, captureKey).background(WebSurfaceSoft), contentAlignment = Alignment.Center) {
            fallbackLabel?.let { ThumbnailFallbackLabel(it) }
        }
        return
    }
    val url = remember(serverAccess.serverUrl, mediaFileId, positionMs) {
        artworkUrl?.invoke(serverAccess.serverUrl)
            ?: playarrMediaThumbnailUrl(serverAccess.serverUrl, mediaFileId, positionMs)
    }
    val requestToken = playarrAccessTokenForUrl(serverAccess, url)
    val request = remember(url, requestToken) {
        ImageRequest.Builder(context)
            .data(url)
            .apply {
                if (!requestToken.isNullOrBlank()) {
                    httpHeaders(
                        NetworkHeaders.Builder()
                            .set("Authorization", "Bearer $requestToken")
                            .build(),
                    )
                }
            }
            .build()
    }
    if (fallbackLabel == null) {
        AsyncImage(
            model = request,
            contentDescription = contentDescription,
            contentScale = ContentScale.Crop,
            onSuccess = { onLoaded(); PlayarrCaptureReadiness.imageFinished(captureToken, captureKey) },
            onError = { PlayarrCaptureReadiness.imageFinished(captureToken, captureKey, failed = true) },
            modifier = modifier.parityCaptureArtwork(captureToken, captureKey),
        )
    } else {
        // The label stands in while the picture loads or fails; a loaded (opaque) thumbnail covers it, so it is no longer composed.
        var loaded by remember(request) { mutableStateOf(false) }
        // Capture readiness waits for the composition that has dropped the label: reporting at onSuccess let an export see the label still composed under the loaded picture.
        androidx.compose.runtime.LaunchedEffect(loaded) { if (loaded) PlayarrCaptureReadiness.imageFinished(captureToken, captureKey) }
        Box(modifier.background(WebSurfaceSoft), contentAlignment = Alignment.Center) {
            if (!loaded) ThumbnailFallbackLabel(fallbackLabel)
            AsyncImage(
                model = request,
                contentDescription = contentDescription,
                contentScale = ContentScale.Crop,
                onSuccess = { loaded = true },
                onError = { PlayarrCaptureReadiness.imageFinished(captureToken, captureKey) },
                modifier = Modifier.fillMaxSize().parityCaptureArtwork(captureToken, captureKey),
            )
        }
    }
}

@Composable
private fun ThumbnailFallbackLabel(label: String) {
    Text(
        label,
        color = Color.White.copy(alpha = 0.85f),
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        textAlign = TextAlign.Center,
        maxLines = 3,
        overflow = TextOverflow.Ellipsis,
        modifier = Modifier.padding(12.dp),
    )
}

/** `GET /api/v1/media/{id}/thumbnail`, optionally at a chapter offset (`position_ms`), as the web client requests it. */
internal fun playarrMediaThumbnailUrl(serverUrl: String, mediaFileId: String, positionMs: Long? = null): String {
    val id = java.net.URLEncoder.encode(mediaFileId, "UTF-8").replace("+", "%20")
    val base = "${serverUrl.trimEnd('/')}/api/v1/media/$id/thumbnail"
    return if (positionMs == null) base else "$base?position_ms=${positionMs.coerceAtLeast(0L)}"
}

internal fun resolveArtworkUrl(serverUrl: String, artworkUrl: String): String = runCatching {
    val value = artworkUrl.trim()
    if (value.startsWith("http://") || value.startsWith("https://")) value
    else URI("${serverUrl.trimEnd('/')}/").resolve(value.trimStart('/')).toString()
}.getOrDefault(artworkUrl)

internal fun playarrAccessTokenForUrl(access: PlayarrServerAccess, requestUrl: String): String? {
    val token = access.accessToken?.takeIf(String::isNotBlank) ?: return null
    val server = serverOrigin(access.serverUrl) ?: return null
    return token.takeIf { server == serverOrigin(requestUrl) }
}

private fun serverOrigin(value: String): Triple<String, String, Int>? = runCatching {
    val uri = URI(value.trim())
    val scheme = requireNotNull(uri.scheme?.lowercase())
    val host = requireNotNull(uri.host?.lowercase())
    Triple(
        scheme,
        host,
        uri.port.takeIf { it >= 0 } ?: when (scheme) {
            "http" -> 80
            "https" -> 443
            else -> -1
        },
    )
}.getOrNull()




@Composable
private fun ExperienceNotFoundScreen() {
    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(WebSurface)
            .background(Brush.radialGradient(listOf(WebAccent.copy(alpha = 0.12f), Color.Transparent))),
    ) {
        val wide = maxWidth >= 760.dp
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(
                    start = if (wide) 142.dp else 32.dp,
                    end = if (wide) 96.dp else 32.dp,
                    top = if (wide) 96.dp else 72.dp,
                    bottom = if (wide) 130.dp else 112.dp,
                ),
            horizontalAlignment = Alignment.Start,
            verticalArrangement = Arrangement.Center,
        ) {
            PlayarrNotFoundArtwork(
                Modifier
                    .then(if (wide) Modifier.width(640.dp) else Modifier.fillMaxWidth())
                    .widthIn(max = 640.dp)
                    .aspectRatio(8f / 5f),
            )
            Text(
                playarrString(PlayarrString.NotFoundKicker).uppercase(LocalPlayarrLanguage.current.locale),
                color = WebAccent,
                fontSize = 10.sp,
                fontWeight = FontWeight.ExtraBold,
                letterSpacing = 1.2.sp,
            )
            Text(
                playarrString(PlayarrString.NotFoundHeading),
                color = WebInk,
                fontSize = if (wide) 72.sp else 44.sp,
                fontWeight = FontWeight.Medium,
                lineHeight = if (wide) 68.sp else 44.sp,
                modifier = Modifier.padding(top = 8.dp),
            )
            Text(
                playarrString(PlayarrString.NotFoundDescription),
                color = WebInkMuted,
                fontSize = if (wide) 18.sp else 14.sp,
                modifier = Modifier.widthIn(max = 530.dp).padding(top = 14.dp),
            )
        }
    }
}

@Composable
private fun PlayarrNotFoundArtwork(modifier: Modifier = Modifier) {
    Box(modifier.clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        Text(
            "404",
            color = WebInk.copy(alpha = 0.06f),
            fontSize = 150.sp,
            fontWeight = FontWeight.ExtraBold,
            letterSpacing = (-12).sp,
        )
        val accent = WebAccent.copy(alpha = 0.82f)
        val fill = WebSurfaceStrong.copy(alpha = 0.88f)
        val orbit = WebInkMuted.copy(alpha = 0.45f)
        Canvas(Modifier.fillMaxSize()) {
            val scaleX = size.width / 640f
            val scaleY = size.height / 420f
            scale(scaleX = scaleX, scaleY = scaleY, pivot = Offset.Zero) {
                val orbitPath = Path().apply {
                    moveTo(88f, 236f)
                    cubicTo(117f, 91f, 281f, 24f, 430f, 81f)
                    cubicTo(546f, 126f, 598f, 258f, 524f, 348f)
                }
                drawPath(
                    orbitPath,
                    color = orbit,
                    style = Stroke(width = 2f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4f, 13f))),
                )
                listOf(Offset(104f, 190f) to 5f, Offset(487f, 95f) to 4f, Offset(533f, 308f) to 6f)
                    .forEach { (center, radius) -> drawCircle(accent.copy(alpha = 0.72f), radius, center) }

                drawRoundRect(
                    color = fill,
                    topLeft = Offset(171f, 104f),
                    size = Size(292f, 190f),
                    cornerRadius = CornerRadius(28f),
                )
                drawRoundRect(
                    color = accent,
                    topLeft = Offset(171f, 104f),
                    size = Size(292f, 190f),
                    cornerRadius = CornerRadius(28f),
                    style = Stroke(5f),
                )
                drawLine(accent, Offset(198f, 140f), Offset(436f, 140f), strokeWidth = 5f)
                drawCircle(accent, 4f, Offset(207f, 122f))
                drawCircle(accent, 4f, Offset(223f, 122f))
                val play = Path().apply {
                    moveTo(298f, 182f)
                    lineTo(349f, 213f)
                    lineTo(298f, 244f)
                    close()
                }
                drawPath(play, accent, style = Stroke(5f))
                val crack = Path().apply {
                    moveTo(370f, 104f)
                    lineTo(350f, 139f)
                    lineTo(375f, 164f)
                    lineTo(346f, 198f)
                    lineTo(370f, 227f)
                    lineTo(352f, 258f)
                    lineTo(374f, 294f)
                }
                drawPath(crack, accent, style = Stroke(5f))

                drawCircle(fill.copy(alpha = 0.96f), 61f, Offset(449f, 286f))
                drawCircle(accent, 61f, Offset(449f, 286f), style = Stroke(5f))
                drawLine(accent, Offset(493f, 331f), Offset(543f, 381f), strokeWidth = 5f)
                val question = Path().apply {
                    moveTo(432f, 270f)
                    cubicTo(434f, 255f, 465f, 252f, 466f, 270f)
                    cubicTo(468f, 283f, 449f, 285f, 449f, 299f)
                }
                drawPath(question, accent, style = Stroke(5f))
                drawCircle(accent, 3f, Offset(449f, 313f))
            }
        }
    }
}

/** "Movie · 2019" or "Series · 2011 to 2019 range" under card titles (web `labelWithYear`); just the kind when no release year is known. */
@Composable
private fun Work.playarrKindYearLabel(): String {
    val kindLabel = kind.playarrSingularLabel()
    return playarrYearRange(releaseDate, endDate)?.let { "$kindLabel · $it" } ?: kindLabel
}

internal fun playarrYearRange(releaseDate: java.time.Instant?, endDate: java.time.Instant?): String? {
    val start = playarrKindYear(releaseDate) ?: return null
    val end = playarrKindYear(endDate)
    return if (end != null && end > start) "$start\u2013$end" else start.toString()
}

internal fun playarrKindYear(releaseDate: java.time.Instant?): Int? =
    releaseDate?.atZone(java.time.ZoneOffset.UTC)?.year?.takeIf { it > 0 }

@Composable
private fun WorkKind.playarrSingularLabel(): String = playarrString(
    when (this) {
        WorkKind.Movie -> PlayarrString.WorkKindMovie
        WorkKind.Series -> PlayarrString.WorkKindSeries
        WorkKind.Site -> PlayarrString.WorkKindSite
        WorkKind.Artist -> PlayarrString.WorkKindArtist
        WorkKind.Author -> PlayarrString.WorkKindAuthor
    },
)

private fun WorkKind.playarrPluralKey(): PlayarrString = when (this) {
        WorkKind.Movie -> PlayarrString.WorkKindMovies
        WorkKind.Series -> PlayarrString.WorkKindSeries
        WorkKind.Site -> PlayarrString.WorkKindSites
        WorkKind.Artist -> PlayarrString.WorkKindMusic
        WorkKind.Author -> PlayarrString.WorkKindBooks
}

@Composable
private fun WorkKind.playarrPluralLabel(): String = playarrString(playarrPluralKey())

@Composable
private fun WorkKind.playarrCollectionNoun(): String = playarrString(
    if (this == WorkKind.Artist) PlayarrString.LibraryCollectionArtists else PlayarrString.LibraryCollectionTitles,
)

private const val UNSUPPORTED_COLOUR_FORMAT_FALLBACK = "This title's colour format can't be converted for this device."

/** The `message` of a 422 `{"error":"unsupported_colour_format","message":...}` body, else the documented text. */
internal fun unsupportedColourFormatMessage(cause: retrofit2.HttpException): String = runCatching {
    val body = kotlinx.serialization.json.Json.parseToJsonElement(cause.response()?.errorBody()?.string().orEmpty()).jsonObject
    val code = body["error"]?.jsonPrimitive?.content
    body["message"]?.jsonPrimitive?.content?.takeIf { it.isNotBlank() && code == "unsupported_colour_format" }
}.getOrNull() ?: UNSUPPORTED_COLOUR_FORMAT_FALLBACK

internal fun io.playarr.shared.domain.model.PlayarrError.userMessageForExperience(
    subject: PlayarrString,
): PlayarrMessage = when (this) {
    is io.playarr.shared.domain.model.PlayarrError.Network -> {
        PlayarrMessage.Localized(PlayarrString.ErrorServerUnreachable)
    }
    is io.playarr.shared.domain.model.PlayarrError.Http -> when (code) {
        401 -> PlayarrMessage.Localized(PlayarrString.ErrorSessionExpired)
        403 -> PlayarrMessage.Localized(
            PlayarrString.ErrorAccountCannotAccess,
            mapOf("subject" to subject),
        )
        404 -> PlayarrMessage.Localized(
            PlayarrString.ErrorSubjectNotFound,
            mapOf("subject" to subject),
        )
        // The negotiation could not convert this title's colour format for this device: show the server's own words.
        422 -> PlayarrMessage.Dynamic(unsupportedColourFormatMessage(cause))
        else -> PlayarrMessage.Localized(
            PlayarrString.ErrorServerStatus,
            mapOf("code" to code),
        )
    }
    is io.playarr.shared.domain.model.PlayarrError.Unknown -> PlayarrMessage.Localized(
        PlayarrString.ErrorSomethingWrongLoading,
        mapOf("subject" to subject),
    )
}

/** The playing work's poster as JPEG bytes for the now-playing notification (null until loaded or when there is none). */
@Composable
private fun rememberPlayarrNowPlayingArtwork(work: Work?, fallbackServerUrl: String, fallbackToken: String?): ByteArray? {
    val context = LocalContext.current
    val access = work?.let { rememberPlayarrWorkServerAccess(it.id, fallbackServerUrl, fallbackToken) }
    var bytes by remember(work?.id) { mutableStateOf<ByteArray?>(null) }
    LaunchedEffect(work?.id, access) {
        if (work == null || access == null) return@LaunchedEffect
        val url = playarrArtworkCandidates(work.id, work.images, listOf(ImageKind.Poster, ImageKind.Backdrop), access.serverUrl) { 342 }.firstOrNull() ?: return@LaunchedEffect
        val token = playarrAccessTokenForUrl(access, url)
        val request = ImageRequest.Builder(context).data(url).size(coil3.size.Size(512, 512))
            .apply { if (!token.isNullOrBlank()) httpHeaders(NetworkHeaders.Builder().set("Authorization", "Bearer $token").build()) }
            .build()
        val image = (coil3.SingletonImageLoader.get(context).execute(request) as? coil3.request.SuccessResult)?.image ?: return@LaunchedEffect
        // Reading a hardware bitmap back and encoding it took ~120 ms on Main right as playback starts: do it off the UI thread.
        bytes = withContext(Dispatchers.Default) {
            runCatching {
                java.io.ByteArrayOutputStream().also { image.toBitmap().compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
            }.getOrNull()
        }
    }
    return bytes
}

/** Web's first Home rail sits at a height fraction of the viewport: the 1080 tuning scaled to the stage's own height (1 on television). */
@Composable
private fun homeStageVerticalScale(): Float =
    if (LocalStageScale.current == 1f) 1f else androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp / 1080f

/** Web's rail `scroll-padding-inline` / end padding clamp(22, 2.4 vw, 46) css px: a tablet keeps it clear of the screen edge so the last card's ring and glow are not cut (television keeps its tuned value). */
@Composable
private fun tabletTrackEnd(tv: Dp): Dp = if (LocalStageScale.current == 1f) tv else webVw(22f, 2.4f, 46f)


/**
 * Rows of a fixed dp height with a dp gap, positioned from the running float pitch (a browser lays the rows out in fractional
 * px; `Arrangement.spacedBy` rounds every row height and gap and drifts a pixel after a few rows).
 */
@androidx.compose.runtime.Immutable
internal class FractionalColumnArrangement(private val item: androidx.compose.ui.unit.Dp, private val gap: androidx.compose.ui.unit.Dp) : Arrangement.Vertical {
    override val spacing: androidx.compose.ui.unit.Dp get() = gap
    override fun androidx.compose.ui.unit.Density.arrange(totalSize: Int, sizes: IntArray, outPositions: IntArray) {
        val pitch = item.toPx() + gap.toPx()
        for (i in sizes.indices) outPositions[i] = Math.round(i * pitch)
    }
}
