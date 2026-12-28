import AVFoundation
import Combine
import Foundation
import PlayarrKit
@testable import PlayarrApp
import XCTest

@MainActor
final class WorkDetailViewModelTests: XCTestCase {
    func testSeriesResumePlanDecodesActionAndChoiceRequirement() throws {
        let episodeID = UUID()
        let plan = try JSONDecoder().decode(
            SeriesResumePlan.self,
            from: Data("{\"action\":\"resume\",\"needs_choice\":true,\"target\":{\"episode_id\":\"\(episodeID.uuidString)\",\"media_file_id\":null}}".utf8)
        )

        XCTAssertEqual(plan.action, "resume")
        XCTAssertEqual(plan.needsChoice, true)
        XCTAssertEqual(plan.target?.episodeID, episodeID)
    }

    func testSeriesResumePlanDecodesOptionsAndRequiresChoice() throws {
        let seriesID = UUID()
        let firstID = UUID()
        let secondID = UUID()
        let firstFileID = UUID()
        let secondFileID = UUID()
        let json = """
        {
          "series_work_id": "\(seriesID.uuidString)",
          "action": "resume",
          "reason": "choice_required",
          "needs_choice": true,
          "ask_reasons": ["multiple_unfinished"],
          "target": {
            "kind": "unfinished",
            "episode_id": "\(firstID.uuidString)",
            "media_file_id": "\(firstFileID.uuidString)",
            "season_number": 1,
            "episode_number": 2,
            "label": "S01E02",
            "title": "Sample Episode 2",
            "position_ms": 600000,
            "duration_ms": 1800000,
            "progress_percent": 33
          },
          "options": [
            {
              "kind": "unfinished",
              "episode_id": "\(firstID.uuidString)",
              "media_file_id": "\(firstFileID.uuidString)",
              "season_number": 1,
              "episode_number": 2,
              "label": "S01E02",
              "title": "Sample Episode 2",
              "position_ms": 600000,
              "duration_ms": 1800000,
              "progress_percent": 33
            },
            {
              "kind": "next_in_series",
              "episode_id": "\(secondID.uuidString)",
              "media_file_id": "\(secondFileID.uuidString)",
              "season_number": 1,
              "episode_number": 3,
              "label": "S01E03",
              "position_ms": 0,
              "duration_ms": 1800000,
              "progress_percent": 0
            }
          ]
        }
        """
        let plan = try JSONDecoder().decode(SeriesResumePlan.self, from: Data(json.utf8))

        XCTAssertEqual(plan.seriesWorkID, seriesID)
        XCTAssertEqual(plan.reason, "choice_required")
        XCTAssertEqual(plan.askReasons, ["multiple_unfinished"])
        XCTAssertTrue(plan.requiresChoice)
        XCTAssertEqual(plan.buttonLabel, "Resume")
        XCTAssertEqual(plan.options.count, 2)
        XCTAssertEqual(plan.options[0].caption, "Unfinished")
        XCTAssertEqual(plan.options[0].displayTitle, "S01E02 \u{00B7} Sample Episode 2")
        XCTAssertEqual(plan.options[0].progressPercent, 33)
        XCTAssertEqual(plan.options[1].caption, "Next in series")
        XCTAssertEqual(plan.options[1].displayTitle, "S01E03")
    }

    func testTabletEpisodeRuntimeRoundsToNearestMinute() {
        XCTAssertEqual(WorkDetailView.runtimeLabel(41 * 60_000 + 29_000), "41 min")
        XCTAssertEqual(WorkDetailView.runtimeLabel(41 * 60_000 + 30_000), "42 min")
        XCTAssertEqual(WorkDetailView.runtimeLabel(59 * 60_000 + 30_000), "1h")
        XCTAssertEqual(WorkDetailView.runtimeLabel(90 * 60_000), "1h 30m")
    }

