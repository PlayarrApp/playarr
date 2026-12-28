import Observation
import PlayarrKit
import SwiftUI
import UIKit

// MARK: - Remote images (episode stills and frame thumbnails)

@MainActor
private enum WMImageCache {
    static let cache = NSCache<NSString, UIImage>()
}

/// Loads the first path that answers with an image (episode still, then a frame thumbnail).
struct WMRemoteImage: View {
    struct Source: Hashable {
        let path: String
        var query: [String: String] = [:]
    }

    let apiClient: PlayarrAPIClient
    let sources: [Source]
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .clipped()
        .task(id: sources) { await load() }
    }

    private func load() async {
        for source in sources {
            let key = "\(source.path)?\(source.query.sorted { $0.key < $1.key })" as NSString
            if let cached = WMImageCache.cache.object(forKey: key) {
                image = cached
                return
            }
            let query = source.query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            guard let data = try? await apiClient.requestData(
                method: "GET", path: source.path, query: query, body: nil, expectedStatuses: [200]
            ), let decoded = UIImage(data: data) else { continue }
            WMImageCache.cache.setObject(decoded, forKey: key)
            image = decoded
            return
        }
    }
}

// MARK: - Model

@MainActor
@Observable
final class WMDetailModel {
    private(set) var chapters: [MediaChapter] = []
    private(set) var chaptersFromServer = false
    private(set) var lag: AvailabilityLag?
    private(set) var listed = false
    private(set) var titleKey: String?
    private(set) var watchlistBusy = false
    private(set) var playlists: [Playlist] = []
    private(set) var playlistMessage: String?

    private let apiClient: PlayarrAPIClient
    private let work: Work
    private var watchlist: WatchlistClient { WatchlistClient(transport: apiClient) }

    init(apiClient: PlayarrAPIClient, work: Work) {
        self.apiClient = apiClient
        self.work = work
    }

    func load(mediaFileID: UUID?, runtimeMs: Int64?) async {
        if work.kind == .series {
            lag = try? await apiClient.availabilityLag(workID: work.id)
        }
        if let mediaFileID {
            let found = (try? await apiClient.mediaChapters(mediaFileID: mediaFileID)) ?? []
            if found.isEmpty {
                chapters = Self.generatedChapters(runtimeMs: runtimeMs ?? 0)
                chaptersFromServer = false
            } else {
                chapters = found
                chaptersFromServer = true
            }
        }
        let mediaType: PlaylistMediaType = work.kind == .artist ? .audio : .video
        playlists = ((try? await apiClient.listPlaylists()) ?? []).filter { !$0.isSystem && $0.mediaType == mediaType }
        if let resolved = try? await watchlist.resolve(TitleSnapshot(work: work)) {
            listed = resolved.inWatchlist
            titleKey = resolved.title.titleKey
        }
    }

    func add(to playlist: Playlist) async {
        do {
            _ = try await apiClient.addPlaylistItem(playlistID: playlist.id, body: AddPlaylistItemRequest(workID: work.id))
            playlistMessage = "Added to \(playlist.name)."
        } catch let error as APIError {
            playlistMessage = error.displayMessage
        } catch {
            playlistMessage = error.localizedDescription
        }
    }

    func toggleWatchlist() async {
        guard !watchlistBusy else { return }
        watchlistBusy = true
        defer { watchlistBusy = false }
        let snapshot = TitleSnapshot(work: work)
        do {
            if listed {
                var key = titleKey
                if key == nil { key = try await watchlist.resolve(snapshot).title.titleKey }
                if let key { try await watchlist.remove(titleKey: key) }
                listed = false
            } else {
                let added = try await watchlist.add(snapshot)
                titleKey = added.title.titleKey
                listed = true
            }
        } catch {
            // The button stays usable; the next tap retries.
        }
    }

    /// Chapters spread evenly when the file has none (web: about ten, on 5 to 30 minute steps).
    static func generatedChapters(runtimeMs: Int64) -> [MediaChapter] {
        guard runtimeMs > 0 else { return [] }
        let target = Double(runtimeMs) / 10
        let steps = [5, 10, 15, 20, 30].map { Double($0) * 60_000 }
        let interval = steps.first(where: { $0 >= target }) ?? steps[steps.count - 1]
        let count = max(1, Int((Double(runtimeMs) / interval).rounded(.up)))
        return (0..<count).map { index in
            let start = Int64(Double(index) * interval)
            return MediaChapter(
                index: Int32(index),
                startMS: start,
                endMS: min(runtimeMs, start + Int64(interval)),
                title: "Chapter \(index + 1)"
            )
        }
    }
}

