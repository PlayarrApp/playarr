import AVFoundation
import Combine
import Foundation
import PlayarrKit
import XCTest
@testable import PlayarrTV

@MainActor
final class TVPlayerProgressTests: XCTestCase {
    func testPlayResumesFromServerPosition() async throws {
        let (viewModel, engine, _, mediaFileID) = makePlayer()

        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")

        XCTAssertEqual(try XCTUnwrap(engine.loadedItem).startPositionSeconds, 42, accuracy: 0.001)
    }

    func testStartOverIgnoresServerPosition() async throws {
        let (viewModel, engine, _, mediaFileID) = makePlayer()
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")

        await viewModel.replay()

        XCTAssertEqual(try XCTUnwrap(engine.loadedItem).startPositionSeconds, 0, accuracy: 0.001)
    }

    func testStopAndFlushDeliversPositionBeforeReturning() async {
        let (viewModel, engine, recorder, mediaFileID) = makePlayer()
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")
        engine.timeSubject.send(55)
        try? await Task.sleep(for: .milliseconds(150))

        await viewModel.stopAndFlush()

        let writes = await recorder.progressWrites
        XCTAssertEqual(writes.last?.positionMS, 55_000)
        XCTAssertEqual(writes.last?.durationMS, 120_000)
        XCTAssertEqual(engine.state, .idle)
    }

    func testNeverWritesZeroWhenPlaybackNeverStarted() async {
        let (viewModel, _, recorder, mediaFileID) = makePlayer()
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")

        await viewModel.stopAndFlush()

        let writes = await recorder.progressWrites
        XCTAssertTrue(writes.isEmpty)
    }

    func testProgressWritePolicy() {
        XCTAssertFalse(TVPlayerViewModel.shouldWriteProgress(positionMS: 0, completed: false))
        XCTAssertTrue(TVPlayerViewModel.shouldWriteProgress(positionMS: 1, completed: false))
        XCTAssertTrue(TVPlayerViewModel.shouldWriteProgress(positionMS: 0, completed: true))
    }

    func testChangingAudioSendsTheServersSubtitleIDAndKeepsTheSubtitleOn() async {
        let (viewModel, engine, recorder, mediaFileID) = makePlayer(audioTracks: Self.audioTracks)
        engine.subtitleTracks = [PlayerTrack(id: "text-en", languageCode: "en", displayName: "English", isDefault: false)]
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")
        viewModel.selectSubtitle("text-en")

        viewModel.selectAudio("source-audio-2")
        for _ in 0..<1000 where engine.selectedSubtitleIDs.count < 2 { try? await Task.sleep(for: .milliseconds(10)) }

        let writes = await recorder.optionWrites
        XCTAssertEqual(writes, [MediaPlaybackPreference(
            qualityID: "original",
            audioTrackID: "source-audio-2",
            subtitleTrackID: "source-subtitle-3"
        )])
        XCTAssertEqual(engine.loadCount, 2)
        XCTAssertEqual(engine.selectedSubtitleIDs, ["text-en", "text-en"])
        XCTAssertEqual(viewModel.selectedSubtitleID, "text-en")
    }

    func testRejectedAudioChangeKeepsPlaybackAndTheOldTrack() async {
        let (viewModel, engine, _, mediaFileID) = makePlayer(audioTracks: Self.audioTracks, rejectsOptions: true)
        await viewModel.play(mediaFileID: mediaFileID, title: "Test Film")
        XCTAssertEqual(viewModel.selectedAudioID, "source-audio-1")

        viewModel.selectAudio("source-audio-2")
        XCTAssertEqual(viewModel.selectedAudioID, "source-audio-2")
        for _ in 0..<200 where viewModel.selectedAudioID != "source-audio-1" { try? await Task.sleep(for: .milliseconds(10)) }

        XCTAssertEqual(viewModel.selectedAudioID, "source-audio-1")
        XCTAssertEqual(engine.loadCount, 1)
    }

    func testResumePlanIsReadAgainAfterPlayback() async {
        let seriesID = UUID()
        let first = SeriesResumeTarget(episodeID: UUID())
        let next = SeriesResumeTarget(episodeID: UUID())
        let recorder = ProgressRecorder()
        await recorder.setPlans([SeriesResumePlan(target: first), SeriesResumePlan(target: next)])
        let work = Work(
            id: seriesID,
            kind: .series,
            title: "Sample Series 1",
            sortTitle: "Sample Series 1",
            addedAt: Date(timeIntervalSince1970: 1_700_000_000),
            monitored: true,
            availability: .available
        )
        let client = ProgressAPIClient(
            mediaFileID: UUID(),
            recorder: recorder,
            workDetail: WorkDetail(work: work, children: .series([]), mediaFileID: nil)
        )
        let viewModel = TVWorkDetailViewModel(workID: seriesID, apiClient: client)
        await viewModel.load()
        XCTAssertEqual(viewModel.resumePlan?.target?.episodeID, first.episodeID)

        await viewModel.refreshResumePlan()
        XCTAssertEqual(viewModel.resumePlan?.target?.episodeID, next.episodeID)
        XCTAssertEqual(viewModel.resumeTarget?.episodeID, next.episodeID)

        await viewModel.refreshResumePlan() // the read fails: the plan stays
        XCTAssertEqual(viewModel.resumePlan?.target?.episodeID, next.episodeID)
    }

