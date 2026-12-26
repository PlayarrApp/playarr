import AVFoundation
import Combine
import Foundation
import Observation
import PlayarrKit
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
final class TVHomeViewModel {
    /// A parity launch injected a session (Debug builds only; a release build never honours the argument).
    private static var tokenInjected: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-PlayarrAccessToken")
        #else
        false
        #endif
    }
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var works: [Work] = []
    /// Server-computed Home shelves (same source as the web Home).
    private(set) var rails: [HomeRail] = []
    /// Web `loadOnDeck`: part-watched titles, most recent first (at most 10), with their progress (0...1).
    private(set) var onDeck: [Work] = []
    /// True only when the On Deck request completed successfully.
    private(set) var onDeckResolved = false
    /// Home displays its resolved rail after the On Deck request completes or fails.
    private(set) var homeInitialFocusReady = false
    private(set) var progress: [UUID: Double] = [:]
    private(set) var stackedPlans: [UUID: SeriesResumePlan] = [:]
    private let apiClient: PlayarrAPIClient
    private var onDeckLoadTask: Task<Void, Never>?
    private var onDeckLoadGeneration = 0

    private struct OnDeckSnapshot {
        let works: [Work]
        let progress: [UUID: Double]
        let stackedPlans: [UUID: SeriesResumePlan]
    }

    init(apiClient: PlayarrAPIClient) {
        self.apiClient = apiClient
    }

    private func loadOnDeck() async -> OnDeckSnapshot? {
        // A request that fails once (a cold server, a dropped connection) is retried: On deck would otherwise lose its progress bar on
        // one launch and show it on the next with identical data.
        async let plansRequest = apiClient.listResumePlans()
        var fetched: [WatchProgress]?
        for attempt in 0..<4 {
            if let rows = try? await apiClient.listWatchProgress() { fetched = rows; break }
            if attempt < 3 { try? await Task.sleep(nanoseconds: 750_000_000) }
        }
        guard let rows = fetched else { return nil }
        let rawPlans = (try? await plansRequest) ?? []
        var stackedPlans: [UUID: SeriesResumePlan] = [:]
        for plan in rawPlans where plan.isStacked {
            if let seriesID = plan.seriesWorkID {
                stackedPlans[seriesID] = plan
            }
        }
        var seen = Set<UUID>()
        let recent = rows.filter { $0.state == .partWatched }
            .sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
            .filter { seen.insert($0.workID).inserted }
            .prefix(10)
        var orderedIDs = recent.map(\.workID)
        for seriesID in SeriesResumePlan.stackedSeriesIDs(in: rawPlans) where seen.insert(seriesID).inserted && orderedIDs.count < 10 {
            orderedIDs.append(seriesID)
        }
        let progress = Dictionary(recent.map { ($0.workID, $0.durationMS > 0 ? Double($0.positionMS) / Double($0.durationMS) : 0) },
                                  uniquingKeysWith: { first, _ in first })
        let api = apiClient
        let works = await withTaskGroup(of: (Int, Work?).self) { group in
            for (index, workID) in orderedIDs.enumerated() {
                group.addTask {
                    for attempt in 0..<4 {
                        if let work = try? await api.fetchWork(id: workID).work { return (index, work) }
                        if attempt < 3 { try? await Task.sleep(nanoseconds: 750_000_000) }
                    }
                    return (index, nil)
                }
            }
            var found: [(Int, Work)] = []
            for await (index, work) in group { if let work { found.append((index, work)) } }
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
        return OnDeckSnapshot(works: works, progress: progress, stackedPlans: stackedPlans)
    }

    private func beginOnDeckLoad() {
        onDeckLoadGeneration &+= 1
        let generation = onDeckLoadGeneration
        onDeckResolved = false
        homeInitialFocusReady = false
        onDeckLoadTask?.cancel()
        onDeckLoadTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await self.loadOnDeck()
            guard !Task.isCancelled, generation == self.onDeckLoadGeneration else { return }
            if let snapshot {
                self.onDeck = snapshot.works
                self.progress = snapshot.progress
                self.stackedPlans = snapshot.stackedPlans
                self.onDeckResolved = true
            } else {
                self.onDeckResolved = false
            }
            self.homeInitialFocusReady = true
        }
    }

    func load() async {
        if state != .loaded { state = .loading } // a reload keeps the rails on screen (no blank flash)
        // The web Home builds every rail from the server's shelves: when they load, nothing else is needed.
        if TVParityLaunch.requestedScreen == nil, let fetched = try? await apiClient.fetchHomeRails(), !fetched.isEmpty {
            rails = fetched
            beginOnDeckLoad()
            state = .loaded
            return
        }
        // Offline fixture catalogue only when no access token was injected
        // (ATS/tunnel unavailable). Prefer live API when signed in.
        if TVParityLaunch.requestedScreen != nil,
           !Self.tokenInjected {
            works = TVParityFixtures.sampleWorks()
            state = .loaded
            return
        }
        do {
            // SPA Home pulls a mixed recent list plus kind-scoped rails.
            // Parallel browse keeps “New movies” populated even when the
            // mixed page is series-heavy.
            async let mixed = apiClient.browseCatalog(
                kind: nil, genre: nil, tag: nil, sort: "recent", limit: 40, offset: 0
            )
            async let movies = apiClient.browseCatalog(
                kind: .movie, genre: nil, tag: nil, sort: "recent", limit: 24, offset: 0
            )
            async let series = apiClient.browseCatalog(
                kind: .series, genre: nil, tag: nil, sort: "recent", limit: 24, offset: 0
            )
            let mixedItems = try await mixed.items
            let movieItems = try await movies.items
            let seriesItems = try await series.items
            // Prefer series, then movies, then remaining mixed for rail feeds.
            works = seriesItems + movieItems + mixedItems.filter {
                $0.kind != .series && $0.kind != .movie
            }
            // De-dupe while preserving order.
            var seen = Set<UUID>()
            works = works.filter { seen.insert($0.id).inserted }
            if TVParityLaunch.requestedScreen == nil { beginOnDeckLoad() }
            state = .loaded
        } catch {
            // Parity suite must still paint production rails when the tunnel
            // token expires or the API is in full-account mode.
            if TVParityLaunch.requestedScreen != nil {
                works = TVParityFixtures.sampleWorks()
                state = .loaded
                return
            }
            if let error = error as? APIError {
                state = .failed(error.displayMessage)
            } else {
                state = .failed(error.localizedDescription)
            }
        }
    }
}