    func testTabletYearRangeIncludesOnlyLaterSeriesEndYear() {
        XCTAssertEqual(WorkDetailView.tabletYearRangeLabel(releaseDate: "2011-01-01", endDate: "2019-01-01"), "2011–2019")
        XCTAssertEqual(WorkDetailView.tabletYearRangeLabel(releaseDate: "2011-01-01", endDate: "2011-12-31"), "2011")
        XCTAssertNil(WorkDetailView.tabletYearRangeLabel(releaseDate: nil, endDate: "2019-01-01"))
    }

    func testTabletSynopsisLineBoxTracksWebLeadingAcrossLineCountsAndAbsentSynopsis() {
        for fontSize: CGFloat in [9.28, 18.56] {
            let nativeLineHeight = fontSize * 1.364
            let metrics = WorkDetailView.tabletSynopsisLayoutMetrics(
                fontSize: fontSize,
                nativeLineHeight: nativeLineHeight,
                hasSynopsis: true
            )
            let webLineHeight = fontSize * 1.58

            for lineCount in 1...5 {
                let nativeTextAndFinalLineBox = CGFloat(lineCount) * nativeLineHeight
                    + CGFloat(lineCount - 1) * metrics.lineSpacing
                    + metrics.trailingPadding
                XCTAssertEqual(nativeTextAndFinalLineBox, CGFloat(lineCount) * webLineHeight, accuracy: 0.001)
            }
            XCTAssertEqual(metrics.actionsTopMargin, 12, accuracy: 0.001)
        }

        let absentSynopsis = WorkDetailView.tabletSynopsisLayoutMetrics(
            fontSize: 9.28,
            nativeLineHeight: 12.66,
            hasSynopsis: false
        )
        XCTAssertEqual(absentSynopsis.lineSpacing, 0, accuracy: 0.001)
        XCTAssertEqual(absentSynopsis.trailingPadding, 0, accuracy: 0.001)
        XCTAssertEqual(absentSynopsis.actionsTopMargin, 12, accuracy: 0.001)
    }

    func testTabletEpisodeAirDateUsesResolvedLocaleAndUTC() throws {
        let input = "2026-01-02"
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withFullDate]
        parser.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = try XCTUnwrap(parser.date(from: input))
        let expected = DateFormatter()
        expected.locale = PlayarrLanguagePreference.load(from: .standard).resolve().locale
        expected.timeZone = TimeZone(secondsFromGMT: 0)!
        expected.setLocalizedDateFormatFromTemplate("dMMMy")