// MARK: - Page

enum WMFormat {
    static func clock(_ ms: Int64) -> String {
        let total = Int(ms / 1000)
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    static func runtime(_ ms: Int64) -> String {
        let total = max(1, Int((Double(ms) / 60_000).rounded()))
        let hours = total / 60, minutes = total % 60
        if hours <= 0 { return "\(minutes) min" }
        return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
    }

    static func date(_ iso: String?, locale: Locale = Locale(identifier: "en_GB")) -> String? {
        guard let iso, let day = Self.parser.date(from: String(iso.prefix(10))) else { return nil }
        let formatted: String
        if locale.identifier == "en_GB" || locale.identifier == "en-GB" {
            // Chrome's en-GB spells September "Sept"; Foundation's ICU data says "Sep".
            formatted = Self.display.string(from: day).replacingOccurrences(of: " Sep ", with: " Sept ")
        } else {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "d MMM yyyy"
            formatted = formatter.string(from: day)
        }
        return formatted
    }

    static func yearRange(releaseDate: String?, endDate: String?) -> String? {
        guard let releaseDate, let start = Int(releaseDate.prefix(4)), (1000...9999).contains(start) else { return nil }
        guard let endDate, let end = Int(endDate.prefix(4)), end > start else { return String(start) }
        return "\(start)–\(end)"
    }

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let display: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "d MMM yyyy"
        return formatter
    }()
}

/// Items on one line that wrap onto further lines, as the web's `.tv-detail-meta` (flex-wrap, gap 4px 10px).
struct WMWrapLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        Self.place(subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity, gap: horizontalSpacing, lineGap: verticalSpacing).size
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let placed = Self.place(subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width, gap: horizontalSpacing, lineGap: verticalSpacing)
        for (subview, origin) in zip(subviews, placed.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    static func place(_ sizes: [CGSize], width: CGFloat, gap: CGFloat, lineGap: CGFloat) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, usedWidth: CGFloat = 0
        for size in sizes {
            if x > 0, x + size.width > width + 0.01 {
                y += lineHeight + lineGap
                x = 0
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            usedWidth = max(usedWidth, x + size.width)
            x += size.width + gap
            lineHeight = max(lineHeight, size.height)
        }
        return (origins, CGSize(width: usedWidth, height: y + lineHeight))
    }
}

/// Web mobile title page for a film or a series (numbers from the web layout dump).
struct WMDetailPage: View {
    let detail: WorkDetail
    let apiClient: PlayarrAPIClient
    let downloadRepository: DownloadRepository
    let similar: [Work]
    let onBack: () -> Void

    @EnvironmentObject private var localization: PlayarrLocalizationStore
    @State private var model: WMDetailModel
    @State private var showingDownload = false
    /// Hardware-keyboard focus on an episode card; the selected episode shows the ring until a key moves it.
    @FocusState private var focusedEpisode: UUID?
    @State private var showingPlayback = false

    init(
        detail: WorkDetail,
        apiClient: PlayarrAPIClient,
        downloadRepository: DownloadRepository,
        similar: [Work],
        onBack: @escaping () -> Void
    ) {
        self.detail = detail
        self.apiClient = apiClient
        self.downloadRepository = downloadRepository
        self.similar = similar
        self.onBack = onBack
        _model = State(initialValue: WMDetailModel(apiClient: apiClient, work: detail.work))
    }

    // MARK: Derived

    private var work: Work { detail.work }
    private var seasons: [SeasonDetail] {
        if case .series(let seasons) = detail.children { return seasons }
        return []
    }
    private var isSeries: Bool { work.kind == .series }

    private var selectedEpisode: (season: Season, detail: EpisodeDetail)? {
        for season in seasons {
            if let playable = season.episodes.first(where: { $0.mediaFileID != nil }) {
                return (season.season, playable)
            }
        }
        if let first = seasons.first, let episode = first.episodes.first { return (first.season, episode) }
        return nil
    }