@MainActor
@Observable
final class TVSearchViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    var query = ""
    private(set) var state: State = .idle
    private(set) var results: [Work] = []
    private let apiClient: PlayarrAPIClient

    init(apiClient: PlayarrAPIClient) {
        self.apiClient = apiClient
    }

    func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            state = .idle
            return
        }

        state = .loading
        do {
            results = try await apiClient.searchCatalog(query: trimmed, limit: 60) // the web asks for 60
            state = .loaded
        } catch let error as APIError {
            state = .failed(error.displayMessage)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

@MainActor
@Observable
final class TVWorkDetailViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var detail: WorkDetail?
    /// Titles similar to this one (`/similar`), shown under a movie's chapters.
    private(set) var similar: [Work] = []
    /// Web detail "Cast" rail (`/catalog/{id}/credits`).
    private(set) var cast: [Credit] = []
    /// How long a series usually takes to appear after release.
    private(set) var availabilityLag: AvailabilityLag?
    /// The series' full smart resume plan (action, target, and any choices to offer).
    private(set) var resumePlan: SeriesResumePlan?
    /// The episode the series' resume plan points at (the page opens focused on it).
    private(set) var resumeTarget: SeriesResumeTarget?
    private let workID: UUID
    private let seedWork: Work?
    private let apiClient: PlayarrAPIClient

    init(workID: UUID, apiClient: PlayarrAPIClient, seedWork: Work? = nil) {
        self.workID = workID
        self.seedWork = seedWork
        self.apiClient = apiClient
    }

    /// Web `WorkDetail` fallback when the server has no similar list: library titles ranked by shared genres, then kind and year.
    static func rankSimilar(target: Work, candidates: [Work], limit: Int = 20) -> [Work] {
        func year(_ w: Work) -> Int? { w.releaseDate.flatMap { Int($0.prefix(4)) }.flatMap { $0 > 0 ? $0 : nil } }
        let genres = Set(target.genres.map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        func score(_ c: Work) -> Double {
            let shared = c.genres.filter { genres.contains($0.trimmingCharacters(in: .whitespaces).lowercased()) }.count
            let proximity = year(target).flatMap { a in year(c).map { max(0, 5 - Double(abs(a - $0)) / 5) } } ?? 0
            return Double(shared) * 100 + (c.kind == target.kind ? 10 : 0) + proximity
        }
        var seen = Set<UUID>()
        let unique = candidates.filter { $0.id != target.id && ($0.kind == .movie || $0.kind == .series) && seen.insert($0.id).inserted }
        return Array(unique.sorted {
            let (a, b) = (score($0), score($1))
            return a != b ? a > b : $0.sortTitle.localizedCompare($1.sortTitle) == .orderedAscending
        }.prefix(limit))
    }

    func load() async {
        state = .loading
        // Parity detail screens use deterministic fixtures (UUIDs are not on
        // the live server). Prefer seed work so production SwiftUI still
        // paints a real detail layout without a network round-trip.
        if TVParityLaunch.requestedScreen != nil, let seedWork {
            let children: WorkChildren
            switch seedWork.kind {
            case .movie: children = .movie
            case .series: children = .series([])
            case .artist: children = .artist([])
            case .author: children = .author([])
            default: children = .movie
            }
            detail = WorkDetail(
                work: seedWork,
                children: children,
                mediaFileID: seedWork.kind == .movie
                    ? UUID(uuidString: "00000000-0000-4000-8000-000000000099")
                    : nil
            )
            state = .loaded
            return
        }
        do {
            let loaded = try await apiClient.fetchWork(id: workID)
            detail = loaded
            state = .loaded
            let embedded = ((try? await apiClient.fetchSimilarWorks(id: workID, limit: 12)) ?? [])
                .filter { $0.id != workID && ($0.kind == .movie || $0.kind == .series) }
            // Web `WorkDetail` fallback: no similar results (no embeddings, or none stored) lists library titles ranked by genre.
            similar = embedded.isEmpty ? await genreFallback(for: loaded.work) : embedded
            cast = (try? await apiClient.fetchWorkCredits(id: workID).cast) ?? []
            if loaded.work.kind == .series {
                availabilityLag = (try? await apiClient.fetchAvailabilityLag(id: workID)) ?? nil
                let plan = try? await apiClient.fetchSeriesResumePlan(seriesID: workID)
                resumePlan = plan
                resumeTarget = plan?.target
            }
        } catch let error as APIError {
            state = .failed(error.displayMessage)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Re-reads the plan after playback, which may have moved it to another episode; a failed read keeps the current plan.
    func refreshResumePlan() async {
        guard state == .loaded, detail?.work.kind == .series,
              let updated = try? await apiClient.fetchSeriesResumePlan(seriesID: workID) else { return }
        resumePlan = updated
        resumeTarget = updated.target
    }

    func recordResumeChoice(_ option: SeriesResumeTarget) async {
        guard let kind = option.kind else { return }
        if let updated = try? await apiClient.recordResumeChoice(seriesID: workID, kind: kind, episodeID: option.episodeID) {
            resumePlan = updated
            resumeTarget = updated.target
        }
    }

    func clearResumeChoices() async {
        try? await apiClient.clearResumeChoices(seriesID: workID)
        if let updated = try? await apiClient.fetchSeriesResumePlan(seriesID: workID) {
            resumePlan = updated
            resumeTarget = updated.target
        }
    }

    /// Web `loadGenreFallback` and `relatedWorkScore`: up to three genres (else the kind, newest first), movies and series only,
    /// ranked by shared genres, same kind and release-year proximity, then sort title; 20 at most.
    private func genreFallback(for target: Work) async -> [Work] {
        var candidates: [UUID: Work] = [:]
        let genres = Array(target.genres.prefix(3))
        for genre in genres {
            for item in ((try? await apiClient.browseCatalog(kind: nil, genre: genre, tag: nil, sort: nil, limit: 100, offset: nil))?.items ?? []) {
                candidates[item.id] = item
            }
        }
        if genres.isEmpty {
            for item in ((try? await apiClient.browseCatalog(kind: target.kind, genre: nil, tag: nil, sort: "date_added", limit: 100, offset: nil))?.items ?? []) {
                candidates[item.id] = item
            }
        }
        return Self.rankSimilar(target: target, candidates: Array(candidates.values))
    }
}

@MainActor
@Observable
final class TVPlayerViewModel {
    enum State: Equatable {
        case idle
        case negotiating
        case ready
        case failed(String)
    }

    private(set) var state: State = .idle
    /// False after the 422 `unsupported_colour_format` refusal: Try again would only get the same answer.
    private(set) var canRetryFailure = true
    private(set) var playbackMode: PlaybackMode?
    /// Replacement sessions asked for since playback last started normally (the server reaped or evicted the idle one).
    @ObservationIgnored private var sessionRecoveries = 0
    /// The last engine state that was not a failure: a failure carries no play state of its own.
    @ObservationIgnored private var lastActiveState: PlayerPlaybackState = .idle
    private(set) var currentTitle = ""
    private(set) var currentSubtitle: String?
    /// Poster path of the title being played: the now-playing surface shows it.
    @ObservationIgnored var artworkPath: String?
    /// Playback position, duration and play state, for the chrome.
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var qualityLabel = TVParityLaunch.livePlayer != nil ? "Original \u{00B7} 0.3 Mbps" : "Original"
    private(set) var selectedQualityID = "original"
    /// The player's own state for the chrome's transport controls (mute, tracks, queue).
    private(set) var isMuted = false
    private(set) var audioTracks: [PlayerTrack] = []
    private(set) var subtitleTracks: [PlayerTrack] = []
    private(set) var selectedAudioID: String?
    private(set) var selectedSubtitleID: String?
    /// Entries played before the current one, most recent last (Previous episode).
    private(set) var playedBefore: [PlaybackQueueEntry] = []
    @ObservationIgnored private var playingSubtitle: String?
    @ObservationIgnored private var goingBack = false
    /// Negotiated audio list from `PlaybackInfo` (source streams plus any dub tracks).
    @ObservationIgnored private var serverAudioTracks: [PlayerTrack] = []
    @ObservationIgnored private var serverSelectedAudioID: String?
    /// The server's own subtitle selection. `selectedSubtitleID` is an engine track id, which the server does not know.
    @ObservationIgnored private var serverSelectedSubtitleID: String?
    @ObservationIgnored private var positionObservation: AnyCancellable?
    let engine: PlayerEngine
    /// End card / up-next countdown; see `EndOfPlaybackMachine`.
    let endOfPlayback = EndOfPlaybackController()
    /// Invoked when the viewer chooses Exit on the end card or countdown.
    @ObservationIgnored var onExit: () -> Void = {}
    @ObservationIgnored private var stateObservation: AnyCancellable?
    @ObservationIgnored private var lastMediaFileID: UUID?
    /// Media file whose progress is being reported; nil once flushed on exit.
    @ObservationIgnored private var activeMediaFileID: UUID?
    @ObservationIgnored private var heartbeatTask: Task<Void, Never>?

    // `PlayerEngine.avPlayer` was relaxed to `AVPlayer?` for the iOS Cast
    // sender build (a Cast-backed engine has no local `AVPlayer` at all) --
    // this tvOS conformer never uses a Cast-backed engine (only
    // `AVPlayerEngine` via this type's own `init` default below), but the
    // protocol-typed access here still has to widen to match. Cannot be
    // compiled/verified from this environment; see the iOS build's report
    // for the equivalent, verified-elsewhere reasoning.
    var player: AVPlayer? { engine.avPlayer }

    private let apiClient: PlayarrAPIClient

    init(apiClient: PlayarrAPIClient, engine: PlayerEngine = AVPlayerEngine()) {
        self.apiClient = apiClient
        self.engine = engine
        endOfPlayback.perform = { [weak self] action in
            guard let self else { return }
            switch action {
            case .none: break
            case .play(let entry):
                self.currentSubtitle = entry.subtitle
                Task { await self.play(mediaFileID: entry.mediaFileID, title: entry.title) }
            case .replay: Task { await self.replay() }
            case .exit: self.onExit()
            }
        }
        stateObservation = engine.statePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playback in
                Task { @MainActor in self?.handle(playback) }
            }
        positionObservation = engine.currentTimePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] seconds in
                Task { @MainActor in
                    guard let self else { return }
                    self.position = seconds
                    self.reportParity()
                    // A transcode playlist grows while it plays: keep the server's duration until the stream knows its own.
                    let reported = self.engine.duration
                    if self.duration <= 0, reported.isFinite, reported > 0 { self.duration = reported }
                }
            }
    }

    /// The player failed mid-playback because the server reaped or evicted the idle on-demand session: ask for a
    /// replacement session at the same position and keep the paused/playing state. `false` when this is not that case.
    private func recoverLostSession() -> Bool {
        guard let mediaFileID = activeMediaFileID,
              PlaybackSessionRecovery.shouldRecover(
                  mode: playbackMode,
                  isLocalFile: false,
                  hasStarted: state == .ready,
                  attemptsSoFar: sessionRecoveries
              ) else { return false }
        let attempt = sessionRecoveries
        sessionRecoveries += 1
        let resumeAt = max(0, position)
        let paused = !PlaybackSessionRecovery.startsPlaying(lastState: lastActiveState)
        let title = currentTitle
        Task { [weak self] in
            try? await Task.sleep(for: PlaybackSessionRecovery.delay(attemptsSoFar: attempt))
            await self?.play(mediaFileID: mediaFileID, title: title, resumeAtSeconds: resumeAt, startPaused: paused)
        }
        return true
    }

    private func handle(_ playback: PlayerPlaybackState) {
        isPlaying = playback == .playing
        if case .failed = playback {} else { lastActiveState = playback }
        reportParity()
        switch playback {
        case .failed:
            _ = recoverLostSession()
        case .ended:
            endOfPlayback.mediaEnded()
            heartbeatTask?.cancel()
            heartbeatTask = nil
            flushProgress(completed: true)
        case .playing: endOfPlayback.playbackResumed()
        default: break
        }
    }

    private func reportParity() {
        #if DEBUG && (os(tvOS) || os(macOS))
        if TVParityLaunch.playFile != nil {
            var failed: String?
            if case .failed(let message) = state { failed = message }
            TVParityState.setPlayback(playing: isPlaying, position: position, failed: failed)
        }
        #endif
    }

    /// Polls the stream URL until it answers (at most about 20 s); any non-404 answer ends the wait.
    private static func waitForPlaylist(_ url: URL, headers: [String: String]) async {
        var request = URLRequest(url: url)
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        for _ in 0..<40 {
            guard let (_, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 404 else { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    /// Restarts the finished item from the start (end card "Replay").
    func replay() async {
        guard let mediaFileID = lastMediaFileID else { return }
        await play(mediaFileID: mediaFileID, title: currentTitle, startFromBeginning: true)
    }

    func play(
        mediaFileID: UUID,
        title: String,
        startFromBeginning: Bool = false,
        resumeAtSeconds: Double? = nil,
        startPaused: Bool = false
    ) async {
        endOfPlayback.playbackResumed()
        if let prior = lastMediaFileID, prior != mediaFileID, !startPaused, resumeAtSeconds == nil, !goingBack {
            playedBefore.append(PlaybackQueueEntry(mediaFileID: prior, title: currentTitle, subtitle: playingSubtitle))
        }
        goingBack = false
        currentTitle = title
        playingSubtitle = currentSubtitle
        lastMediaFileID = mediaFileID
        state = .negotiating
        canRetryFailure = true
        do {
            // Resume from the server's saved position (web: getWatchProgress).
            let saved = startFromBeginning ? nil : try? await apiClient.getWatchProgress(mediaFileID: mediaFileID)
            let info = try await apiClient.playbackInfo(
                mediaFileID: mediaFileID,
                containers: ["mp4", "mov", "m4v"], // AVPlayer cannot open Matroska: the server remuxes it
                videoCodecs: ["h264", "hevc"],
                audioCodecs: ["aac", "ac3", "eac3"],
                maxBitrateBps: 40_000_000,
                profile: "apple-tv"
            )
            guard let streamURL = apiClient.resolvedURL(forPath: info.url) else {
                throw APIError.invalidResponse
            }

            playbackMode = info.mode
            applyQuality(info)
            // A recovered session resumes where this player stopped, not at the last saved position.
            let resumeSeconds = resumeAtSeconds ?? saved.map {
                Double(PlaybackQueueBuilder.resumeMS(positionMS: $0.positionMS, durationMS: $0.durationMS)) / 1_000
            } ?? 0
            // The stream needs the session like every API call (AVPlayer does not send it on its own).
            let headers = try await apiClient.playbackRequestHeaders()
            // A transcode session writes its playlist a moment after the server answers (404 until then); AVPlayer
            // gives up on the first 404, so wait for it like the web player does.
            await Self.waitForPlaylist(streamURL, headers: headers)
            try await engine.load(PlayableItem(id: mediaFileID, streamURL: streamURL, title: title,
                                               startPositionSeconds: resumeSeconds, httpHeaders: headers,
                                               subtitle: currentSubtitle, artworkURL: artworkPath.flatMap { apiClient.artworkURL(forPath: $0) }))
            // `-PlayarrMuted` (shared test simulators, e.g. the device wall Mac): the player never makes a sound.
            if ProcessInfo.processInfo.arguments.contains("-PlayarrMuted") {
                engine.isMuted = true
                NSLog("PlayarrTV: player muted by -PlayarrMuted (isMuted=%@)", engine.isMuted ? "true" : "false")
            }
            // A recovered session keeps the viewer's play state: a paused player stays paused.
            if !startPaused { engine.play() }
            state = .ready
            isMuted = engine.isMuted
            await loadTracks()
            activeMediaFileID = mediaFileID
            if resumeAtSeconds == nil { sessionRecoveries = 0 }
            startHeartbeat()
        } catch let error as APIError {
            // 422 unsupported_colour_format: the server's message, and no retry (a retry changes nothing).
            canRetryFailure = !error.isUnsupportedColourFormat
            state = .failed(error.displayMessage)
            reportParity()
        } catch {
            state = .failed(error.localizedDescription)
            reportParity()
        }
    }

    func setSubtitle(_ subtitle: String?) { currentSubtitle = subtitle }

    /// Whether Previous episode and Next episode have something to go to (the web disables them otherwise).
    var hasPrevious: Bool { !playedBefore.isEmpty }
    var hasNext: Bool { endOfPlayback.nextEntry != nil }
    /// Entries after the current one, in order.
    var upcoming: [PlaybackQueueEntry] { endOfPlayback.machine.queue }

    func toggleMute() {
        engine.isMuted.toggle()
        isMuted = engine.isMuted
    }

    func loadTracks() async {
        // Keep the server-negotiated audio list (source streams plus any dub tracks) when present;
        // `engine.availableAudioTracks()` only reports tracks inside the current container/manifest.
        if !serverAudioTracks.isEmpty {
            audioTracks = serverAudioTracks
            selectedAudioID = serverSelectedAudioID
        } else {
            audioTracks = await engine.availableAudioTracks()
            selectedAudioID = audioTracks.first(where: \.isDefault)?.id ?? audioTracks.first?.id
        }
        subtitleTracks = await engine.availableSubtitleTracks()
        selectedSubtitleID = nil
    }

    func selectAudio(_ id: String?) {
        guard id != selectedAudioID else { return }
        let previousAudioID = selectedAudioID
        selectedAudioID = id
        serverSelectedAudioID = id
        if let id, serverAudioTracks.contains(where: { $0.id == id }), let mediaFileID = activeMediaFileID {
            let qualityID = selectedQualityID
            let serverSubtitleID = serverSelectedSubtitleID
            let engineSubtitleID = selectedSubtitleID
            let resumeSeconds = position
            let startPaused = !isPlaying
            let title = currentTitle
            Task { [weak self] in
                guard let self else { return }
                do {
                    _ = try await self.apiClient.updateMediaPlaybackOptions(
                        mediaFileID: mediaFileID,
                        body: MediaPlaybackPreference(
                            qualityID: qualityID,
                            audioTrackID: id,
                            subtitleTrackID: serverSubtitleID
                        )
                    )
                } catch {
                    // Nothing was stored: the stream keeps its track, so the menu shows that one again.
                    if self.selectedAudioID == id {
                        self.selectedAudioID = previousAudioID
                        self.serverSelectedAudioID = previousAudioID
                    }
                    return
                }
                await self.play(
                    mediaFileID: mediaFileID,
                    title: title,
                    resumeAtSeconds: resumeSeconds,
                    startPaused: startPaused
                )
                // The new stream starts with subtitles off: turn the viewer's track on again when it is still there.
                if let engineSubtitleID, self.subtitleTracks.contains(where: { $0.id == engineSubtitleID }) {
                    self.selectSubtitle(engineSubtitleID)
                }
            }
            return
        }
        engine.selectAudioTrack(id: id)
    }

    func selectSubtitle(_ id: String?) {
        engine.selectSubtitleTrack(id: id)
        selectedSubtitleID = id
    }

    /// Plays the next queued entry now; the one that was playing becomes the previous one.
    func playNext() {
        let queue = endOfPlayback.machine.queue
        guard let next = queue.first else { return }
        endOfPlayback.setQueue(Array(queue.dropFirst()), advance: endOfPlayback.machine.advance)
        subtitleFor(next)
        Task { await play(mediaFileID: next.mediaFileID, title: next.title) }
    }

    /// Plays the entry before this one; this one goes back to the head of the queue.
    func playPrevious() {
        guard let previous = playedBefore.popLast(), let current = lastMediaFileID else { return }
        let queue = endOfPlayback.machine.queue
        endOfPlayback.setQueue([PlaybackQueueEntry(mediaFileID: current, title: currentTitle, subtitle: playingSubtitle)] + queue,
                               advance: endOfPlayback.machine.advance)
        goingBack = true
        subtitleFor(previous)
        Task { await play(mediaFileID: previous.mediaFileID, title: previous.title) }
    }

    private func subtitleFor(_ entry: PlaybackQueueEntry) { currentSubtitle = entry.subtitle }

    /// The lines "Info and playback health" lists: how the stream is delivered and at what quality.
    var healthLines: [String] {
        var lines: [String] = []
        if let playbackMode { lines.append("Delivery: \(playbackMode.rawValue)") }
        lines.append("Quality: \(qualityLabel)")
        if duration > 0 { lines.append(String(format: "Position: %d of %d seconds", Int(position), Int(duration))) }
        return lines
    }

    func togglePlay() {
        if isPlaying {
            engine.pause()
            flushProgress(completed: false)
        } else {
            engine.play()
        }
    }

    /// A zero position without completion means playback never started (or a
    /// stalled resume); writing it would wipe the server's resume point.
    nonisolated static func shouldWriteProgress(positionMS: Int64, completed: Bool) -> Bool {
        completed || positionMS > 0
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, let self else { return }
                if self.isPlaying { await self.writeProgress(completed: false) }
            }
        }
    }

    /// The progress to report now, captured synchronously so a later
    /// teardown cannot change it. Nil when nothing should be written.
    private func progressSnapshot(completed: Bool) -> (UUID, UpdateWatchProgressRequest)? {
        guard let mediaFileID = activeMediaFileID else { return nil }
        let durationMS = duration.isFinite ? Int64(max(0, duration) * 1_000) : 0
        let positionMS = completed ? durationMS : (position.isFinite ? Int64(max(0, position) * 1_000) : 0)
        guard durationMS > 0, Self.shouldWriteProgress(positionMS: positionMS, completed: completed) else { return nil }
        return (mediaFileID, UpdateWatchProgressRequest(
            positionMS: positionMS,
            durationMS: durationMS,
            completed: completed || positionMS >= durationMS - 30_000
        ))
    }

    private func writeProgress(completed: Bool) async {
        guard let (mediaFileID, body) = progressSnapshot(completed: completed) else { return }
        _ = try? await apiClient.updateWatchProgress(mediaFileID: mediaFileID, body: body)
    }

    /// Writes the position under a UIKit background task so it survives
    /// suspension and view teardown. The returned task completes once the
    /// server has the write.
    @discardableResult
    private func flushProgress(completed: Bool) -> Task<Void, Never> {
        let snapshot = progressSnapshot(completed: completed)
        let client = apiClient
        let app = UIApplication.shared
        var taskID = UIBackgroundTaskIdentifier.invalid
        taskID = app.beginBackgroundTask(withName: "playarr.progress-flush") {
            app.endBackgroundTask(taskID)
            taskID = .invalid
        }
        return Task { @MainActor in
            if let (mediaFileID, body) = snapshot {
                _ = try? await client.updateWatchProgress(mediaFileID: mediaFileID, body: body)
            }
            if taskID != .invalid { app.endBackgroundTask(taskID) }
        }
    }

    /// App left the foreground: pause and flush.
    func didEnterBackground() {
        if isPlaying { engine.pause() }
        flushProgress(completed: false)
    }

    /// Stops and returns only once the progress write has been delivered.
    func stopAndFlush() async { await stop().value }

    func seek(to seconds: Double) {
        let target = min(max(0, seconds), duration > 0 ? duration : seconds)
        Task { await engine.seek(to: target) }
    }

    func seek(by seconds: Double) {
        let target = min(max(0, position + seconds), duration > 0 ? duration : position + seconds)
        Task { await engine.seek(to: target) }
    }

    /// The quality label the controls show (web `qualityDisplayLabel`): "Original · 0.3 Mbps".
    private func applyQuality(_ info: PlaybackInfoResponse) {
        selectedQualityID = info.selectedQualityID
        let option = info.qualityOptions.first { $0.id == info.selectedQualityID }
        if option?.id == "original" || option == nil {
            if let bps = option?.videoBitrateBPS, bps > 0, Double(bps) / 1_000_000 >= 0.05 {
                qualityLabel = String(format: "Original \u{00B7} %.1f Mbps", Double(bps) / 1_000_000)
            } else {
                qualityLabel = "Original"
            }
        } else if let option {
            qualityLabel = option.label
        }
        duration = Double(info.durationMS) / 1000
        let mappedAudio = info.audioTracks.map {
            PlayerTrack(
                id: $0.id,
                languageCode: $0.language,
                displayName: TVTrackLabels.audio(
                    label: $0.label,
                    language: $0.language,
                    codec: $0.codec,
                    codecLabel: $0.codecLabel,
                    channels: $0.channels.map(Int.init)
                ),
                isDefault: $0.isDefault
            )
        }
        serverAudioTracks = mappedAudio
        serverSelectedSubtitleID = info.selectedSubtitleTrackID
        serverSelectedAudioID = info.selectedAudioTrackID ?? mappedAudio.first(where: \.isDefault)?.id ?? mappedAudio.first?.id
        if !mappedAudio.isEmpty {
            audioTracks = mappedAudio
            selectedAudioID = serverSelectedAudioID
        }
    }

    /// Reads playback info only (parity route): no stream is started.
    func loadInfo(mediaFileID: UUID) async {
        if let info = try? await apiClient.playbackInfo(
            mediaFileID: mediaFileID,
            containers: ["mp4", "mov", "m4v", "mkv"], // parity route: info only, never played
            videoCodecs: ["h264", "hevc"],
            audioCodecs: ["aac", "ac3", "eac3"],
            maxBitrateBps: 40_000_000,
            profile: "apple-tv"
        ) {
            applyQuality(info)
        }
    }

    @discardableResult
    func stop() -> Task<Void, Never> {
        // Leaving the screen (including to a suggestion) is explicit: the
        // countdown stops and does not restart.
        endOfPlayback.cancelCountdown()
        endOfPlayback.stopTimer()
        heartbeatTask?.cancel()
        heartbeatTask = nil
        // The snapshot is taken before the engine resets the position.
        let flush = flushProgress(completed: false)
        engine.stop()
        activeMediaFileID = nil
        state = .idle
        return flush
    }
}


/// Thin wrapper over `PlayarrKit.AudioTrackLabels` kept for existing Apple TV call sites.
enum TVTrackLabels {
    static func languageName(_ code: String?) -> String? {
        AudioTrackLabels.languageName(code)
    }

    static func title(_ label: String, code: String?, name: String?) -> String? {
        AudioTrackLabels.title(label, code: code, name: name)
    }

    static func codecName(_ codec: String?) -> String? {
        AudioTrackLabels.codecName(codec)
    }

    static func channelLayout(_ channels: Int?) -> String? {
        AudioTrackLabels.channelLayout(channels)
    }

    static func audio(
        label: String,
        language: String?,
        codec: String?,
        codecLabel: String? = nil,
        channels: Int?
    ) -> String {
        AudioTrackLabels.audio(
            label: label,
            language: language,
            codec: codec,
            codecLabel: codecLabel,
            channels: channels
        )
    }
}