        XCTAssertEqual(WorkDetailView.airDateLabel(input), expected.string(from: date))
    }

    func testInitialSeriesEpisodeUsesResumeTargetThenFirstPlayableFallback() throws {
        let seriesID = UUID()
        let seasonID = UUID()
        let firstID = UUID()
        let nextID = UUID()
        let nextMediaID = UUID()
        let season = Season(
            id: seasonID,
            seriesWorkID: seriesID,
            seasonNumber: 1,
            monitored: true,
            availability: .available
        )
        let seasons = [SeasonDetail(season: season, episodes: [
            EpisodeDetail(episode: Episode(id: firstID, seasonID: seasonID, episodeNumber: 1, monitored: true, availability: .available), mediaFileID: UUID()),
            EpisodeDetail(episode: Episode(id: nextID, seasonID: seasonID, episodeNumber: 2, monitored: true, availability: .available), mediaFileID: nextMediaID)
        ])]
        let target = try JSONDecoder().decode(
            SeriesResumeTarget.self,
            from: Data("{\"episode_id\":\"\(nextID.uuidString)\",\"media_file_id\":\"\(nextMediaID.uuidString)\"}".utf8)
        )

        let resumed = WorkDetailViewModel.initialSeriesEpisode(
            seasons: seasons,
            resumeTarget: target
        )
        let fallback = WorkDetailViewModel.initialSeriesEpisode(
            seasons: seasons,
            resumeTarget: nil
        )

        XCTAssertEqual(resumed?.episode.id, nextID)
        XCTAssertEqual(fallback?.episode.id, firstID)

        let staleEpisodeTarget = try JSONDecoder().decode(
            SeriesResumeTarget.self,
            from: Data("{\"episode_id\":\"\(UUID().uuidString)\",\"media_file_id\":\"\(nextMediaID.uuidString)\"}".utf8)
        )
        let mediaFileFallback = WorkDetailViewModel.initialSeriesEpisode(
            seasons: seasons,
            resumeTarget: staleEpisodeTarget
        )
        XCTAssertEqual(mediaFileFallback?.episode.id, nextID)
    }

    func testLoadPublishesFetchedDetail() async {
        let workID = UUID()
        let detail = WorkDetail(
            work: Work(
                id: workID,
                kind: .movie,
                title: "Test Film",
                sortTitle: "Test Film",
                addedAt: Date(timeIntervalSince1970: 1_700_000_000),
                monitored: true,
                availability: .available
            ),
            children: .movie,
            mediaFileID: UUID()
        )
        let viewModel = WorkDetailViewModel(
            apiClient: WorkDetailAPIClient(result: .success(detail)),
            workID: workID
        )

        await viewModel.load()

        XCTAssertEqual(viewModel.loadState, .loaded)
        XCTAssertEqual(viewModel.detail?.work.title, "Test Film")
        XCTAssertEqual(viewModel.detail?.mediaFileID, detail.mediaFileID)
    }

    func testLoadPublishesAPIError() async {
        let viewModel = WorkDetailViewModel(
            apiClient: WorkDetailAPIClient(result: .failure(APIError.notFound(nil))),
            workID: UUID()
        )

        await viewModel.load()

        guard case .failed(let message) = viewModel.loadState else {
            return XCTFail("Expected the view model to report a failed load")
        }
        XCTAssertFalse(message.isEmpty)
        XCTAssertNil(viewModel.detail)
    }
}

@MainActor
final class HomeParityTests: XCTestCase {
    func testHomeRailsMatchWebOrderingAndDoNotRepeatTitles() {
        let movieA = makeWork(title: "Movie A", kind: .movie, addedAt: 6)
        let movieB = makeWork(title: "Movie B", kind: .movie, addedAt: 3)
        let seriesA = makeWork(title: "Series A", kind: .series, addedAt: 5)
        let seriesB = makeWork(title: "Series B", kind: .series, addedAt: 2)
        let siteA = makeWork(title: "Site A", kind: .site, addedAt: 4)
        let siteB = makeWork(title: "Site B", kind: .site, addedAt: 1)

        let rails = HomeViewModel.makeRails(
            movies: [movieA, movieB],
            series: [seriesA, seriesB],
            sites: [siteA, siteB],
            onDeck: [seriesA]
        )

        XCTAssertEqual(rails.map(\.title), ["On deck", "New movies", "New series", "New sites"])
        XCTAssertEqual(rails.first?.works, [seriesA])
        let displayedIDs = rails.flatMap(\.works).map(\.id)
        XCTAssertEqual(Set(displayedIDs).count, displayedIDs.count)
    }

    func testPhoneHomeUsesBoundedWebCarouselAndArtworkGeometry() {
        XCTAssertEqual(HomeLayout.backdropHeight(viewportHeight: 800, phone: true), 440, accuracy: 0.001)
        XCTAssertEqual(HomeLayout.carouselHeight(cardWidth: 184, phone: true), 155.5, accuracy: 0.001)
        XCTAssertEqual(HomeLayout.railWidth(viewportWidth: 402, phone: true), 402, accuracy: 0.001)
        XCTAssertEqual(HomeLayout.cardWidth(viewportWidth: 402, phone: true), 184.92, accuracy: 0.001)
        XCTAssertEqual(HomeLayout.phoneGutter, 16, accuracy: 0.001)
        XCTAssertEqual(HomeLayout.phoneTopOffset, 78, accuracy: 0.001)
        XCTAssertLessThanOrEqual(
            HomeLayout.phoneGutter + HomeLayout.cardWidth(viewportWidth: 402, phone: true) * 2 + 12,
            402
        )
        XCTAssertEqual(HomeLayout.backdropHeight(viewportHeight: 800, phone: false), 800, accuracy: 0.001)
    }

