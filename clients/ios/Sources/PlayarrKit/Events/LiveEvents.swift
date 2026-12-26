import Foundation

/// One dispatched server-sent-events frame. `id` is the frame's own `id:` field when present.
public struct SseFrame: Sendable, Equatable {
    public let id: String?
    public let event: String
    public let data: String

    public init(id: String?, event: String, data: String) {
        self.id = id
        self.event = event
        self.data = data
    }
}

/// Incremental parser for the `text/event-stream` wire format.
/// Feed it arbitrary chunks (a frame, a line, or even a CR/LF pair may split across chunk
/// boundaries). Comment lines (heartbeats) and unknown fields are ignored; multi-line `data:`
/// lines are joined with `\n`; frames with no `data:` are not dispatched.
public struct SseParser: Sendable {
    private var lineBuffer = ""
    private var skipLeadingLF = false
    private var currentEvent = "message"
    private var currentID: String?
    private var dataLines: [String] = []

    public init() {}

    public mutating func feed(_ chunk: String) -> [SseFrame] {
        var frames: [SseFrame] = []
        for scalar in chunk.unicodeScalars {
            if skipLeadingLF {
                skipLeadingLF = false
                if scalar == "\n" { continue }
            }
            if scalar == "\n" || scalar == "\r" {
                if scalar == "\r" { skipLeadingLF = true }
                if let frame = endOfLine() {
                    frames.append(frame)
                }
            } else {
                lineBuffer.unicodeScalars.append(scalar)
            }
        }
        return frames
    }

    public mutating func reset() {
        lineBuffer.removeAll(keepingCapacity: false)
        skipLeadingLF = false
        currentEvent = "message"
        currentID = nil
        dataLines.removeAll(keepingCapacity: false)
    }

    private mutating func endOfLine() -> SseFrame? {
        let text = lineBuffer
        lineBuffer.removeAll(keepingCapacity: true)

        if text.isEmpty {
            let frame: SseFrame?
            if !dataLines.isEmpty {
                frame = SseFrame(
                    id: currentID,
                    event: currentEvent.isEmpty ? "message" : currentEvent,
                    data: dataLines.joined(separator: "\n")
                )
            } else {
                frame = nil
            }
            currentEvent = "message"
            currentID = nil
            dataLines.removeAll(keepingCapacity: true)
            return frame
        }

        if text.hasPrefix(":") {
            return nil
        }

        let field: String
        var value: String
        if let colonIndex = text.firstIndex(of: ":") {
            field = String(text[..<colonIndex])
            value = String(text[text.index(after: colonIndex)...])
            if value.hasPrefix(" ") {
                value.removeFirst()
            }
        } else {
            field = text
            value = ""
        }

        switch field {
        case "event":
            currentEvent = value
        case "id":
            if !value.unicodeScalars.contains("\0") {
                currentID = value
            }
        case "data":
            dataLines.append(value)
        default:
            break
        }
        return nil
    }
}

/// Default server event retention window when a `ready` frame omits `retention_ms` (10 minutes).
public let defaultLiveEventRetentionMs: Int64 = 10 * 60 * 1_000

/// Payload of a `ready` frame from `GET /api/v1/events`.
public struct LiveReadyEvent: Sendable, Equatable {
    public let seq: Int64
    public let retentionMs: Int64
    public let heartbeatMs: Int64
    public let maxAgeMs: Int64
    public let serverTimeMs: Int64

    public init(
        seq: Int64,
        retentionMs: Int64 = defaultLiveEventRetentionMs,
        heartbeatMs: Int64 = 15_000,
        maxAgeMs: Int64 = 300_000,
        serverTimeMs: Int64 = 0
    ) {
        self.seq = seq
        self.retentionMs = retentionMs
        self.heartbeatMs = heartbeatMs
        self.maxAgeMs = maxAgeMs
        self.serverTimeMs = serverTimeMs
    }
}

/// Payload of a `change` frame from `GET /api/v1/events`. Never carries an entity body.
public struct LiveChangeEvent: Sendable, Equatable {
    public let seq: Int64
    public let type: String
    public let entity: String
    public let id: String?
    public let changed: [String]
    public let at: Int64

    public init(
        seq: Int64,
        type: String,
        entity: String,
        id: String? = nil,
        changed: [String] = [],
        at: Int64 = 0
    ) {
        self.seq = seq
        self.type = type
        self.entity = entity
        self.id = id
        self.changed = changed
        self.at = at
    }
}

/// Payload of a `resync` frame: the resume cursor could not be honoured.
public struct LiveResyncEvent: Sendable, Equatable {
    public let seq: Int64
    public let reason: String?