    private var playMediaFileID: UUID? {
        isSeries ? selectedEpisode?.detail.mediaFileID : detail.mediaFileID
    }

    private var runtimeMs: Int64? {
        isSeries ? selectedEpisode?.detail.runtimeMs : detail.runtimeMs
    }

    private func code(_ season: Season, _ episode: Episode) -> String {
        "S\(String(format: "%02d", season.seasonNumber)) · E\(String(format: "%02d", episode.episodeNumber))"
    }

    private var kicker: String {
        if isSeries, let selected = selectedEpisode { return code(selected.season, selected.detail.episode) }
        return (work.genres.first ?? work.kind.displayName).uppercased()
    }

    private var metaItems: [(String, Bool)] {
        var items: [(String, Bool)] = []
        if isSeries, let selected = selectedEpisode {
            items.append(("Season \(selected.season.seasonNumber)", true))
            items.append((code(selected.season, selected.detail.episode), false))
        } else {
            items.append((work.singularKind, true))
        }
        if let runtimeMs, runtimeMs > 0 { items.append((WMFormat.runtime(runtimeMs), false)) }
        if let year = WMFormat.yearRange(releaseDate: work.releaseDate, endDate: work.endDate) { items.append((year, false)) }
        if isSeries, let aired = WMFormat.date(selectedEpisode?.detail.episode.airDate, locale: localization.locale) {
            items.append(("Aired \(aired)", false))
        } else if let released = WMFormat.date(work.releaseDate, locale: localization.locale) {
            items.append(("\(isSeries ? "Premiered" : "Released") \(released)", false))
        }
        for genre in work.genres { items.append((genre, false)) }  // one item per genre, spaced like the web
        return items
    }

    private var synopsis: String? {
        if isSeries { return selectedEpisode?.detail.episode.overview ?? work.overview }
        return work.overview
    }

    // MARK: Body