    func testLandscapePhoneUsesMobileWebLayout() {
        XCTAssertTrue(PlayarrLayout.isPhone(CGSize(width: 852, height: 393)))
        XCTAssertTrue(PlayarrLayout.isPhone(CGSize(width: 393, height: 852)))
        XCTAssertFalse(PlayarrLayout.isPhone(CGSize(width: 1_024, height: 768)))
    }

    private func makeWork(title: String, kind: WorkKind, addedAt: TimeInterval) -> Work {
        Work(
            id: UUID(),
            kind: kind,
            title: title,
            sortTitle: title,
            addedAt: Date(timeIntervalSince1970: addedAt),
            monitored: true,
            availability: .available
        )
    }
}

final class NativePlayerDefaultsTests: XCTestCase {
    func testReadsWebEquivalentPlaybackDefaults() {
        let suiteName = "NativePlayerDefaultsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(
            NativePlayerDefaults.read(from: defaults),
            NativePlayerDefaults(
                qualityID: "original",
                subtitleMode: "off",
                subtitleLanguage: "en",
                audioLanguage: "en"
            )
        )

        defaults.set("h264-720p-4mbps", forKey: NativePlayerDefaults.qualityKey)
        defaults.set("always", forKey: NativePlayerDefaults.subtitleModeKey)
        defaults.set("ja", forKey: NativePlayerDefaults.subtitleLanguageKey)
        defaults.set("th", forKey: NativePlayerDefaults.audioLanguageKey)

        let configured = NativePlayerDefaults.read(from: defaults)
        XCTAssertEqual(configured.profile, "h264-720p-4mbps")
        XCTAssertEqual(configured.subtitleMode, "always")
        XCTAssertEqual(configured.subtitleLanguage, "ja")
        XCTAssertEqual(configured.audioLanguage, "th")
    }
}

@MainActor
final class PlayerViewModelLifecycleTests: XCTestCase {
    func testPlaybackResumesProgressAndStartsServerSession() async throws {
        let mediaFileID = UUID()
        let sessionID = UUID()
        let recorder = PlaybackEventRecorder()
        let apiClient = PlayerLifecycleAPIClient(
            mediaFileID: mediaFileID,
            sessionID: sessionID,
            recorder: recorder
        )
        let engine = PlayerEngineSpy(duration: 120)
        let downloadRepository = DownloadRepository(apiClient: apiClient)
        let viewModel = PlayerViewModel(engine: engine, apiClient: apiClient, downloadRepository: downloadRepository)

        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")

        XCTAssertEqual(viewModel.loadState, .playing)
        XCTAssertEqual(viewModel.duration, 120, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(engine.loadedItem).startPositionSeconds, 42, accuracy: 0.001)
        XCTAssertEqual(engine.loadedItem?.httpHeaders["Authorization"], "Bearer test")
        XCTAssertTrue(engine.didPlay)
        let events = await recorder.events
        XCTAssertEqual(events.map(\.kind), ["start"])
        XCTAssertEqual(events.first?.sessionID, sessionID)
    }

    private func makePlayer() -> (PlayerViewModel, PlayerEngineSpy, PlaybackEventRecorder, UUID) {
        let mediaFileID = UUID()
        let recorder = PlaybackEventRecorder()
        let apiClient = PlayerLifecycleAPIClient(mediaFileID: mediaFileID, sessionID: UUID(), recorder: recorder)
        let engine = PlayerEngineSpy(duration: 120)
        let viewModel = PlayerViewModel(engine: engine, apiClient: apiClient, downloadRepository: DownloadRepository(apiClient: apiClient))
        return (viewModel, engine, recorder, mediaFileID)
    }