    private static let audioTracks = [
        PlaybackAudioTrackOption(id: "source-audio-1", streamIndex: 1, label: "English", language: "en", isDefault: true),
        PlaybackAudioTrackOption(id: "source-audio-2", streamIndex: 2, label: "Japanese", language: "ja")
    ]

    private func makePlayer(
        audioTracks: [PlaybackAudioTrackOption] = [],
        rejectsOptions: Bool = false
    ) -> (TVPlayerViewModel, TVEngineSpy, ProgressRecorder, UUID) {
        let mediaFileID = UUID()
        let recorder = ProgressRecorder()
        let client = ProgressAPIClient(
            mediaFileID: mediaFileID,
            recorder: recorder,
            audioTracks: audioTracks,
            rejectsOptions: rejectsOptions
        )
        let engine = TVEngineSpy(duration: 120)
        return (TVPlayerViewModel(apiClient: client, engine: engine), engine, recorder, mediaFileID)
    }
}

private actor ProgressRecorder {
    private(set) var progressWrites: [UpdateWatchProgressRequest] = []
    private(set) var optionWrites: [MediaPlaybackPreference] = []
    private var plans: [SeriesResumePlan] = []
    func append(_ body: UpdateWatchProgressRequest) { progressWrites.append(body) }
    func append(_ body: MediaPlaybackPreference) { optionWrites.append(body) }
    func setPlans(_ plans: [SeriesResumePlan]) { self.plans = plans }
    func nextPlan() throws -> SeriesResumePlan {
        guard !plans.isEmpty else { throw APIError.notFound(nil) }
        return plans.removeFirst()
    }
}

private struct ProgressAPIClient: PlayarrAPIClient {
    let mediaFileID: UUID
    let recorder: ProgressRecorder
    var workDetail: WorkDetail?
    var audioTracks: [PlaybackAudioTrackOption] = []
    var rejectsOptions = false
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
    func fetchWork(id: UUID) async throws -> WorkDetail {
        guard let workDetail else { throw APIError.notFound(nil) }
        return workDetail
    }
    func fetchSeriesResumePlan(seriesID: UUID) async throws -> SeriesResumePlan { try await recorder.nextPlan() }
    func updateMediaPlaybackOptions(mediaFileID: UUID, body: MediaPlaybackPreference) async throws -> MediaPlaybackOptions {
        if rejectsOptions { throw APIError.http(status: 400, body: nil, rawBody: nil) }
        await recorder.append(body)
        return try JSONDecoder().decode(
            MediaPlaybackOptions.self,
            from: Data(#"{"audio_tracks":[],"preferences":{"quality_id":"original"},"quality_options":[],"subtitle_tracks":[]}"#.utf8)
        )
    }
    func playbackInfo(
        mediaFileID: UUID,
        containers: [String],
        videoCodecs: [String],
        audioCodecs: [String],
        maxBitrateBps: Int64?,
        profile: String?
    ) async throws -> PlaybackInfoResponse {
        PlaybackInfoResponse(
            mode: .direct,
            url: "/api/v1/playback/file",
            audioTracks: audioTracks,
            durationMS: 120_000,
            selectedSubtitleTrackID: "source-subtitle-3",
            sessionID: nil
        )
    }
    func getWatchProgress(mediaFileID: UUID) async throws -> WatchProgress {
        WatchProgress(mediaFileID: mediaFileID, workID: UUID(), positionMS: 42_000, durationMS: 120_000, state: .partWatched)
    }
    func updateWatchProgress(mediaFileID: UUID, body: UpdateWatchProgressRequest) async throws -> WatchProgress {
        await recorder.append(body)
        return WatchProgress(mediaFileID: mediaFileID, workID: UUID(), positionMS: body.positionMS, durationMS: body.durationMS, state: .partWatched)
    }
    func sendWebhook(instanceID: UUID, payload: Data) async throws {}
    func resolvedURL(forPath path: String) -> URL? { URL(string: path, relativeTo: baseURL)?.absoluteURL }
}

@MainActor
private final class TVEngineSpy: PlayerEngine {
    var state: PlayerPlaybackState = .idle
    var currentTime: Double = 0
    var duration: Double
    var rate: Float = 1
    var isMuted = false
    var loadedItem: PlayableItem?
    var loadCount = 0
    var subtitleTracks: [PlayerTrack] = []
    var selectedSubtitleIDs: [String?] = []

    let avPlayer: AVPlayer? = AVPlayer()
    let timeSubject = CurrentValueSubject<Double, Never>(0)
    var statePublisher: AnyPublisher<PlayerPlaybackState, Never> { Empty().eraseToAnyPublisher() }
    var currentTimePublisher: AnyPublisher<Double, Never> { timeSubject.eraseToAnyPublisher() }

    init(duration: Double) { self.duration = duration }
    func load(_ item: PlayableItem) async throws { loadedItem = item; loadCount += 1; state = .readyToPlay }
    func play() { state = .playing }
    func pause() { state = .paused }
    func stop() { state = .idle }
    func seek(to seconds: Double) async { currentTime = seconds }
    func availableAudioTracks() async -> [PlayerTrack] { [] }
    func availableSubtitleTracks() async -> [PlayerTrack] { subtitleTracks }
    func selectAudioTrack(id: String?) {}
    func selectSubtitleTrack(id: String?) { selectedSubtitleIDs.append(id) }
    func setPictureInPictureLayer(_ layer: AVPlayerLayer?) {}
}