    var body: some View {
        // The one page fill is WorkDetailView's background behind this page: a second full-screen fill would cover it.
        ZStack(alignment: .topLeading) {
            ScrollView(.vertical) {
                ZStack(alignment: .topLeading) {
                    artBackdrop
                    // The web header is opaque page colour down to 69 pt, then the art fades in over about 50 pt.
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: WM.page, location: 0),
                            Gradient.Stop(color: WM.page, location: 69.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0.79), location: 79.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0.58), location: 87.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0.4), location: 95.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0.19), location: 105.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0.08), location: 112.0 / 120),
                            Gradient.Stop(color: WM.page.opacity(0), location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(width: 390, height: 120)
                    header
                    VStack(alignment: .leading, spacing: 0) {
                        copy
                        actions
                        tracks
                    }
                    .padding(.top, 368)
                }
                .frame(width: 390, alignment: .topLeading)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .keepInsideSafeArea()
        }
        .ignoresSafeArea(edges: .vertical)
        .webGutter()
        .task { await model.load(mediaFileID: playMediaFileID, runtimeMs: runtimeMs) }
        .sheet(isPresented: $showingDownload) {
            DownloadOptionsSheet(
                candidates: downloadCandidates,
                apiClient: apiClient,
                downloadRepository: downloadRepository
            )
        }
        .sheet(isPresented: $showingPlayback) {
            if let mediaFileID = playMediaFileID {
                PlaybackSettingsSheet(apiClient: apiClient, mediaFileID: mediaFileID, title: work.title)
            }
        }
    }

    private var artBackdrop: some View { artBackdrop(width: 390) }

    /// The hero art at `width` (the 390 pt web canvas, or the full screen for the strip behind the top inset).
    private func artBackdrop(width: CGFloat) -> some View {
        WMKeyArt(
            work: work, apiClient: apiClient, imageHeight: 280, fadeStart: 215, fadeEnd: 300, imageTop: -5, artScale: 1.01,
            lightOpacity: 0.41, darkOpacity: 0.22, webMask: true,
            fadeStops: [(0, 0), (120, 0), (160, 0.25), (200, 0.47), (240, isSeries ? 0.83 : 0.9), (270, 1)]
        )
            .frame(width: width, height: 608, alignment: .topLeading)
            .clipped()
    }

    private var header: some View {
        ZStack(alignment: .topLeading) {
            PlayarrBackButton(label: work.kind == .movie ? "Back to Movies" : "Back to \(work.kind.displayName)", action: onBack)
                .accessibilityIdentifier("detail-back")
                .offset(x: PlayarrPageTokens.gutter, y: PlayarrPageTokens.headerTop)
            // The web hides the header subtitle on phones (#1299), so only the page title shows here.
            WMText(work.kind == .movie ? "Movies" : work.kind.displayName, 21.6, 580, lh: 44, ls: -0.972, role: "heading")
            .offset(x: 70, y: WM.topInset + 2)
        }
    }

    // MARK: Copy

    private var copy: some View {
        VStack(alignment: .leading, spacing: 0) {
            WMText(kicker, 10.56, 820, color: WM.brandInk, lh: 15.84, ls: 0.8448)
            // Web title box: max-width 12ch with balanced wrapping, so a long title takes two even lines.
            ViewThatFits(in: .horizontal) {
                titleText(work.title).fixedSize()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(balancedTitleLines(work.title).enumerated()), id: \.offset) { _, line in
                        titleText(line).fixedSize()
                    }
                }
            }
            .frame(width: 270, alignment: .leading)
            .frame(width: 358, alignment: .leading)
            .padding(.top, 9.16)
            if isSeries, let episode = selectedEpisode?.detail.episode {
                WMText(
                    episode.title ?? "Episode \(episode.episodeNumber)",
                    14.4, 570, color: WM.detailInkSoft, lh: 16.56, ls: -0.504
                )
                .frame(width: 358, alignment: .leading)
                .padding(.top, 8.34)
            }
            WMWrapLayout(horizontalSpacing: 10, verticalSpacing: 4) {
                ForEach(Array(metaItems.enumerated()), id: \.offset) { _, item in
                    WMText(item.0, 10.24, item.1 ? 680 : 400, color: item.1 ? WM.detailInkSoft : WM.detailMuted, lh: 15.36)
                        .fixedSize()
                }
            }
            .frame(width: 358, alignment: .leading)
            .padding(.top, isSeries ? 11.44 : 11.34)
            if isSeries, let lagLine = model.lag?.primaryLine {
                WMText(lagLine, 16, 640, lh: 24)
                    .frame(width: 358, alignment: .leading)
                    .padding(.top, 7.34)
            }
            if let synopsis, !synopsis.isEmpty {
                Text(synopsis)
                    .wm(11.52, color: WM.detailMuted, text: synopsis)
                    .foregroundStyle(WM.detailMuted)
                    .lineLimit(3)
                    // Web line box 1.5 x 11.52 = 17.28; SwiftUI spacing is added to the native line height (about 15.7).
                    .lineSpacing(1.2)
                    .frame(width: 347, alignment: .topLeading)
                    // A series synopsis keeps three lines of room (web `.is-episodic`), so the buttons never move.
                    .frame(minHeight: isSeries ? 50.2 : nil, alignment: .topLeading)
                    .padding(.top, isSeries ? 10.6 : 11.9)
            }
        }
        .padding(.leading, 16)
    }

    private func titleText(_ text: String) -> some View {
        Text(text)
            .font(WM.font(39.3, 560))
            .tracking(-2.8296)
            .foregroundStyle(WM.ink)
            .lineLimit(1)
            .parityRenderedText(text, role: "heading", size: 39.3, weight: 560, color: WM.ink)
            .accessibilityAddTraits(.isHeader)
            .frame(height: 36.66, alignment: .leading)
    }

    /// The word split with the most even line lengths (the web's `text-wrap: balance` for two lines).
    private func balancedTitleLines(_ title: String) -> [String] {
        let words = title.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [title] }
        let best = (1..<words.count).min { a, b in
            abs(words[..<a].joined(separator: " ").count - words[a...].joined(separator: " ").count)
                < abs(words[..<b].joined(separator: " ").count - words[b...].joined(separator: " ").count)
        } ?? 1
        return [words[..<best].joined(separator: " "), words[best...].joined(separator: " ")]
    }

    // MARK: Actions

    private var downloadCandidates: [DownloadCandidate] {
        let poster = work.images.first(where: { $0.kind == .poster })?.url
        if isSeries {
            return seasons.flatMap { season in
                season.episodes.compactMap { episode in
                    episode.mediaFileID.map {
                        DownloadCandidate(
                            mediaFileID: $0, workID: work.id,
                            title: episode.episode.title ?? "Episode \(episode.episode.episodeNumber)",
                            subtitle: season.season.title ?? "Season \(season.season.seasonNumber)",
                            posterURLString: poster,
                            workKind: work.kind.rawValue, seriesTitle: work.title,
                            seasonNumber: Int(season.season.seasonNumber), episodeNumber: Int(episode.episode.episodeNumber)
                        )
                    }
                }
            }
        }
        guard let mediaFileID = detail.mediaFileID else { return [] }
        return [DownloadCandidate(mediaFileID: mediaFileID, workID: work.id, title: work.title, subtitle: nil, posterURLString: poster, workKind: work.kind.rawValue)]
    }

    private func pill(
        width: CGFloat, height: CGFloat = 44, fill: Color,
        glyph: String, glyphSize: CGFloat, glyphColor: Color,
        label: String, labelSize: CGFloat, labelColor: Color, gap: CGFloat,
        name: String? = nil, role: String = "button"
    ) -> some View {
        HStack(spacing: gap) {
            Text(glyph).wm(glyphSize, color: glyphColor, text: glyph).foregroundStyle(glyphColor)
                .accessibilityHidden(true)
            WMText(label, labelSize, 700, color: labelColor, lh: labelSize * 1.5).fixedSize()
        }
        .frame(width: width, height: height)
        .parityShape(role, name: name ?? label, color: fill, in: Capsule(), radius: min(width, height) / 2) // the control itself: own fill and radius
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name ?? label)
        .wmPillShadow()
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSeries {
                HStack(spacing: 8) {
                    startButton
                    watchlistButton(width: 107.9)
                    playlistMenu
                }
                .padding(.top, 11.7)
            } else {
                ZStack(alignment: .topLeading) {
                    Button { showingDownload = true } label: {
                        pill(
                            width: 104, fill: WM.chip.opacity(0.72), glyph: "⇩", glyphSize: 9.2,
                            glyphColor: WM.pink, label: "Download", labelSize: 8, labelColor: WM.ink, gap: 9, name: "Download \(work.title)"
                        )
                    }
                    .parityButtonStyle(.plain)
                    .wmKeyFocus(Capsule())
                    .disabled(downloadCandidates.isEmpty)
                    .offset(x: 0, y: 2)
                    Button { showingPlayback = true } label: {
                        pill(
                            width: 120.5, fill: WM.chip.opacity(0.72), glyph: "☷", glyphSize: 12.88,
                            glyphColor: WM.pink, label: "Playback", labelSize: 11.2, labelColor: WM.ink, gap: 8, name: "Playback settings for \(work.title)"
                        )
                    }
                    .parityButtonStyle(.plain)
                    .wmKeyFocus(Capsule())
                    .disabled(playMediaFileID == nil)
                    .offset(x: 112, y: 2)
                    playLink
                        .offset(x: 236.9, y: 0)
                }
                .frame(width: 358, height: 47, alignment: .topLeading)
                .padding(.top, 13.3)
                HStack(spacing: 8) {
                    watchlistButton(width: 110)
                    playlistMenu
                }
                .padding(.top, 9.6)
            }
        }
        .padding(.leading, 16)
    }

    @ViewBuilder
    private var playLink: some View {
        if let mediaFileID = detail.mediaFileID {
            NavigationLink {
                PlayerView(
                    apiClient: apiClient,
                    downloadRepository: downloadRepository,
                    initialMediaFileID: mediaFileID.uuidString,
                    initialTitle: work.title,
                    suggestionsWorkID: work.id
                )
            } label: {
                pill(
                    width: 127.7, height: 47, fill: WM.ink, /* web touch Play is the ink fill; the rose is its keyboard-focus state */ glyph: "▶\u{FE0E}", glyphSize: 8.6,
                    glyphColor: WM.shell, label: "Play", labelSize: 11.2, labelColor: WM.shell, gap: 11, name: "Play \(work.title)", role: "link"
                )
            }
            .parityButtonStyle(.plain)
            .wmKeyFocus(Capsule())
        }
    }

    @ViewBuilder
    private var startButton: some View {
        if let selected = selectedEpisode, let mediaFileID = selected.detail.mediaFileID {
            NavigationLink {
                PlayerView(
                    apiClient: apiClient,
                    downloadRepository: downloadRepository,
                    initialMediaFileID: mediaFileID.uuidString,
                    initialTitle: selected.detail.episode.title ?? "Episode \(selected.detail.episode.episodeNumber)",
                    suggestionsWorkID: work.id,
                    queue: PlaybackQueueBuilder.episodes(after: selected.detail.id, seriesTitle: work.title, seasons: seasons),
                    subtitle: PlaybackQueueBuilder.episodeSubtitle(
                        series: work.title,
                        season: selected.season.seasonNumber,
                        episode: selected.detail.episode.episodeNumber
                    )
                )
            } label: {
                pill(
                    width: 133.1, fill: WM.ink, glyph: "▶\u{FE0E}", glyphSize: 8.6,
                    glyphColor: WM.shell, label: "Start", labelSize: 11.2, labelColor: WM.shell, gap: 10, role: "link"
                )
            }
            .parityButtonStyle(.plain)
            .wmKeyFocus(Capsule())
        } else {
            pill(
                width: 133.1, fill: WM.ink.opacity(0.4), glyph: "▶\u{FE0E}", glyphSize: 8.6,
                glyphColor: WM.shell, label: "Start", labelSize: 11.2, labelColor: WM.shell, gap: 10, role: "button"
            )
        }
    }

    private var playlistMenu: some View {
        Menu {
            if model.playlists.isEmpty {
                Text("No playlists yet")
            }
            ForEach(model.playlists) { playlist in
                Button(playlist.name) { Task { await model.add(to: playlist) } }
            }
        } label: {
            pill(
                width: 104, fill: WM.chip.opacity(0.72), glyph: "+", glyphSize: 9.2,
                glyphColor: WM.pink, label: "Add to Playlist", labelSize: 8, labelColor: WM.ink, gap: 9, name: "Add to Playlist"
            )
        }
        .wmKeyFocus(Capsule())
    }

    private func watchlistButton(width: CGFloat) -> some View {
        Button { Task { await model.toggleWatchlist() } } label: {
            pill(
                width: width, fill: WM.chip.opacity(0.72), glyph: model.listed ? "✓" : "+", glyphSize: 9.2,
                glyphColor: WM.pink, label: model.listed ? "Remove from watchlist" : "Add to watchlist",
                labelSize: 8, labelColor: WM.ink, gap: 9, name: model.listed ? "Remove from watchlist" : "Add to watchlist"
            )
        }
        .parityButtonStyle(.plain)
        .wmKeyFocus(Capsule())
    }

    // MARK: Tracks

    private func heading(_ title: String, _ sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            WMText(title, 16, 610, lh: 24, ls: -0.48)
            if let sub { WMText(sub, 10.56, 400, color: WM.detailMuted, lh: 15.84) }
        }
        .padding(.leading, 16)
    }

    private var tracks: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSeries {
                ForEach(Array(seasons.enumerated()), id: \.element.season.id) { index, season in
                    seasonTrack(season)
                }
            } else if !model.chapters.isEmpty, let mediaFileID = detail.mediaFileID {
                chapterTrack(mediaFileID: mediaFileID)
            }
            if !similar.isEmpty { similarTrack }
        }
        .background(
            LinearGradient(
                stops: [
                    .init(color: WM.page, location: 0),
                    .init(color: WM.adaptive(light: (251, 250, 249), dark: (40, 35, 40)), location: 0.35),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .padding(.top, 28)
    }

    private func seasonTrack(_ season: SeasonDetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(
                season.season.title ?? "Season \(season.season.seasonNumber)",
                "\(season.episodes.count) episodes"
            )
            .padding(.top, 23.2)
            WMFadingRail {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(season.episodes, id: \.id) { episode in
                        episodeCard(episode, season: season.season, focused: focusedEpisode.map { $0 == episode.id } ?? false)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 127)
            .padding(.top, 18.8)
        }
        .padding(.bottom, 47.16)
    }

    private func episodeCard(_ episode: EpisodeDetail, season: Season, focused: Bool) -> some View {
        let title = episode.episode.title ?? "Episode \(episode.episode.episodeNumber)"
        let card = VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                WMRemoteImage(apiClient: apiClient, sources: episodeSources(episode, season: season))
                    .frame(width: 181, height: 101.8)
                    .wmEpisodeArtTreatment()
                    .background(WM.artFill)
                WMText(String(format: "%02d", episode.episode.episodeNumber), 12.8, 560, color: .white, lh: 19.2)
                    .padding(.trailing, 10).padding(.bottom, 9)
            }
            .frame(width: 181, height: 101.8)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .wmCardShadow()
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(WM.cardGlowColor, lineWidth: 3)
                        .padding(-1.5)
                }
            }
            .shadow(color: focused ? WM.cardGlowColor.opacity(0.45) : .clear, radius: focused ? 20 : 0)
            .overlay(alignment: .topTrailing) { WMUnseenDot().padding(.top, 7).padding(.trailing, 7) }
            HStack(spacing: 9) {
                WMText(code(season, episode.episode), 9.92, 700, color: focused ? WM.ink : WM.detailMuted, lh: 14.88).fixedSize()
                WMText(title, 12.48, 610, color: WM.ink, lh: 18.72, ls: -0.1872)
            }
            .frame(width: 181, alignment: .leading)
            .padding(.top, 11.8)
        }
        .frame(width: 181, height: 131.8, alignment: .topLeading)

        return Group {
            if let mediaFileID = episode.mediaFileID {
                NavigationLink {
                    PlayerView(
                        apiClient: apiClient,
                        downloadRepository: downloadRepository,
                        initialMediaFileID: mediaFileID.uuidString,
                        initialTitle: title,
                        suggestionsWorkID: work.id,
                        queue: PlaybackQueueBuilder.episodes(after: episode.id, seriesTitle: work.title, seasons: seasons),
                        subtitle: PlaybackQueueBuilder.episodeSubtitle(
                            series: work.title, season: season.seasonNumber, episode: episode.episode.episodeNumber
                        )
                    )
                } label: { card }
                .parityButtonStyle(.plain)
                .focusable()
                .focused($focusedEpisode, equals: episode.id)
                .focusEffectDisabled()
            } else {
                card
            }
        }
    }

    private func episodeSources(_ episode: EpisodeDetail, season: Season) -> [WMRemoteImage.Source] {
        var sources = [
            WMRemoteImage.Source(
                path: "/api/v1/artwork/episode/\(work.id.uuidString.lowercased())/\(episode.id.uuidString.lowercased())/thumb"
            ),
        ]
        if let mediaFileID = episode.mediaFileID {
            sources.append(WMRemoteImage.Source(path: "/api/v1/media/\(mediaFileID.uuidString.lowercased())/thumbnail"))
        }
        return sources
    }

    private func chapterTrack(mediaFileID: UUID) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(
                "Chapters",
                model.chaptersFromServer ? "\(model.chapters.count) chapters" : "\(model.chapters.count) scene markers"
            )
            .padding(.top, 24.4)
            WMFadingRail {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(model.chapters) { chapter in
                        chapterCard(chapter, mediaFileID: mediaFileID)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 132)
            .padding(.top, 18.3)
        }
        .padding(.bottom, 42)
    }

    private func chapterCard(_ chapter: MediaChapter, mediaFileID: UUID) -> some View {
        NavigationLink {
            PlayerView(
                apiClient: apiClient,
                downloadRepository: downloadRepository,
                initialMediaFileID: mediaFileID.uuidString,
                initialTitle: work.title,
                suggestionsWorkID: work.id
            )
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    WMRemoteImage(
                        apiClient: apiClient,
                        sources: [WMRemoteImage.Source(
                            path: "/api/v1/media/\(mediaFileID.uuidString.lowercased())/thumbnail",
                            query: ["position_ms": String(chapter.startMS)]
                        )]
                    )
                    .frame(width: 181, height: 101.8)
                    .wmEpisodeArtTreatment()
                    .background(WM.artFill)
                    WMText(String(format: "%02d", chapter.index + 1), 12.8, 560, color: .white, lh: 19.2)
                        .padding(.trailing, 10).padding(.bottom, 9)
                }
                .frame(width: 181, height: 101.8)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                HStack(spacing: 9) {
                    WMText(WMFormat.clock(chapter.startMS), 9.92, 700, color: WM.detailMuted, lh: 14.88).fixedSize()
                    WMText(chapter.title ?? "Chapter \(chapter.index + 1)", 12.48, 610, lh: 18.72)
                }
                .frame(width: 181, alignment: .leading)
                .padding(.top, 12)
            }
            .frame(width: 181, height: 132, alignment: .topLeading)
        }
        .parityButtonStyle(.plain)
    }

    private var similarTrack: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("Similar Titles", nil).padding(.top, 24)
            WMFadingRail {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(similar) { other in
                        NavigationLink {
                            WorkDetailView(
                                viewModel: WorkDetailViewModel(apiClient: apiClient, workID: other.id),
                                apiClient: apiClient,
                                downloadRepository: downloadRepository
                            )
                        } label: {
                            WMRailCard(work: other, apiClient: apiClient, unseen: true, focused: false)
                        }
                        .parityButtonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 147)
            .padding(.top, 14)
        }
    }
}