    func testStopAndFlushDeliversProgressBeforeReturning() async {
        let (viewModel, engine, recorder, mediaFileID) = makePlayer()
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")
        engine.timeSubject.send(55)
        try? await Task.sleep(for: .milliseconds(100))

        await viewModel.stopAndFlush()

        let writes = await recorder.progressWrites
        XCTAssertEqual(writes.last?.positionMS, 55_000)
        XCTAssertEqual(writes.last?.durationMS, 120_000)
        XCTAssertEqual(engine.state, .idle)
        let kinds = await recorder.events.map(\.kind)
        XCTAssertEqual(kinds.last, "stop")
    }

    func testLeavingTheAppPausesUnlessPictureInPictureIsActive() async {
        let cases: [(active: Bool, expected: PlayerPlaybackState)] = [(false, .paused), (true, .playing)]
        for (pictureInPicture, expected) in cases {
            let (viewModel, engine, recorder, mediaFileID) = makePlayer()
            await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")
            engine.isPictureInPictureActive = pictureInPicture
            engine.stateSubject.send(.playing)
            engine.timeSubject.send(55)
            try? await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(viewModel.engineState, .playing)

            viewModel.didEnterBackground()
            try? await Task.sleep(for: .milliseconds(100))

            XCTAssertEqual(engine.state, expected)
            let writes = await recorder.progressWrites
            XCTAssertEqual(writes.last?.positionMS, 55_000)
        }
    }

    func testStopNeverWritesZeroPositionWhenPlaybackNeverStarted() async {
        let (viewModel, _, recorder, mediaFileID) = makePlayer()
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")

        await viewModel.stopAndFlush()

        let writes = await recorder.progressWrites
        XCTAssertTrue(writes.isEmpty)
    }

    func testProgressWritePolicy() {
        XCTAssertFalse(PlayerViewModel.shouldWriteProgress(positionMS: 0, completed: false))
        XCTAssertTrue(PlayerViewModel.shouldWriteProgress(positionMS: 1, completed: false))
        XCTAssertTrue(PlayerViewModel.shouldWriteProgress(positionMS: 0, completed: true))
    }

    func testLibraryLanguageSelectionFiltersBrowseAndCanBeClearedByToggling() async {
        let recorder = LibraryBrowseRecorder()
        let viewModel = LibraryViewModel(apiClient: LibraryLanguageAPIClient(recorder: recorder))

        await viewModel.toggleAudioLanguage("en")

        XCTAssertEqual(viewModel.selectedAudioLanguages, ["en"])
        let filteredCalls = await recorder.filteredCalls
        XCTAssertEqual(filteredCalls, [LibraryBrowseCall(audio: ["en"], subtitles: [])])
        XCTAssertEqual(viewModel.languageFacets?.audio.first?.code, "en")

        await viewModel.toggleAudioLanguage("en")

        XCTAssertTrue(viewModel.selectedAudioLanguages.isEmpty)
        let unfilteredBrowseCount = await recorder.unfilteredBrowseCount
        XCTAssertEqual(unfilteredBrowseCount, 1)
    }
}

private struct LibraryBrowseCall: Equatable, Sendable {
    let audio: [String]
    let subtitles: [String]
}

private actor LibraryBrowseRecorder {
    private(set) var filteredCalls: [LibraryBrowseCall] = []
    private(set) var unfilteredBrowseCount = 0

    func recordFiltered(audio: [String], subtitles: [String]) {
        filteredCalls.append(LibraryBrowseCall(audio: audio, subtitles: subtitles))
    }

    func recordUnfiltered() { unfilteredBrowseCount += 1 }
}

private struct LibraryLanguageAPIClient: PlayarrAPIClient {
    let recorder: LibraryBrowseRecorder
    let baseURL = URL(string: "https://playarr.example")!