    public init(seq: Int64, reason: String?) {
        self.seq = seq
        self.reason = reason
    }
}

/// A typed frame of `GET /api/v1/events` (`docs/architecture/live-events.md`).
public enum LiveEvent: Sendable, Equatable {
    case ready(LiveReadyEvent)
    case change(LiveChangeEvent)
    case resync(LiveResyncEvent)

    public var seq: Int64 {
        switch self {
        case .ready(let payload): return payload.seq
        case .change(let payload): return payload.seq
        case .resync(let payload): return payload.seq
        }
    }
}

private struct ReadyPayloadDTO: Decodable {
    let seq: Int64?
    let retentionMs: Int64?
    let heartbeatMs: Int64?
    let maxAgeMs: Int64?
    let serverTimeMs: Int64?

    enum CodingKeys: String, CodingKey {
        case seq
        case retentionMs = "retention_ms"
        case heartbeatMs = "heartbeat_ms"
        case maxAgeMs = "max_age_ms"
        case serverTimeMs = "server_time_ms"
    }
}

private struct ChangePayloadDTO: Decodable {
    let seq: Int64?
    let type: String
    let entity: String
    let id: String?
    let changed: [String]?
    let at: Int64?
}

private struct ResyncPayloadDTO: Decodable {
    let reason: String?
    let seq: Int64?
}

/// Pure decoder converting an `SseFrame` into a typed `LiveEvent`, returning `nil` for unknown
/// event names or malformed payloads so future server frames remain forward compatible.
public enum LiveEventDecoder {
    public nonisolated static func decode(_ frame: SseFrame) -> LiveEvent? {
        guard let data = frame.data.data(using: .utf8) else { return nil }
        let idSeq = frame.id.flatMap { Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let decoder = JSONDecoder()

        switch frame.event {
        case "ready":
            guard let dto = try? decoder.decode(ReadyPayloadDTO.self, from: data) else { return nil }
            return .ready(LiveReadyEvent(
                seq: idSeq ?? dto.seq ?? 0,
                retentionMs: dto.retentionMs ?? defaultLiveEventRetentionMs,
                heartbeatMs: dto.heartbeatMs ?? 15_000,
                maxAgeMs: dto.maxAgeMs ?? 300_000,
                serverTimeMs: dto.serverTimeMs ?? 0
            ))
        case "change":
            guard let dto = try? decoder.decode(ChangePayloadDTO.self, from: data) else { return nil }
            return .change(LiveChangeEvent(
                seq: idSeq ?? dto.seq ?? 0,
                type: dto.type,
                entity: dto.entity,
                id: dto.id,
                changed: dto.changed ?? [],
                at: dto.at ?? 0
            ))
        case "resync":
            guard let dto = try? decoder.decode(ResyncPayloadDTO.self, from: data) else { return nil }
            return .resync(LiveResyncEvent(
                seq: idSeq ?? dto.seq ?? 0,
                reason: dto.reason
            ))
        default:
            return nil
        }
    }
}

/// Consumer-facing invalidation areas mapped from server `change` frames.
public enum LiveArea: String, Sendable, CaseIterable, Hashable {
    case progress
    case catalog
    case calendar
    case playlists
    case watchlist
    case downloads
    case household
    case account
    case serverGroup
    case admin
}

/// One invalidation target. `key == nil` means the whole area is stale (bulk or resync).
public struct LiveInvalidation: Sendable, Equatable, Hashable {
    public let area: LiveArea
    public let key: String?

    public init(area: LiveArea, key: String? = nil) {
        self.area = area
        self.key = key
    }
}

/// Maps a server `change` frame into consumer invalidations (`docs/architecture/live-events.md`).
public nonisolated func mapChangeToInvalidations(_ event: LiveChangeEvent) -> [LiveInvalidation] {
    let isWildcard = event.entity == "*"
        || (event.id?.isEmpty ?? true)
        || event.changed.contains("bulk")
    let key: String? = isWildcard ? nil : event.id

    switch event.type {
    case "watch":
        return [LiveInvalidation(area: .progress, key: key)]
    case "library":
        return [LiveInvalidation(area: .catalog, key: key)]
    case "calendar":
        return [LiveInvalidation(area: .calendar, key: key)]
    case "playlist":
        return [LiveInvalidation(area: .playlists, key: key)]
    case "watchlist":
        return [LiveInvalidation(area: .watchlist, key: key)]
    case "download":
        return [LiveInvalidation(area: .downloads, key: key)]
    case "household":
        return [LiveInvalidation(area: .household, key: key)]
    case "account":
        if event.entity == "server_group" {
            return [LiveInvalidation(area: .serverGroup)]
        }
        return [
            LiveInvalidation(area: .account),
            LiveInvalidation(area: .household),
            LiveInvalidation(area: .catalog)
        ]
    case "admin":
        return [LiveInvalidation(area: .admin, key: key)]
    default:
        return []
    }
}

/// Where the live stream stands; drives fallback polling.
public enum LiveConnectionState: String, Sendable, Equatable {
    case idle
    case connecting
    case connected
    case reconnecting
    case unsupported
}

/// Reconnect backoff: 1 s, 2 s, 4 s ... capped at 30 s, with downward jitter so the cap is never exceeded.
public enum LiveBackoff {
    public static let minMs: Int64 = 1_000
    public static let maxMs: Int64 = 30_000
    public static let stableMs: Int64 = 60_000
    public static let phonePollIntervalMs: Int64 = 30_000
    public static let tvPollIntervalMs: Int64 = 60_000

