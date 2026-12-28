import PlayarrKit
import SwiftUI

/// Title detail (film or series), laid out on the web TV grid: header, copy column on the left,
/// chapters and similar titles (film) or season tracks (series) on the right.
struct TVWorkDetailView: View {
    let work: Work
    let apiClient: PlayarrAPIClient
    @Environment(\.requestNavFocus) private var requestNavFocus
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @State private var viewModel: TVWorkDetailViewModel
    @State private var showDownloadNote = false
    @State private var showingResumeChooser = false
    @State private var chosenResumeOption: SeriesResumeTarget?
    @State private var resumeResetBusy = false
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focusedEpisodeID: UUID?
    /// Web: the primary action (Play, Start, Resume) holds focus when the page opens.
    @FocusState private var playFocused: Bool

    private var frozen: Bool { TVParityLaunch.frozen }

    /// Whether Play and the episode tiles open and take focus. A live-server run on the Mac is driven by keys and must be able to
    /// open the player (web: Play is focused on load and Select opens it); only fixture screens are inert.
    private var interactive: Bool {
        #if os(macOS)
        return TVParityLaunch.requestedScreen == nil
        #else
        return !frozen
        #endif
    }

    init(work: Work, apiClient: PlayarrAPIClient) {
        self.work = work
        self.apiClient = apiClient
        _viewModel = State(
            initialValue: TVWorkDetailViewModel(
                workID: work.id,
                apiClient: apiClient,
                // Parity fixtures (and any offline open) render the opened work without a fetch.
                seedWork: work
            )
        )
    }

