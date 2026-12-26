import Foundation
import XCTest
@testable import PlayarrKit

final class LiveEventsTests: XCTestCase {
    func testSseParserHandlesChunkSplitsAndLineEndings() {
        var parser = SseParser()
        XCTAssertTrue(parser.feed("id: 4").isEmpty)
        XCTAssertTrue(parser.feed("2\r").isEmpty)
        let first = parser.feed("\nevent: change\r\ndata: {\"seq\":42,\"type\":\"watch\",")
        XCTAssertTrue(first.isEmpty)
        let second = parser.feed("\"entity\":\"work\",\"id\":\"w1\",\"changed\":[\"progress\"],\"at\":100}\r\r")
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second[0], SseFrame(
            id: "42",
            event: "change",
            data: "{\"seq\":42,\"type\":\"watch\",\"entity\":\"work\",\"id\":\"w1\",\"changed\":[\"progress\"],\"at\":100}"
        ))
    }

    func testSseParserJoinsMultiLineDataAndIgnoresComments() {
        var parser = SseParser()
        let frames = parser.feed(": heartbeat\n\nevent: notice\ndata: line-1\ndata: line-2\n\n")
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].event, "notice")
        XCTAssertEqual(frames[0].data, "line-1\nline-2")
        XCTAssertNil(frames[0].id)
    }

    func testSseParserIgnoresIdWithNulAndEmptyDataFrames() {
        var parser = SseParser()
        XCTAssertTrue(parser.feed("id: 9\0bad\nevent: change\n\n").isEmpty)
        let frames = parser.feed("id: 10\nevent: resync\ndata: {\"reason\":\"expired\",\"seq\":10}\n\n")
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].id, "10")
    }

    func testRawStreamBytesKeepTheBlankLineThatEndsAFrame() {
        for lineEnd in ["\n", "\r\n"] {
            let stream = ["id: 5", "event: change", "data: {\"title\":\"é\"}", "", ""].joined(separator: lineEnd)
            var splitter = LiveEventsChunkSplitter()
            var parser = SseParser()
            var frames: [SseFrame] = []
            for byte in Array(stream.utf8) {
                if let chunk = splitter.append(byte) { frames += parser.feed(chunk) }
            }
            XCTAssertEqual(frames, [SseFrame(id: "5", event: "change", data: "{\"title\":\"é\"}")])
            XCTAssertNil(splitter.flush())
        }
    }

    func testSplitterFlushesAnUnfinishedLine() {
        var splitter = LiveEventsChunkSplitter()
        for byte in Array("data".utf8) { XCTAssertNil(splitter.append(byte)) }
        XCTAssertEqual(splitter.flush(), "data")
        XCTAssertNil(splitter.flush())
    }

    func testDecodeReadyChangeResyncAndUnknown() {
        let ready = LiveEventDecoder.decode(SseFrame(
            id: "12",
            event: "ready",
            data: "{\"seq\":10,\"retention_ms\":600000,\"heartbeat_ms\":15000,\"max_age_ms\":300000,\"server_time_ms\":999}"
        ))
        XCTAssertEqual(ready, .ready(LiveReadyEvent(
            seq: 12,
            retentionMs: 600_000,
            heartbeatMs: 15_000,
            maxAgeMs: 300_000,
            serverTimeMs: 999
        )))

        let change = LiveEventDecoder.decode(SseFrame(
            id: "13",
            event: "change",
            data: "{\"seq\":13,\"type\":\"library\",\"entity\":\"work\",\"id\":\"work-1\",\"changed\":[\"files\"],\"at\":500}"
        ))
        XCTAssertEqual(change, .change(LiveChangeEvent(
            seq: 13,
            type: "library",
            entity: "work",
            id: "work-1",
            changed: ["files"],
            at: 500
        )))

        let resync = LiveEventDecoder.decode(SseFrame(
            id: "20",
            event: "resync",
            data: "{\"reason\":\"cursor_too_old\",\"seq\":20}"
        ))
        XCTAssertEqual(resync, .resync(LiveResyncEvent(seq: 20, reason: "cursor_too_old")))

        XCTAssertNil(LiveEventDecoder.decode(SseFrame(id: "21", event: "future_event", data: "{}")))
        XCTAssertNil(LiveEventDecoder.decode(SseFrame(id: "22", event: "change", data: "not-json")))
    }

    func testMapChangeToInvalidations() {
        XCTAssertEqual(
            mapChangeToInvalidations(LiveChangeEvent(seq: 1, type: "watch", entity: "work", id: "w-1", changed: ["progress"])),
            [LiveInvalidation(area: .progress, key: "w-1")]
        )
        XCTAssertEqual(
            mapChangeToInvalidations(LiveChangeEvent(seq: 2, type: "library", entity: "*", id: nil, changed: ["bulk"])),
            [LiveInvalidation(area: .catalog, key: nil)]
        )
        XCTAssertEqual(
            mapChangeToInvalidations(LiveChangeEvent(seq: 3, type: "account", entity: "server_group", id: "self", changed: ["members"])),
            [LiveInvalidation(area: .serverGroup, key: nil)]
        )
        XCTAssertEqual(
            mapChangeToInvalidations(LiveChangeEvent(seq: 4, type: "account", entity: "profile", id: "u-1", changed: ["policy"])),
            [
                LiveInvalidation(area: .account, key: nil),
                LiveInvalidation(area: .household, key: nil),
                LiveInvalidation(area: .catalog, key: nil)
            ]
        )
    }

    func testBackoffAndClassifier() {
        XCTAssertEqual(LiveBackoff.delayMs(attempt: 1, random: 0.0), 750)
        XCTAssertEqual(LiveBackoff.delayMs(attempt: 1, random: 1.0), 1_000)
        XCTAssertEqual(LiveBackoff.delayMs(attempt: 2, random: 1.0), 2_000)
        XCTAssertEqual(LiveBackoff.delayMs(attempt: 10, random: 1.0), 30_000)

        XCTAssertTrue(LiveEventsClassifier.isEventStream(statusCode: 200, contentType: "text/event-stream; charset=utf-8"))
        XCTAssertFalse(LiveEventsClassifier.isEventStream(statusCode: 200, contentType: "text/html"))
        XCTAssertFalse(LiveEventsClassifier.isEventStream(statusCode: 404, contentType: "text/event-stream"))

        XCTAssertTrue(LiveEventsClassifier.isTransientStatus(401))
        XCTAssertTrue(LiveEventsClassifier.isTransientStatus(503))
        XCTAssertFalse(LiveEventsClassifier.isTransientStatus(404))
    }

    func testBuildRequestSetsAuthAcceptAndLastEventID() {
        let baseURL = URL(string: "https://example.com/")!
        let request = buildLiveEventsRequest(baseURL: baseURL, accessToken: "tok-test", lastEventID: 77)
        XCTAssertEqual(request?.url?.path, "/api/v1/events")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-test")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Accept"), "text/event-stream")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Last-Event-ID"), "77")

        let noCursor = buildLiveEventsRequest(baseURL: baseURL, accessToken: nil, lastEventID: nil)
        XCTAssertNil(noCursor?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(noCursor?.value(forHTTPHeaderField: "Last-Event-ID"))
    }

    @MainActor
    func testCoordinatorDispatchesInvalidationsAndDetectsUnsupportedServer() async {
        let transport = MockLiveEventsTransport(responses: [
            LiveEventsStreamResponse(
                statusCode: 200,
                contentType: "text/event-stream",
                chunks: AsyncThrowingStream { continuation in
                    continuation.yield("id: 5\nevent: ready\ndata: {\"seq\":5,\"retention_ms\":600000}\n\n")
                    continuation.yield("id: 6\nevent: change\ndata: {\"seq\":6,\"type\":\"watchlist\",\"entity\":\"watchlist\",\"id\":\"title-1\",\"changed\":[\"added\"],\"at\":10}\n\n")
                    continuation.finish()
                }
            ),
            LiveEventsStreamResponse(
                statusCode: 200,
                contentType: "text/html",
                chunks: AsyncThrowingStream { $0.finish() }
            )
        ])

        var states: [LiveConnectionState] = []
        var received: [LiveInvalidation] = []
        let coordinator = LiveEventsCoordinator(
            transport: transport,
            pollIntervalMs: 60_000,
            clockMs: { 1_000 },
            random: { 0.0 },
            sleepMs: { _ in }
        )
        coordinator.onState { states.append($0) }
        coordinator.onInvalidation { received.append(contentsOf: $0) }

        coordinator.setActive(true)
        for _ in 0..<20 {
            if coordinator.state == .unsupported { break }
            await Task.yield()
        }

        XCTAssertEqual(received, [LiveInvalidation(area: .watchlist, key: "title-1")])
        XCTAssertEqual(coordinator.lastEventID, 6)
        XCTAssertEqual(coordinator.state, .unsupported)
        XCTAssertEqual(transport.openedLastEventIDs, [nil, 6])
        XCTAssertTrue(states.contains(.connected))
        coordinator.stop()
    }

    @MainActor
    func testResetReopensAnActiveStreamWithoutTheOldCursor() async {
        let transport = MockLiveEventsTransport(responses: [
            LiveEventsStreamResponse(
                statusCode: 200,
                contentType: "text/event-stream",
                chunks: AsyncThrowingStream { continuation in
                    // Left open, like the stream of the profile that is about to be replaced.
                    continuation.yield("id: 5\nevent: ready\ndata: {\"seq\":5,\"retention_ms\":600000}\n\n")
                }
            )
        ])
        let coordinator = LiveEventsCoordinator(transport: transport, pollIntervalMs: 60_000)
        coordinator.setActive(true)
        for _ in 0..<200 where coordinator.lastEventID != 5 { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(coordinator.lastEventID, 5)

        coordinator.setActive(true) // already active: keeps the old connection
        coordinator.reset()
        for _ in 0..<200 where coordinator.state != .unsupported { try? await Task.sleep(nanoseconds: 10_000_000) }

        XCTAssertEqual(transport.openedLastEventIDs, [nil, nil])
        XCTAssertNil(coordinator.lastEventID)
        coordinator.stop()
    }
}

private final class MockLiveEventsTransport: LiveEventsTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [LiveEventsStreamResponse]
    private(set) var openedLastEventIDs: [Int64?] = []

    init(responses: [LiveEventsStreamResponse]) {
        self.responses = responses
    }

    func open(lastEventID: Int64?) async throws -> LiveEventsStreamResponse {
        lock.lock()
        defer { lock.unlock() }
        openedLastEventIDs.append(lastEventID)
        if responses.isEmpty {
            return LiveEventsStreamResponse(
                statusCode: 404,
                contentType: "text/plain",
                chunks: AsyncThrowingStream { $0.finish() }
            )
        }
        return responses.removeFirst()
    }
}