    /// `attempt` is 1 for the first retry; `random` is in `[0, 1)`. Result is in `[0.75 * base, base]`.
    public nonisolated static func delayMs(attempt: Int, random: Double) -> Int64 {
        let exponent = min(max(attempt - 1, 0), 20)
        let base = min(maxMs, minMs << exponent)
        let clamped = min(max(random, 0.0), 1.0)
        return Int64(Double(base) * (0.75 + 0.25 * clamped))
    }
}

/// Status and content-type checks for `GET /api/v1/events`.
public enum LiveEventsClassifier {
    public nonisolated static func isEventStream(statusCode: Int, contentType: String?) -> Bool {
        guard statusCode == 200, let contentType else { return false }
        let mime = contentType.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return mime.caseInsensitiveCompare("text/event-stream") == .orderedSame
    }

    /// Transient server conditions keep retrying; anything else non-SSE means an older server.
    public nonisolated static func isTransientStatus(_ statusCode: Int) -> Bool {
        statusCode == 401 || statusCode == 403 || statusCode == 408 || statusCode == 425 || statusCode == 429 || statusCode >= 500
    }
}

/// Builds the authenticated `GET /api/v1/events` request.
public nonisolated func buildLiveEventsRequest(
    baseURL: URL,
    accessToken: String?,
    lastEventID: Int64?
) -> URLRequest? {
    guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
        return nil
    }
    var path = components.path
    if path.hasSuffix("/") { path.removeLast() }
    components.path = path + "/api/v1/events"
    guard let url = components.url else { return nil }

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
    request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
    if let token = accessToken, !token.isEmpty {
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let lastEventID, lastEventID > 0 {
        request.setValue(String(lastEventID), forHTTPHeaderField: "Last-Event-ID")
    }
    return request
}

/// Stream response returned by a `LiveEventsTransport`.
public struct LiveEventsStreamResponse: Sendable {
    public let statusCode: Int
    public let contentType: String?
    public let chunks: AsyncThrowingStream<String, Error>

    public init(
        statusCode: Int,
        contentType: String?,
        chunks: AsyncThrowingStream<String, Error>
    ) {
        self.statusCode = statusCode
        self.contentType = contentType
        self.chunks = chunks
    }
}

/// Transport abstraction so unit tests can drive `LiveEventsCoordinator` without a network socket.
public protocol LiveEventsTransport: Sendable {
    func open(lastEventID: Int64?) async throws -> LiveEventsStreamResponse
}

/// Turns raw stream bytes into text chunks that end at a line break, blank lines included: a blank line is what
/// dispatches an SSE frame, and `AsyncLineSequence` (`bytes.lines`) drops it.
struct LiveEventsChunkSplitter: Sendable {
    private var buffer: [UInt8] = []

    /// Returns the buffered text once `byte` ends a line, else `nil`.
    mutating func append(_ byte: UInt8) -> String? {
        buffer.append(byte)
        guard byte == 0x0A || byte == 0x0D else { return nil }
        return flush()
    }

    /// Returns whatever is still buffered (the stream closed in the middle of a line).
    mutating func flush() -> String? {
        guard !buffer.isEmpty else { return nil }
        defer { buffer.removeAll(keepingCapacity: true) }
        return String(decoding: buffer, as: UTF8.self)
    }
}

/// Production `URLSession` transport backed by `AccessTokenProviding`.
public struct URLSessionLiveEventsTransport: LiveEventsTransport {
    private let baseURL: URL
    private let tokenProvider: any AccessTokenProviding
    private let session: URLSession