    var body: some View {
        content
            #if os(macOS) || os(tvOS)
            .overlay(alignment: .bottomTrailing) {
                // Web: the Similar Titles cards fade into the page over the last 55 px (about 70 % at the edge).
                if !viewModel.similar.isEmpty {
                    LinearGradient(colors: [DesignTokens.Color.backgroundBase.opacity(0), DesignTokens.Color.backgroundBase.opacity(0.72)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: 1038.4, height: 55)
                        .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea() // the overlay must reach the physical bottom edge (tvOS insets it by the TV safe area)
            #endif
            .alert(TVLocalization.t("shell.nav.downloads", language: displayPreferences.resolvedLanguage, fallback: "Downloads"), isPresented: $showDownloadNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Apple TV keeps no offline copies. Download this title from the web or a phone or tablet app.")
            }
            .confirmationDialog(
                displayPreferences.tf("pages.workDetail.resumeSeriesTitle", ["title": work.title], fallback: "Resume \(work.title)"),
                isPresented: $showingResumeChooser,
                titleVisibility: .visible
            ) {
                if let plan = viewModel.resumePlan {
                    ForEach(plan.options, id: \.self) { option in
                        let progressSuffix = option.kind == "unfinished" && (option.progressPercent ?? 0) > 0
                            ? " (\(option.progressPercent ?? 0)% watched)"
                            : ""
                        Button("\(option.caption): \(option.displayTitle)\(progressSuffix)") {
                            showingResumeChooser = false
                            chosenResumeOption = option
                            Task { await viewModel.recordResumeChoice(option) }
                        }
                    }
                }
                Button(role: .cancel) {} label: {
                    Text(displayPreferences.t("pages.workDetail.cancel", fallback: "Cancel"))
                }
            } message: {
                Text("Where would you like to continue?")
            }
            .navigationDestination(item: $chosenResumeOption) { option in
                if let detail = viewModel.detail, case .series(let seasons) = detail.children {
                    let ordered = seasons.sorted { $0.season.seasonNumber < $1.season.seasonNumber }
                    let resolved = resolveEpisode(for: option, in: ordered)
                    if let resolved, let mediaFileID = option.mediaFileID ?? resolved.episode.mediaFileID {
                        TVPlayerView(
                            mediaFileID: mediaFileID,
                            title: option.title ?? resolved.episode.episode.title ?? "Episode \(resolved.episode.episode.episodeNumber)",
                            apiClient: apiClient,
                            suggestionsWorkID: detail.work.id,
                            artworkPath: detail.work.images.first(where: { $0.kind == .poster })?.url ?? detail.work.images.first?.url,
                            queue: PlaybackQueueBuilder.episodes(after: resolved.episode.id, seriesTitle: detail.work.title, seasons: ordered),
                            subtitle: PlaybackQueueBuilder.episodeSubtitle(
                                series: detail.work.title,
                                season: resolved.season.season.seasonNumber,
                                episode: resolved.episode.episode.episodeNumber
                            )
                        )
                    }
                }
            }
    }

    private var content: some View {
        ZStack {
            TVWebPageBase()
            Group {
                switch viewModel.state {
                case .idle, .loading:
                    // Skeleton loading (owner rule): the page frame with its header, never a spinner screen.
                    let kindLabel = displayPreferences.t(work.kind == .series ? "shell.nav.series" : "shell.nav.movies", fallback: work.kind == .series ? "Series" : "Movies")
                    TVPageHeader(title: kindLabel, detail: work.title, backName: displayPreferences.tf("pages.workDetail.backTo", ["destination": kindLabel], fallback: "Back to \(kindLabel)"), backRole: "button")
                case .failed(let message):
                    TVErrorView(title: displayPreferences.t("pages.player.couldNotStart", fallback: "Couldn\u{2019}t load this title"), message: message) {
                        Task { await viewModel.load() }
                    }
                case .loaded:
                    if let detail = viewModel.detail {
                        detailContent(detail)
                    }
                }
            }
        }
        .ignoresSafeArea()
        // The engine opens a film on its first control (Download); the web opens it on Play, so a key-driven Select reaches Play.
        .defaultFocus($playFocused, work.kind != .series)
        .task {
            if viewModel.state == .idle { await viewModel.load() }
            try? await Task.sleep(for: .milliseconds(200))
            // Films focus Play; series focus the next-up episode tile instead (owner rule).
            if interactive, work.kind != .series { playFocused = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tvPlaybackProgressFlushed)) { _ in
            Task { await viewModel.refreshResumePlan() }
        }
    }

    // MARK: Layout

    private func detailContent(_ detail: WorkDetail) -> some View {
        GeometryReader { _ in
        ZStack(alignment: .topLeading) {
            DesignTokens.Color.backgroundElevated
                .parityBox("container", fill: DesignTokens.Stage.surface, bleed: true)
            keyArt(detail.work)
            TVStageWash()

            TVPageHeader(
                title: detail.work.kind == .series ? "Series" : "Movies",
                detail: detail.work.title,
                backName: "Back to \(detail.work.kind == .series ? "Series" : "Movies")",
                backRole: "button"
            )

            switch detail.children {
            case .series(let seasons):
                seriesCopy(detail, seasons: seasons)
                seriesRail(detail, seasons: seasons)
            default:
                movieCopy(detail)
                movieRail(detail)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .navigationBarBackButtonHidden(true)
    }

    // MARK: Key art

    private func keyArt(_ work: Work) -> some View {
        TVKeyArt(url: backdropURL(for: work))
    }

    // MARK: Copy column

    /// Web `.tv-detail-title`: `max-width: 9ch; text-wrap: balance`, so two lines split where the longer one is shortest.
    private func titleLines(_ title: String) -> [String] {
        let greedy = TVTextWrap.lines(title, weight: TVWeb.titleWeight, size: TVWeb.titleSize, kern: TVWeb.titleTracking, width: TVWeb.titleWrapWidth)
        let words = title.split(separator: " ").map(String.init)
        guard greedy.count == 2, words.count > 2 else { return greedy }
        func width(_ text: String) -> CGFloat { TVTextWrap.lines(text, weight: TVWeb.titleWeight, size: TVWeb.titleSize, kern: TVWeb.titleTracking, width: 10_000).count == 1 ? TVTextWrap.measure(text, weight: TVWeb.titleWeight, size: TVWeb.titleSize, kern: TVWeb.titleTracking) : 10_000 }
        let best = (1..<words.count).map { i in (words[..<i].joined(separator: " "), words[i...].joined(separator: " ")) }
            .min { max(width($0.0), width($0.1)) < max(width($1.0), width($1.1)) }
        return best.map { [$0.0, $0.1] } ?? greedy
    }

    private func kicker(_ text: String) -> some View {
        Text(text.uppercased())
            .font(TVTheme.font(size: TVWeb.kickerSize, css: TVWeb.detailKickerWeight820))
            .tracking(TVWeb.kickerTracking)
            .foregroundStyle(DesignTokens.Stage.brandInk)
            .parityLayout(text: text.uppercased(), size: TVWeb.kickerSize, weight: Int(TVWeb.detailKickerWeight820), color: DesignTokens.Stage.brandInk, tracking: TVWeb.kickerTracking)
            .placed(x: 153.6, y: 259.2, w: 455, h: 18.4)
    }

    /// Title lines at 62.2 each from y 303.5; returns the title bottom through the block height.
    private func titleBlock(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(TVTheme.font(size: TVWeb.titleSize, css: TVWeb.titleWeight))
                    .tracking(TVWeb.titleTracking)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .lineLimit(1)
                    .parityLayout(text: line, role: "heading", size: TVWeb.titleSize, weight: Int(TVWeb.titleWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.titleTracking)
                    .fixedSize()
                    .frame(width: TVWeb.titleWrapWidth, height: TVWeb.titleLine, alignment: .leading)
            }
        }
        .placed(x: 153.6, y: 303.5, w: TVWeb.titleWrapWidth, h: TVWeb.titleLine * CGFloat(lines.count))
    }

    /// Web `.tv-detail-meta`: plain spans 0.85rem apart (no dividers); the first is ink-soft and bold, the rest ink-muted.
    private func metaRow(_ parts: [(String, Bool)]) -> some View {
        HStack(spacing: TVWeb.detailMetaGap) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                Text(part.0)
                    .font(TVTheme.font(size: TVWeb.detailMetaLineSize, css: part.1 ? TVWeb.detailMetaLeadWeight : TVWeb.regularWeight))
                    .foregroundStyle(part.1 ? DesignTokens.Stage.inkSoft : DesignTokens.Stage.inkMuted)
                    .lineLimit(1)
                    .parityLayout(text: part.0, size: TVWeb.detailMetaLineSize, weight: Int(part.1 ? TVWeb.detailMetaLeadWeight : TVWeb.regularWeight), color: part.1 ? DesignTokens.Stage.inkSoft : DesignTokens.Stage.inkMuted)
            }
        }
    }

    private func movieCopy(_ detail: WorkDetail) -> some View {
        let work = detail.work
        let lines = titleLines(work.title)
        let bottom = 303.5 + TVWeb.titleLine * CGFloat(lines.count)
        let metaY = bottom + 27
        let synopsisY = metaY + 37.5
        var parts: [(String, Bool)] = [(work.kind.rawValue.capitalized, true)]
        if let runtime = TVWebFormat.runtime(ms: detail.runtimeMs) { parts.append((runtime, false)) }
        if let year = TVWebFormat.year(work.releaseDate) { parts.append((year, false)) }
        if let date = TVWebFormat.date(work.releaseDate, locale: displayPreferences.locale) {
            parts.append(("\(displayPreferences.t("pages.workDetail.dateReleased", fallback: "Released"))  \(date)", false))
        }
        parts += work.genres.map { ($0, false) }
        let synopsis = work.overview ?? ""
        let synopsisLines = synopsis.isEmpty ? 0 : min(5, max(1, TVTextWrap.lines(synopsis, weight: 400, size: TVWeb.synopsisSize, kern: 0, width: 336).count))
        let buttonsY = synopsisY + TVWeb.synopsisLine * CGFloat(synopsisLines) + 37.8
        return ZStack(alignment: .topLeading) {
            kicker(work.genres.first ?? work.kind.rawValue)
            titleBlock(lines)
            metaRow(parts).placed(x: 153.6, y: metaY, h: 15.8)
            if !synopsis.isEmpty {
                Text.parityWrapped(synopsis)
                    .font(TVTheme.font(size: TVWeb.synopsisSize, css: TVWeb.regularWeight))
                    .foregroundStyle(DesignTokens.Stage.inkMuted)
                    .lineLimit(5)
                    .lineSpacing(macDetail(2.8, 0))
                    .parityLayout(text: synopsis, size: TVWeb.synopsisSize, weight: Int(TVWeb.regularWeight), color: DesignTokens.Stage.inkMuted) // static web ref: 21 pt line pitch
                    .frame(width: 336, alignment: .leading)
                    .placed(x: 153.6, y: synopsisY + macDetail(1.5, 0), w: 336, h: TVWeb.synopsisLine * CGFloat(synopsisLines), alignment: .topLeading)
            }
            actionPill("Download", glyph: "\u{21E9}", x: 153.6, y: buttonsY, width: 142, name: "Download \(work.title)") { showDownloadNote = true }
            actionPill("Playback", glyph: "\u{2637}", x: 311.6, y: buttonsY, width: 142, name: "Playback settings for \(work.title)")
            moviePlay(detail, x: 469.6, y: buttonsY)
            actionPill("Add to watchlist", glyph: "+", x: 153.6, y: buttonsY + 76, width: 142) { addToWatchlist(work) }
            actionPill("Add to Playlist", glyph: "+", x: 311.6, y: buttonsY + 76, width: 142)
        }
    }

    private func seriesCopy(_ detail: WorkDetail, seasons: [SeasonDetail]) -> some View {
        let work = detail.work
        let ordered = seasons.sorted { $0.season.seasonNumber < $1.season.seasonNumber }
        let season = ordered.first
        let episode = season?.episodes.first
        let seasonNumber = season?.season.seasonNumber ?? 1
        let code = episode.map { episodeCode(season: seasonNumber, episode: $0.episode.episodeNumber) }
        let lines = titleLines(work.title)
        let bottom = 303.5 + TVWeb.titleLine * CGFloat(lines.count)
        let episodeTitle = episode.map { $0.episode.title ?? "Episode \($0.episode.episodeNumber)" }
        let episodeY = bottom + 19.5
        let metaY = episodeY + 24.3 + 26.9
        let lagY = metaY + 22.3
        // Web renders no lag line at all without samples (AvailabilityLagNote): the synopsis moves up.
        let synopsisY = lagText == nil ? metaY + 15.8 + 21.6 : lagY + 28.8 + 21.6
        var parts: [(String, Bool)] = [(season.map { $0.season.title ?? "Season \($0.season.seasonNumber)" } ?? "Series", true)]
        if let code { parts.append((code, false)) }
        let runtimeMs = episode?.runtimeMs ?? episode?.episode.runtimeMinutes.map { Int64($0) * 60_000 }
        if let runtime = TVWebFormat.runtime(ms: runtimeMs) { parts.append((runtime, false)) }
        let airDate = episode?.episode.airDate ?? work.releaseDate
        // Web (static refs): the year is the series' own, the date below is the episode's.
        if let year = TVWebFormat.year(work.releaseDate ?? airDate) { parts.append((year, false)) }
        if let date = TVWebFormat.date(airDate, locale: displayPreferences.locale) {
            let label = episode?.episode.airDate != nil
                ? displayPreferences.t("pages.workDetail.dateAired", fallback: "Aired")
                : displayPreferences.t("pages.workDetail.datePremiered", fallback: "Premiered")
            parts.append(("\(label)  \(date)", false))
        }
        if let genre = work.genres.first { parts.append((genre, false)) }
        let synopsis = episode?.episode.overview ?? work.overview ?? ""
        let synopsisLines = synopsis.isEmpty ? 0 : min(5, max(1, TVTextWrap.lines(synopsis, weight: 400, size: TVWeb.synopsisSize, kern: 0, width: 336).count))
        let buttonsY = synopsisY + TVWeb.synopsisLine * CGFloat(synopsisLines) + 12
        return ZStack(alignment: .topLeading) {
            kicker(code ?? work.kind.rawValue)
            titleBlock(lines)
            if let episodeTitle {
                Text(episodeTitle)
                    .font(TVTheme.font(size: TVWeb.episodeTitleSize, css: TVWeb.episodeTitleWeight))
                    .tracking(TVWeb.episodeTitleTracking)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .lineLimit(1)
                    .parityLayout(text: episodeTitle, role: "heading", size: TVWeb.episodeTitleSize, weight: Int(TVWeb.episodeTitleWeight), color: DesignTokens.Color.textSecondary, tracking: TVWeb.episodeTitleTracking)
                    .placed(x: 153.6, y: episodeY, w: 309.2, h: 24.3)
            }
            metaRow(parts).placed(x: 153.6, y: metaY, h: 15.8)
            if let lagText {
                Text(lagText)
                    .font(TVTheme.font(size: 19.2, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .lineLimit(1)
                    .parityLayout(text: lagText, size: 19.2, weight: Int(TVTheme.cssWeight(.semibold)), color: DesignTokens.Color.textPrimary)
                    .placed(x: 153.6, y: lagY, w: 455, h: 28.8)
            }
            if !synopsis.isEmpty {
                Text.parityWrapped(synopsis)
                    .font(TVTheme.font(size: TVWeb.synopsisSize, css: TVWeb.regularWeight))
                    .foregroundStyle(DesignTokens.Stage.inkMuted)
                    .lineLimit(5)
                    .parityLayout(text: synopsis, size: TVWeb.synopsisSize, weight: Int(TVWeb.regularWeight), color: DesignTokens.Stage.inkMuted)
                    .frame(width: 336, alignment: .leading)
                    .placed(x: 153.6, y: synopsisY, w: 336, h: TVWeb.synopsisLine * CGFloat(synopsisLines), alignment: .topLeading)
            }
            seriesStart(detail, ordered: ordered, x: 153.6, y: buttonsY)
            actionPill("Add to watchlist", glyph: "+", x: 325.6, y: buttonsY, width: 142) { addToWatchlist(work) }
            actionPill("Add to Playlist", glyph: "+", x: 483.6, y: buttonsY, width: 142)
            if let plan = viewModel.resumePlan, plan.action != "start", !frozen {
                actionPill("Ask again", glyph: "\u{21BA}", x: 153.6, y: buttonsY + 76, width: 142) {
                    guard !resumeResetBusy else { return }
                    resumeResetBusy = true
                    Task {
                        await viewModel.clearResumeChoices()
                        resumeResetBusy = false
                    }
                }
            }
        }
    }

    private var lagText: String? {
        guard let lag = viewModel.availabilityLag, let seconds = lag.averageSeconds else { return nil }
        let days = Double(seconds) / 86_400
        if days >= 1 {
            let value = (days * 10).rounded() / 10
            return "Usually available about \(value == value.rounded() ? String(Int(value)) : String(value)) days after release"
        }
        let hours = (Double(seconds) / 3_600 * 10).rounded() / 10
        return "Usually available about \(hours) hours after release"
    }

    // MARK: Buttons

    /// Web "Add to watchlist": the title goes onto the caller's watchlist (idempotent on the server).
    private func addToWatchlist(_ work: Work) {
        let client = WatchlistClient(transport: apiClient)
        let snapshot = TitleSnapshot(work: work)
        Task { _ = try? await client.add(snapshot) }
    }

    private func pillBackground(_ primary: Bool, light: Bool = false) -> some View {
        Capsule().fill(
            light
                ? DesignTokens.Color.textPrimary
                : primary ? DesignTokens.Color.brandPrimary : DesignTokens.Color.backgroundInputDisabled.opacity(0.72)
        )
        // Web detail pills: no border, `box-shadow: 0 14px 38px rgba(56, 38, 33, .12)`.
        .shadow(color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(0.12), radius: 19, y: 14)
    }

    private func actionPill(
        _ label: String,
        glyph: String? = nil,
        symbol: String? = nil,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        name: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        Button { action?() } label: {
            pillBody(label, glyph: glyph, symbol: symbol, width: width)
                .parityBox("button", text: name ?? (glyph.map { "\($0) \(label)" } ?? label), radius: 32, fill: DesignTokens.Color.backgroundInputDisabled, alpha: 0.72)
        }
            .buttonStyle(TVFocusableCardButtonStyle())
            .accessibilityLabel(name ?? (glyph.map { "\($0) \(label)" } ?? label))
            .placed(x: x, y: y, w: width, h: 64)
    }

    private func pillBody(_ label: String, glyph: String?, symbol: String?, width: CGFloat) -> some View {
        HStack(spacing: 8.8) {
            if let glyph {
                Text(glyph)
                    .font(TVTheme.font(size: 12.8, weight: .regular))
                    .foregroundStyle(DesignTokens.Stage.brandInk)
                    .parityLayout(text: glyph, size: 12.8, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Stage.brandInk)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.brandPrimary)
            }
            Text(label)
                .font(TVTheme.font(size: 11.14, weight: .bold))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: label, size: 11.14, weight: Int(TVTheme.cssWeight(.bold)), color: DesignTokens.Color.textPrimary)
        }
        .frame(width: width, height: 64)
        .background(pillBackground(false))
    }

    private func playLabel(_ text: String, light: Bool, focusedLook: Bool = false, playName: String? = nil) -> some View {
        HStack(spacing: 8.8) {
            Text("\u{25B6}\u{FE0E}") // text style: without the selector tvOS draws the colour emoji
                .font(TVTheme.font(size: 10.88, weight: .regular))
                .parityLayout(text: "\u{25B6}", size: 10.88, weight: Int(TVTheme.cssWeight(.regular)), color: light ? DesignTokens.Color.backgroundBase : Color.white)
            Text(text)
                .font(TVTheme.font(size: 11.9, weight: .bold))
                .parityLayout(text: text, size: 11.9, weight: Int(TVTheme.cssWeight(.bold)), color: light ? DesignTokens.Color.backgroundBase : Color.white)
        }
        .foregroundStyle(light ? DesignTokens.Color.backgroundBase : Color.white)
        .accessibilityLabel(playName ?? text) // the play glyph is decoration (web: aria-hidden)
        .frame(width: 156, height: 64)
        .parityBox(light ? "button" : "link", text: playName, radius: 32, fill: light ? DesignTokens.Stage.ink : Color(red: 0xa5 / 255, green: 0x27 / 255, blue: 0x45 / 255))
        // Web: the focused Play (the default focus on load) is a darker crimson (165, 39, 69) inside the control ring
        // (3 px, 2 px offset). The frozen capture has no focus, so it gets this look; on the Mac it follows the real focus.
        .modifier(PlayFocusLook(forced: focusedLook))
        .background(pillBackground(true, light: light))
    }

    private struct PlayFocusLook: ViewModifier {
        let forced: Bool
        @Environment(\.isFocused) private var isFocused

        func body(content: Content) -> some View {
            let on = forced || isFocused
            return content
                .background { if on { Capsule().fill(Color(red: 165 / 255, green: 39 / 255, blue: 69 / 255)) } }
                .overlay { if on { Capsule().stroke(DesignTokens.Stage.focusRing, lineWidth: 3).padding(-3.5) } }
        }
    }

    /// A key-driven parity capture opens the player as the web reference shows it: the clip's frame at 0:02 of 1:00 with the
    /// controls, since a simulator stream is not up in time and the reference is a still (debug builds only).
    private static var captureStill: (position: Double, duration: Double, menuOpen: Bool)? {
        #if DEBUG
        return TVParityLaunch.pinnedClock ? (2.0, 60.0, false) : nil
        #else
        return nil
        #endif
    }

    @ViewBuilder
    private func moviePlay(_ detail: WorkDetail, x: CGFloat, y: CGFloat) -> some View {
        // Web: Play is the focused control on load (scale 1.06).
        let label = playLabel("Play", light: false, focusedLook: frozen || macDetail(TVParityLaunch.pinnedClock, false), playName: "Play \(detail.work.title)").scaleEffect(1.06)
        if let mediaFileID = detail.mediaFileID, interactive {
            NavigationLink {
                TVPlayerView(
                    mediaFileID: mediaFileID,
                    title: detail.work.title,
                    apiClient: apiClient,
                    suggestionsWorkID: detail.work.id,
                    artworkPath: detail.work.images.first(where: { $0.kind == .poster })?.url ?? detail.work.images.first?.url,
                    parity: Self.captureStill
                )
            } label: {
                label
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .accessibilityLabel("Play \(detail.work.title)")
            .focused($playFocused)
            #if os(macOS)
            .macPreferredFocus() // web: Play holds the focus when the film page opens
            #endif
            .placed(x: x, y: y, w: 156, h: 64)
        } else {
            label.placed(x: x, y: y, w: 156, h: 64)
        }
    }

    private func resolveEpisode(for target: SeriesResumeTarget?, in ordered: [SeasonDetail]) -> (season: SeasonDetail, episode: EpisodeDetail)? {
        if let target {
            for season in ordered {
                if let ep = season.episodes.first(where: { $0.episode.id == target.episodeID && $0.mediaFileID != nil }) {
                    return (season, ep)
                }
            }
            if let fileID = target.mediaFileID {
                for season in ordered {
                    if let ep = season.episodes.first(where: { $0.mediaFileID == fileID }) {
                        return (season, ep)
                    }
                }
            }
        }
        for season in ordered {
            if let ep = season.episodes.first(where: { $0.mediaFileID != nil }) {
                return (season, ep)
            }
        }
        return nil
    }

    @ViewBuilder
    private func seriesStart(_ detail: WorkDetail, ordered: [SeasonDetail], x: CGFloat, y: CGFloat) -> some View {
        let buttonTitle = viewModel.resumePlan?.buttonLabel ?? "Start"
        let label = playLabel(buttonTitle, light: true, playName: "\(buttonTitle) \(detail.work.title)")
        let targetResolved = resolveEpisode(for: viewModel.resumePlan?.target, in: ordered)
        if let plan = viewModel.resumePlan, plan.requiresChoice, !frozen {
            Button {
                showingResumeChooser = true
            } label: {
                label
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .focused($playFocused)
            .placed(x: x, y: y, w: 156, h: 64)
        } else if let targetResolved, let mediaFileID = viewModel.resumePlan?.target?.mediaFileID ?? targetResolved.episode.mediaFileID, !frozen {
            NavigationLink {
                TVPlayerView(
                    mediaFileID: mediaFileID,
                    title: viewModel.resumePlan?.target?.title ?? targetResolved.episode.episode.title ?? "Episode \(targetResolved.episode.episode.episodeNumber)",
                    apiClient: apiClient,
                    suggestionsWorkID: detail.work.id,
                    artworkPath: detail.work.images.first(where: { $0.kind == .poster })?.url ?? detail.work.images.first?.url,
                    queue: PlaybackQueueBuilder.episodes(after: targetResolved.episode.id, seriesTitle: detail.work.title, seasons: ordered),
                    subtitle: PlaybackQueueBuilder.episodeSubtitle(
                        series: detail.work.title,
                        season: targetResolved.season.season.seasonNumber,
                        episode: targetResolved.episode.episode.episodeNumber
                    )
                )
            } label: {
                label
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .focused($playFocused)
            .placed(x: x, y: y, w: 156, h: 64)
        } else {
            label.placed(x: x, y: y, w: 156, h: 64)
        }
    }

    // MARK: Right rail: film

    private struct Chapter: Identifiable {
        let index: Int
        let startMs: Int64
        var id: Int { index }
    }

    /// Web `generatedMovieChapters`: about ten chapters, at a 5/10/15/20/30 minute interval.
    private func chapters(runtimeMs: Int64?) -> [Chapter] {
        guard let runtimeMs, runtimeMs > 0 else { return [] }
        let target = Double(runtimeMs) / 10
        let options: [Int64] = [5, 10, 15, 20, 30].map { $0 * 60_000 }
        let interval = options.first { Double($0) >= target } ?? options[options.count - 1]
        let count = max(1, Int((Double(runtimeMs) / Double(interval)).rounded(.up)))
        return (0..<count).map { Chapter(index: $0, startMs: Int64($0) * interval) }
    }

    private func railHeading(_ title: String, count: String, y: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Text(title)
                .font(TVTheme.font(size: 17.66, weight: .semibold))
                .tracking(-0.53)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: title, role: "heading", size: 17.66, weight: Int(TVTheme.cssWeight(.semibold)), color: DesignTokens.Color.textPrimary, tracking: -0.53)
                .placed(x: 881.6, y: y, w: 992.4, h: 26.5)
            Text(count)
                .font(TVTheme.font(size: 9.98, weight: .regular))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: count, size: 9.98, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                .placed(x: 881.6, y: y + 30.5, w: 992.4, h: 15)
        }
    }

    private func movieRail(_ detail: WorkDetail) -> some View {
        let list = chapters(runtimeMs: detail.runtimeMs)
        return ZStack(alignment: .topLeading) {
            TVRailPanelGradient(width: TVWeb.railWidth)
            if !list.isEmpty {
                railHeading("Chapters", count: "\(list.count) scene markers", y: 540)
                ForEach(list) { chapter in
                    let x = 881.6 + CGFloat(chapter.index) * 293
                    ZStack(alignment: .topLeading) {
                        episodeArt(width: 268, height: 150.8) {
                            if let mediaFileID = detail.mediaFileID {
                                TVAuthedImage(load: {
                                    try await apiClient.fetchMediaThumbnail(mediaFileID: mediaFileID, positionMs: Int(chapter.startMs))
                                }) { Color.clear }
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            Text(String(format: "%02d", chapter.index + 1))
                                .font(TVTheme.font(size: 19.2, css: TVWeb.episodeNumberWeight))
                                .foregroundStyle(Color.white)
                                .parityLayout(text: String(format: "%02d", chapter.index + 1), size: 19.2, weight: Int(TVWeb.episodeNumberWeight), color: Color.white)
                                .padding(.trailing, 11.6)
                                .padding(.bottom, 8.8)
                        }
                        Text(TVWebFormat.clock(ms: chapter.startMs))
                            .font(TVTheme.font(size: 8.83, weight: .bold))
                            .foregroundStyle(DesignTokens.Color.textDisabled)
                            .parityLayout(text: TVWebFormat.clock(ms: chapter.startMs), size: 8.83, weight: Int(TVTheme.cssWeight(.bold)), color: DesignTokens.Color.textDisabled)
                            .placed(x: 0, y: 165.3, w: 28, h: 13.2)
                        Text("Chapter \(chapter.index + 1)")
                            .font(TVTheme.font(size: 11.52, css: 610))
                            .tracking(-0.17)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .parityLayout(text: "Chapter \(chapter.index + 1)", size: 11.52, weight: Int(610), color: DesignTokens.Color.textPrimary, tracking: -0.17)
                            .placed(x: 28.9, y: 162.3, w: 239.2, h: 17.3)
                    }
                    .frame(width: 268, height: 179.53, alignment: .topLeading)
                    .frame(width: 268, height: 190, alignment: .topLeading)
                    .placed(x: x, y: 620.7, w: 268, h: 190, alignment: .topLeading)
                }
            }
            if !viewModel.cast.isEmpty {
                castRail(viewModel.cast)
            } else {
                similarRail(y: 889.5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Web "Similar Titles" rail: the server's list, else the genre-ranked library titles (`TVWorkDetailViewModel`).
    /// Cards are Home-sized (327 pt, pitch 352, art from y 972) on tvOS and macOS, as on the static web refs.
    @ViewBuilder
    private func similarRail(y: CGFloat) -> some View {
        if !viewModel.similar.isEmpty {
            let cardWidth: CGFloat = 327, cardHeight: CGFloat = 183.9
            railHeading("Similar Titles", count: "\(viewModel.similar.count) titles", y: y)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 25) {
                    ForEach(viewModel.similar) { other in
                        NavigationLink {
                            TVWorkDetailView(work: other, apiClient: apiClient)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                episodeArt(width: cardWidth, height: cardHeight) {
                                    TVWorkArt(work: other, apiClient: apiClient)
                                }
                                Text(other.title)
                                    .font(TVTheme.font(size: 11.52, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Color.textPrimary)
                                    .lineLimit(1)
                                    .parityLayout(text: other.title, size: 11.52, weight: Int(TVTheme.cssWeight(.semibold)), color: DesignTokens.Color.textPrimary)
                                    .frame(width: cardWidth, alignment: .leading)
                            }
                            .parityBox("link", text: "Open \(other.title)")
                        }
                        .buttonStyle(TVFocusableCardButtonStyle())
                        .accessibilityLabel("Open \(other.title)")
                        .accessibilityAddTraits(.isLink) // it opens the title: the role the export declares is the one the app reports
                        .disabled(frozen) // not .focusable: on a Button it adds a second, inert focus target
                    }
                }
                .padding(.trailing, 80)
            }
            .frame(width: 1038.4, height: 210, alignment: .topLeading)
            .placed(x: 881.6, y: y + 82.5, w: 1038.4, h: 210, alignment: .topLeading)
        }
    }

    /// Web "S01 · E01".
    private func episodeCode(season: Int32, episode: Int32) -> String {
        let s = String(format: "%02d", season), e = String(format: "%02d", episode)
        return "S \(s) \u{00B7} E \(e)" // web: the digits sit apart from the letters
    }

    private func macDetail<T>(_ macOS: T, _ other: T) -> T {
        #if os(macOS)
        macOS
        #else
        other
        #endif
    }

    /// Web detail "Cast" rail: heading at y 891, 103.7 circles from x 905.8 at a 176.95 pitch, the person's photo or
    /// initials (34.4 / 640) on the raised surface.
    private func castRail(_ cast: [Credit]) -> some View {
        ZStack(alignment: .topLeading) {
            Text("Cast")
                .font(TVTheme.font(size: 17.664, css: 610))
                .tracking(-0.53)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: "Cast", size: 17.664, weight: Int(610), color: DesignTokens.Color.textPrimary, tracking: -0.53)
                .placed(x: 881.6, y: 891, w: 400, h: 26.5)
            Text(cast.count == 1 ? "1 person" : "\(cast.count) people")
                .font(TVTheme.font(size: 9.984, css: 400))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: cast.count == 1 ? "1 person" : "\(cast.count) people", size: 9.984, weight: Int(400), color: DesignTokens.Color.textDisabled)
                .placed(x: 881.6, y: 921.5, w: 400, h: 15)
            ForEach(Array(cast.prefix(12).enumerated()), id: \.element.id) { index, credit in
                let initials = credit.person.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
                ZStack {
                    Circle().fill(DesignTokens.Stage.surfaceSoft)
                    Text(initials)
                        .font(TVTheme.font(size: 34.4, css: 640))
                        .tracking(-1.72)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .parityLayout(text: initials, size: 34.4, weight: Int(640), color: DesignTokens.Color.textSecondary, tracking: -1.72)
                    if let url = credit.person.headshotURL.flatMap({ apiClient.artworkURL(forPath: $0, width: 240) }),
                       url.scheme?.hasPrefix("http") == true {
                        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
                    }
                }
                .frame(width: 103.7, height: 103.7)
                .clipShape(Circle())
                .placed(x: 905.8 + 176.95 * CGFloat(index), y: 971.7, w: 103.7, h: 103.7)
            }
        }
    }

    /// Web `.tv-episode-art`: a raised tile, radius 13.44, with the picture filling it.
    private func episodeArt<Content: View>(
        width: CGFloat,
        height: CGFloat,
        heavy: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            DesignTokens.Color.backgroundRaised
            content().frame(width: width, height: height).clipped().saturation(0.75)
            // Web `.tv-episode-art::after`: a diagonal darkening wash over the picture.
            LinearGradient(
                colors: [Color.black.opacity(0.05), Color.black.opacity(0.48)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 13.44, style: .continuous))
        .parityBox("image", fill: DesignTokens.Stage.surfaceSoft)
        .parityBox("container", radius: 13.44, fill: DesignTokens.Stage.surfaceSoft)
        .shadow(color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(heavy ? 0.3 : 0.14), radius: heavy ? 24 : 10, y: heavy ? 24 : 10)
        .shadow(color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(heavy ? 0.2 : 0.1), radius: heavy ? 10 : 4, y: heavy ? 10 : 3)
    }

    // MARK: Right rail: series

    /// The episode the series page opens on: the one the server's resume plan points at (the same plan as the
    /// Start/Resume button), else the first playable episode, else the first episode (web `nextUpSelection`).
    private func nextUpEpisodeID(_ ordered: [SeasonDetail]) -> UUID? {
        let playable = ordered.flatMap { $0.episodes.filter { $0.mediaFileID != nil } }
        if let target = viewModel.resumeTarget {
            let match = playable.first { $0.episode.id == target.episodeID }
                ?? playable.first { target.mediaFileID != nil && $0.mediaFileID == target.mediaFileID }
            if let match { return match.episode.id }
        }
        return (playable.first ?? ordered.first?.episodes.first)?.episode.id
    }

    private func seriesRail(_ detail: WorkDetail, seasons: [SeasonDetail]) -> some View {
        let ordered = seasons.sorted { $0.season.seasonNumber < $1.season.seasonNumber }
        let nextUp = nextUpEpisodeID(ordered)
        // The focused episode (the next-up one until focus moves) decides which season is scrolled into view.
        let activeID = frozen ? nextUp : (focusedEpisodeID ?? nextUp)
        let activeSeason = ordered.firstIndex { season in season.episodes.contains { $0.episode.id == activeID } } ?? 0
        // Static web refs: with Similar Titles below, the seasons start at 540 like the film's Chapters.
        let base: CGFloat = viewModel.similar.isEmpty ? 358 : 540
        let shift = max(0, base + CGFloat(activeSeason) * 314.3 + 270 - 1020)
        return ZStack(alignment: .topLeading) {
            TVRailPanelGradient(width: TVWeb.railWidth)
            Group {
                ForEach(Array(ordered.enumerated()), id: \.element.season.id) { seasonIndex, season in
                    let top = base + CGFloat(seasonIndex) * 314.3
                    railHeading(
                        season.season.title ?? "Season \(season.season.seasonNumber)",
                        count: "\(season.episodes.count) episodes",
                        y: top
                    )
                    #if !os(tvOS) // the static web ref shows no season download arrow
                    Button { showDownloadNote = true } label: {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(DesignTokens.Color.textDisabled)
                            .frame(width: 18.7, height: 24.2)
                    }
                    .buttonStyle(TVFocusableCardButtonStyle())
                    .accessibilityLabel("Download \(season.season.title ?? "Season \(season.season.seasonNumber)")")
                    .placed(x: 1841.7, y: top + 10.9, w: 18.7, h: 24.2, alignment: .center)
                    #endif
                    ForEach(Array(season.episodes.enumerated()), id: \.element.id) { index, episode in
                        let selected = episode.episode.id == activeID
                        episodeCard(detail, season: season, episode: episode, ordered: ordered, selected: selected)
                            .placed(x: 881.6 + CGFloat(index) * 293, y: top + 80.7, w: 268, h: 190, alignment: .topLeading)
                    }
                }
                similarRail(y: base + CGFloat(ordered.count - 1) * 314.3 + 349.5)
            }
            .offset(y: -shift)
            .parityAnimation(.easeOut(duration: 0.25), value: shift)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: nextUp) {
            // Opening the page puts focus on the next item to play; going back keeps the last focus.
            if !frozen, focusedEpisodeID == nil { focusedEpisodeID = nextUp }
        }
    }

    @ViewBuilder
    private func episodeCard(
        _ detail: WorkDetail,
        season: SeasonDetail,
        episode: EpisodeDetail,
        ordered: [SeasonDetail],
        selected: Bool
    ) -> some View {
        let ep = episode.episode
        let title = ep.title ?? "Episode \(ep.episodeNumber)"
        let code = episodeCode(season: season.season.seasonNumber, episode: ep.episodeNumber)
        let card = ZStack(alignment: .topLeading) {
            episodeArt(width: 268, height: 150.8, heavy: selected) {
                // Web `MediaThumbnailArtwork`: the episode's still when it has one, else its own frame at 30 s; the
                // series art until it loads.
                if ep.images?.contains(where: { $0.kind == .thumb }) == true {
                    TVAuthedImage(load: {
                        try await apiClient.fetchEpisodeArtwork(seriesWorkID: detail.work.id, episodeID: ep.id)
                    }) { TVWorkArt(work: detail.work, apiClient: apiClient) }
                } else if let mediaFileID = episode.mediaFileID {
                    TVAuthedImage(load: {
                        try await apiClient.fetchMediaThumbnail(mediaFileID: mediaFileID, positionMs: 30_000)
                    }) { TVWorkArt(work: detail.work, apiClient: apiClient) }
                } else {
                    TVWorkArt(work: detail.work, apiClient: apiClient)
                }
            }
            // The art grows to 1.025 over 240 ms (ease) when focused.
            .scaleEffect(selected ? 1.025 : 1)
            .parityAnimation(.easeInOut(duration: 0.24), value: selected)
            #if os(tvOS)
            // Static web ref: the next-up episode (focused on load) wears the pink ring.
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 13.44, style: .continuous).stroke(scheme == .dark ? Color(red: 0.93, green: 0.63, blue: 0.71) : DesignTokens.Stage.brandPink, lineWidth: 2.5) }
            }
            #endif
            .overlay(alignment: .bottomTrailing) {
                Text(String(format: "%02d", ep.episodeNumber))
                    .font(TVTheme.font(size: 19.2, css: TVWeb.episodeNumberWeight))
                    .foregroundStyle(Color.white)
                    .parityLayout(text: String(format: "%02d", ep.episodeNumber), size: 19.2, weight: Int(TVWeb.episodeNumberWeight), color: Color.white)
                    .padding(.trailing, 11.6)
                    .padding(.bottom, 8.8)
            }
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(DesignTokens.Color.brandPrimary)
                    .frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.6))
                    .parityBox("img", radius: 50, fill: DesignTokens.Color.brandPrimary)
                    .padding(10.5)
            }
            .offset(y: selected ? -7 : 0) // web: only the art rises; the caption stays
            Text(code)
                .font(TVTheme.font(size: 8.83, css: 700))
                .foregroundStyle(selected ? Color.white : DesignTokens.Color.textDisabled)
                .lineLimit(1)
                .parityLayout(text: code, size: 8.83, weight: 700, color: selected ? Color.white : DesignTokens.Color.textDisabled)
                .fixedSize()
                .placed(x: 0, y: 158, w: 48, h: 13.2)
            Text(title)
                .font(TVTheme.font(size: 11.52, css: 610))
                .tracking(-0.17)
                .foregroundStyle(selected ? Color.white : DesignTokens.Color.textPrimary)
                .lineLimit(1)
                .parityLayout(text: title, size: 11.52, weight: 610, color: selected ? Color.white : DesignTokens.Color.textPrimary, tracking: -0.17)
                .placed(x: 49.3, y: 155, w: 218.7, h: 17.3)
        }
        .frame(width: 268, height: 179.53, alignment: .topLeading)
        .frame(width: 268, height: 190, alignment: .topLeading)
        // Media cards show focus as a soft shadow plus a lift, never a ring or fill (owner ruling). Pinned web values
        // (page-layout spec, section 5 item 1a): the card rises 7 px over 260 ms, cubic-bezier(0.2, 0.8, 0.2, 1).
        .parityAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26), value: selected)
        let episodeName = "\(String(format: "%02d", ep.episodeNumber)) \(code.replacingOccurrences(of: "S ", with: "S").replacingOccurrences(of: "E ", with: "E")) \(title)"
        if let mediaFileID = episode.mediaFileID, !frozen {
            NavigationLink {
                TVPlayerView(
                    mediaFileID: mediaFileID,
                    title: title,
                    apiClient: apiClient,
                    suggestionsWorkID: detail.work.id,
                    artworkPath: detail.work.images.first(where: { $0.kind == .poster })?.url ?? detail.work.images.first?.url,
                    queue: PlaybackQueueBuilder.episodes(after: episode.id, seriesTitle: detail.work.title, seasons: ordered),
                    subtitle: PlaybackQueueBuilder.episodeSubtitle(
                        series: detail.work.title,
                        season: season.season.seasonNumber,
                        episode: ep.episodeNumber
                    )
                )
            } label: {
                card.parityBox("link", text: episodeName)
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .accessibilityLabel(episodeName)
            .accessibilityAddTraits(.isLink) // it opens the player
            .focused($focusedEpisodeID, equals: ep.id)
        } else {
            card
        }
    }

    private func backdropURL(for work: Work) -> URL? {
        let path = work.images.first(where: { $0.kind == .backdrop })?.url
            ?? work.images.first(where: { $0.kind == .poster })?.url
        guard let path else { return nil }
        return apiClient.artworkURL(forPath: path)
    }
}