    func fetchHealth() async throws {}
    func fetchReadiness() async throws {}
    func fetchVersion() async throws -> VersionEnvelope {
        VersionEnvelope(serverVersion: "0.1.0", apiVersion: "v1")
    }
    func login(_ body: LoginRequest) async throws -> LoginResponse { throw APIError.unauthorized(nil) }
    func browseCatalog(kind: WorkKind?, genre: String?, tag: String?, sort: String?, limit: Int?, offset: Int?) async throws -> CatalogPage {
        await recorder.recordUnfiltered()
        return CatalogPage(items: [], total: 0)
    }
    func browseCatalog(kind: WorkKind?, sort: String?, order: String?, audioLang: [String], subtitleLang: [String], limit: Int?, offset: Int?) async throws -> CatalogPage {
        await recorder.recordFiltered(audio: audioLang, subtitles: subtitleLang)
        return CatalogPage(items: [], total: 0)
    }
    func searchCatalog(query: String, limit: Int?) async throws -> [Work] { [] }
    func fetchWork(id: UUID) async throws -> WorkDetail { throw APIError.notFound(nil) }
    func playbackInfo(
        mediaFileID: UUID,
        containers: [String],
        videoCodecs: [String],
        audioCodecs: [String],
        maxBitrateBps: Int64?,
        profile: String?
    ) async throws -> PlaybackInfoResponse { throw APIError.notFound(nil) }
    func requestData(method: String, path: String, query: [URLQueryItem], body: Data?, expectedStatuses: Set<Int>) async throws -> Data {
        Data(#"{"audio":[{"code":"en","name":"English","count":1}],"subtitle":[]}"#.utf8)
    }
    func sendWebhook(instanceID: UUID, payload: Data) async throws {}
    func resolvedURL(forPath path: String) -> URL? { URL(string: path, relativeTo: baseURL)?.absoluteURL }
}

private struct WorkDetailAPIClient: PlayarrAPIClient {
    let result: Result<WorkDetail, Error>
    let baseURL = URL(string: "https://playarr.example")!

    func fetchHealth() async throws {}
    func fetchReadiness() async throws {}
    func fetchVersion() async throws -> VersionEnvelope {
        VersionEnvelope(serverVersion: "0.1.0", apiVersion: "v1")
    }
    func login(_ body: LoginRequest) async throws -> LoginResponse {
        throw APIError.unauthorized(nil)
    }
    func browseCatalog(
        kind: WorkKind?,
        genre: String?,
        tag: String?,
        sort: String?,
        limit: Int?,
        offset: Int?
    ) async throws -> CatalogPage {
        CatalogPage(items: [])
    }
    func searchCatalog(query: String, limit: Int?) async throws -> [Work] { [] }
    func fetchWork(id: UUID) async throws -> WorkDetail { try result.get() }
    func playbackInfo(
        mediaFileID: UUID,
        containers: [String],
        videoCodecs: [String],
        audioCodecs: [String],
        maxBitrateBps: Int64?,
        profile: String?
    ) async throws -> PlaybackInfoResponse {
        throw APIError.notFound(nil)
    }
    func sendWebhook(instanceID: UUID, payload: Data) async throws {}
    func resolvedURL(forPath path: String) -> URL? {
        URL(string: path, relativeTo: baseURL)?.absoluteURL
    }
}

private actor PlaybackEventRecorder {
    struct Event: Sendable {
        let sessionID: UUID
        let kind: String
    }

    private(set) var events: [Event] = []
    private(set) var progressWrites: [UpdateWatchProgressRequest] = []

    func appendProgress(_ body: UpdateWatchProgressRequest) { progressWrites.append(body) }

    func append(sessionID: UUID, kind: String) {
        events.append(Event(sessionID: sessionID, kind: kind))
    }
}

private struct PlayerLifecycleAPIClient: PlayarrAPIClient {
    let mediaFileID: UUID
    let sessionID: UUID
    let recorder: PlaybackEventRecorder
    let baseURL = URL(string: "https://playarr.example")!