    public init(
        baseURL: URL,
        tokenProvider: any AccessTokenProviding,
        configuration: URLSessionConfiguration = .default
    ) {
        self.baseURL = baseURL
        self.tokenProvider = tokenProvider
        let config = (configuration.copy() as? URLSessionConfiguration) ?? .default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 360
        self.session = URLSession(configuration: config)
    }

    public func open(lastEventID: Int64?) async throws -> LiveEventsStreamResponse {
        let sessionTokens = await tokenProvider.currentSession()
        let token = sessionTokens?.accessToken.exposeSecret()
        guard let request = buildLiveEventsRequest(
            baseURL: baseURL,
            accessToken: token,
            lastEventID: lastEventID
        ) else {
            throw APIError.invalidBaseURL
        }

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        guard LiveEventsClassifier.isEventStream(statusCode: http.statusCode, contentType: contentType) else {
            return LiveEventsStreamResponse(
                statusCode: http.statusCode,
                contentType: contentType,
                chunks: AsyncThrowingStream { $0.finish() }
            )
        }

        let stream = AsyncThrowingStream<String, Error> { continuation in
            let readerTask = Task {
                do {
                    var splitter = LiveEventsChunkSplitter()
                    for try await byte in bytes {
                        guard let chunk = splitter.append(byte) else { continue }
                        try Task.checkCancellation()
                        continuation.yield(chunk)
                    }
                    if let rest = splitter.flush() { continuation.yield(rest) }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                readerTask.cancel()
            }
        }
        return LiveEventsStreamResponse(
            statusCode: http.statusCode,
            contentType: contentType,
            chunks: stream
        )
    }
}

/// Manages one foreground/sign-in-scoped subscription to `GET /api/v1/events`,
/// emitting coalesced area invalidations and running fallback polling whenever the
/// stream is down or unsupported.
@MainActor
public final class LiveEventsCoordinator {
    public typealias StateHandler = @MainActor (LiveConnectionState) -> Void
    public typealias InvalidationHandler = @MainActor ([LiveInvalidation]) -> Void
    public typealias ResyncHandler = @MainActor () -> Void

    public private(set) var state: LiveConnectionState = .idle
    public private(set) var lastEventID: Int64?

    private var transport: any LiveEventsTransport
    private let pollIntervalMs: Int64
    private let clockMs: @Sendable () -> Int64
    private let random: @Sendable () -> Double
    private let sleepMs: @Sendable (Int64) async throws -> Void

    private var active = false
    private var retentionMs: Int64 = defaultLiveEventRetentionMs
    private var hiddenAtMs: Int64?
    private var streamTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var stateHandlers: [UUID: StateHandler] = [:]
    private var invalidationHandlers: [UUID: InvalidationHandler] = [:]
    private var resyncHandlers: [UUID: ResyncHandler] = [:]

    public init(
        transport: any LiveEventsTransport,
        pollIntervalMs: Int64 = LiveBackoff.phonePollIntervalMs,
        clockMs: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        random: @escaping @Sendable () -> Double = { Double.random(in: 0..<1) },
        sleepMs: @escaping @Sendable (Int64) async throws -> Void = { ms in
            try await Task.sleep(nanoseconds: UInt64(max(ms, 0)) * 1_000_000)
        }
    ) {
        self.transport = transport
        self.pollIntervalMs = pollIntervalMs
        self.clockMs = clockMs
        self.random = random
        self.sleepMs = sleepMs
    }

    @discardableResult
    public func onState(_ handler: @escaping StateHandler) -> UUID {
        let id = UUID()
        stateHandlers[id] = handler
        return id
    }

    @discardableResult
    public func onInvalidation(_ handler: @escaping InvalidationHandler) -> UUID {
        let id = UUID()
        invalidationHandlers[id] = handler
        return id
    }

    @discardableResult
    public func onResync(_ handler: @escaping ResyncHandler) -> UUID {
        let id = UUID()
        resyncHandlers[id] = handler
        return id
    }

    public func removeHandler(_ id: UUID) {
        stateHandlers[id] = nil
        invalidationHandlers[id] = nil
        resyncHandlers[id] = nil
    }

    public func updateTransport(_ newTransport: any LiveEventsTransport, resetCursor: Bool = true) {
        transport = newTransport
        if resetCursor {
            lastEventID = nil
            retentionMs = defaultLiveEventRetentionMs
            hiddenAtMs = nil
        }
        restartIfActive()
    }

    public func setActive(_ next: Bool) {
        guard next != active else { return }
        active = next
        if !next {
            stopTasks()
            hiddenAtMs = clockMs()
            setState(.idle)
            return
        }
        if let hiddenAtMs, clockMs() - hiddenAtMs > retentionMs {
            lastEventID = nil
            emitResync()
        }
        self.hiddenAtMs = nil
        startLoop()
    }