extension Work {
    /// "Movie", "Series", ... as the web writes the kind in a title page's meta row.
    var singularKind: String {
        switch kind {
        case .movie: "Movie"
        case .series: "Series"
        case .site: "Site"
        case .artist: "Artist"
        case .author: "Author"
        }
    }
}

// MARK: - Playback settings sheet

/// Per-title quality, audio and subtitle choice (the web "Playback" button).
struct PlaybackSettingsSheet: View {
    let apiClient: PlayarrAPIClient
    let mediaFileID: UUID
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var options: MediaPlaybackOptions?
    @State private var qualityID = "original"
    @State private var audioID = ""
    @State private var subtitleID = ""
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Group {
                if let options {
                    Form {
                        Picker("Quality", selection: $qualityID) {
                            ForEach(options.qualityOptions) { Text($0.label).tag($0.id) }
                        }
                        if !options.audioTracks.isEmpty {
                            Picker("Audio", selection: $audioID) {
                                ForEach(options.audioTracks) { Text($0.label).tag($0.id) }
                            }
                        }
                        Picker("Subtitles", selection: $subtitleID) {
                            Text("Off").tag("")
                            ForEach(options.subtitleTracks) { Text($0.label).tag($0.id) }
                        }
                        if let message { Text(message).font(.footnote).foregroundStyle(PlayarrStyle.inkSoft) }
                    }
                    .scrollContentBackground(.hidden)
                } else if let message {
                    Text(message).foregroundStyle(PlayarrStyle.inkSoft)
                } else {
                    PlayarrLoadingView(title: "Loading playback options…")
                }
            }
            .background(PlayarrStyle.background)
            .navigationTitle("Playback settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(options == nil)
                }
            }
        }
        .presentationDetents([.medium])
        .task { await load() }
    }

    private func load() async {
        do {
            let loaded = try await apiClient.mediaPlaybackOptions(mediaFileID: mediaFileID)
            options = loaded
            qualityID = loaded.preferences.qualityID
            audioID = loaded.preferences.audioTrackID ?? loaded.audioTracks.first(where: \.isDefault)?.id ?? ""
            subtitleID = loaded.preferences.subtitleTrackID ?? ""
        } catch {
            message = "Playback options could not be loaded"
        }
    }

    private func save() async {
        do {
            _ = try await apiClient.updateMediaPlaybackOptions(
                mediaFileID: mediaFileID,
                body: MediaPlaybackPreference(
                    qualityID: qualityID,
                    audioTrackID: audioID.isEmpty ? nil : audioID,
                    subtitleTrackID: subtitleID.isEmpty ? nil : subtitleID
                )
            )
            dismiss()
        } catch {
            message = "Playback settings could not be saved"
        }
    }
}

extension View {
    /// Web `.tv-episode-art`: grayscale(0.25) image under a 135deg black 5% to 48% wash.
    func wmEpisodeArtTreatment() -> some View {
        saturation(0.75).overlay(
            LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.48)], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}