    func fetchHealth() async throws {}
    func fetchReadiness() async throws {}
    func fetchVersion() async throws -> VersionEnvelope {
        VersionEnvelope(serverVersion: "0.1.0", apiVersion: "v1")
    }
    func login(_ body: LoginRequest) async throws -> LoginResponse { throw APIError.unauthorized(nil) }
    func browseCatalog(kind: WorkKind?, genre: String?, tag: String?, sort: String?, limit: Int?, offset: Int?) async throws -> CatalogPage {
        CatalogPage(items: [])
    }
    func searchCatalog(query: String, limit: Int?) async throws -> [Work] { [] }
    func fetchWork(id: UUID) async throws -> WorkDetail { throw APIError.notFound(nil) }
    func playbackInfo(
        mediaFileID: UUID,
        containers: [String],
        videoCodecs: [String],
        audioCodecs: [String],
        maxBitrateBps: Int64?,
        profile: String?
    ) async throws -> PlaybackInfoResponse {
        XCTAssertEqual(mediaFileID, self.mediaFileID)
        return PlaybackInfoResponse(
            mode: .direct,
            url: "/api/v1/playback/file",
            durationMS: 120_000,
            sessionID: sessionID
        )
    }
    func playbackRequestHeaders() async throws -> [String: String] { ["Authorization": "Bearer test"] }
    func getWatchProgress(mediaFileID: UUID) async throws -> WatchProgress {
        WatchProgress(
            mediaFileID: mediaFileID,
            workID: UUID(),
            positionMS: 42_000,
            durationMS: 120_000,
            state: .partWatched
        )
    }
    func updateWatchProgress(mediaFileID: UUID, body: UpdateWatchProgressRequest) async throws -> WatchProgress {
        await recorder.appendProgress(body)
        return WatchProgress(mediaFileID: mediaFileID, workID: UUID(), positionMS: body.positionMS, durationMS: body.durationMS, state: .partWatched)
    }
    func recordPlaybackEvent(sessionID: UUID, event: PlaybackEventRequest) async throws {
        await recorder.append(sessionID: sessionID, kind: event.kind)
    }
    func sendWebhook(instanceID: UUID, payload: Data) async throws {}
    func resolvedURL(forPath path: String) -> URL? { URL(string: path, relativeTo: baseURL)?.absoluteURL }
}

@MainActor
private final class PlayerEngineSpy: PlayerEngine {
    var state: PlayerPlaybackState = .idle
    var currentTime: Double = 0
    var duration: Double
    var rate: Float = 1
    var isMuted = false
    var loadedItem: PlayableItem?
    var didPlay = false

    let avPlayer: AVPlayer? = AVPlayer()
    let stateSubject = PassthroughSubject<PlayerPlaybackState, Never>()
    var statePublisher: AnyPublisher<PlayerPlaybackState, Never> { stateSubject.eraseToAnyPublisher() }
    let timeSubject = CurrentValueSubject<Double, Never>(0)
    var currentTimePublisher: AnyPublisher<Double, Never> { timeSubject.eraseToAnyPublisher() }

    init(duration: Double) { self.duration = duration }
    func load(_ item: PlayableItem) async throws { loadedItem = item; state = .readyToPlay }
    func play() { didPlay = true; state = .playing }
    func pause() { state = .paused }
    func stop() { state = .idle }
    func seek(to seconds: Double) async { currentTime = seconds }
    func availableAudioTracks() async -> [PlayerTrack] { [] }
    func availableSubtitleTracks() async -> [PlayerTrack] { [] }
    func selectAudioTrack(id: String?) {}
    func selectSubtitleTrack(id: String?) {}
    func setPictureInPictureLayer(_ layer: AVPlayerLayer?) {}
    var isPictureInPicturePossible: Bool { false }
    var isPictureInPictureActive = false
    func startPictureInPicture() -> Bool { false }
    func stopPictureInPicture() {}
}