    public func reset() {
        stopTasks()
        lastEventID = nil
        retentionMs = defaultLiveEventRetentionMs
        hiddenAtMs = nil
        if active {
            startLoop()
        } else {
            setState(.idle)
        }
    }

    public func stop() {
        active = false
        stopTasks()
        setState(.idle)
    }

    private func restartIfActive() {
        stopTasks()
        if active {
            startLoop()
        } else {
            setState(.idle)
        }
    }

    private func stopTasks() {
        streamTask?.cancel()
        streamTask = nil
        pollTask?.cancel()
        pollTask = nil
    }

    private func setState(_ next: LiveConnectionState) {
        guard state != next else { return }
        state = next
        syncPolling()
        for handler in stateHandlers.values {
            handler(next)
        }
    }

    private func syncPolling() {
        let shouldPoll = active && state != .connected
        if shouldPoll && pollTask == nil {
            let interval = pollIntervalMs
            let sleep = sleepMs
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    do {
                        try await sleep(interval)
                    } catch {
                        return
                    }
                    guard !Task.isCancelled, let self, self.active, self.state != .connected else { return }
                    self.emitResync()
                }
            }
        } else if !shouldPoll, let existing = pollTask {
            existing.cancel()
            pollTask = nil
        }
    }

    private func emitInvalidations(_ items: [LiveInvalidation]) {
        guard !items.isEmpty else { return }
        for handler in invalidationHandlers.values {
            handler(items)
        }
    }

    private func emitResync() {
        for handler in resyncHandlers.values {
            handler()
        }
    }

    private func startLoop() {
        let currentTransport = transport
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            var attempt = 0
            var needsResyncOnReconnect = false

            while !Task.isCancelled {
                guard let self, self.active else { return }
                self.setState(.connecting)

                let response: LiveEventsStreamResponse
                do {
                    response = try await currentTransport.open(lastEventID: self.lastEventID)
                } catch is CancellationError {
                    return
                } catch {
                    attempt += 1
                    needsResyncOnReconnect = true
                    self.setState(.reconnecting)
                    do {
                        try await self.sleepMs(LiveBackoff.delayMs(attempt: attempt, random: self.random()))
                    } catch {
                        return
                    }
                    continue
                }

                if Task.isCancelled || !self.active { return }

                guard LiveEventsClassifier.isEventStream(
                    statusCode: response.statusCode,
                    contentType: response.contentType
                ) else {
                    if LiveEventsClassifier.isTransientStatus(response.statusCode) {
                        attempt += 1
                        needsResyncOnReconnect = true
                        self.setState(.reconnecting)
                        do {
                            try await self.sleepMs(LiveBackoff.delayMs(attempt: attempt, random: self.random()))
                        } catch {
                            return
                        }
                        continue
                    } else {
                        self.setState(.unsupported)
                        return
                    }
                }

                let startedAt = self.clockMs()
                var parser = SseParser()
                var failed = false
                self.setState(.connected)

                do {
                    for try await chunk in response.chunks {
                        if Task.isCancelled || !self.active { return }
                        for frame in parser.feed(chunk) {
                            guard let event = LiveEventDecoder.decode(frame) else { continue }
                            if event.seq > (self.lastEventID ?? -1) {
                                self.lastEventID = event.seq
                            }
                            switch event {
                            case .ready(let ready):
                                if ready.retentionMs > 0 {
                                    self.retentionMs = ready.retentionMs
                                }
                                if needsResyncOnReconnect {
                                    needsResyncOnReconnect = false
                                    self.emitResync()
                                }
                            case .change(let change):
                                self.emitInvalidations(mapChangeToInvalidations(change))
                            case .resync:
                                self.emitResync()
                            }
                        }
                    }
                } catch is CancellationError {
                    return
                } catch {
                    failed = true
                }

                if Task.isCancelled || !self.active { return }
                let upMs = self.clockMs() - startedAt
                if upMs >= LiveBackoff.stableMs {
                    attempt = 0
                }
                if !failed && upMs >= LiveBackoff.stableMs {
                    // Server's normal ~5-minute rotation close: reconnect immediately with Last-Event-ID.
                    continue
                }
                attempt += 1
                needsResyncOnReconnect = true
                self.setState(.reconnecting)
                do {
                    try await self.sleepMs(LiveBackoff.delayMs(attempt: attempt, random: self.random()))
                } catch {
                    return
                }
            }
        }
    }
}
