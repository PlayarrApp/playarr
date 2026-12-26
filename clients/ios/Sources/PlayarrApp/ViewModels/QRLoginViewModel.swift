import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Observation
import PlayarrKit
import UIKit

/// Renders a scannable monochrome QR code image locally via CoreImage.
enum QRLoginCodeRenderer {
    nonisolated static func image(for value: String, scale: CGFloat = 8) -> UIImage? {
        guard !value.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Self-renewing native QR / device-link sign-in coordinator for iOS.
///
/// Mirrors the web `DeviceLogin` flow and Android's `QrPairingFlow`:
/// - Requests a short-lived hosted code from `playarr.app` (`HostedDeviceLinkClient`).
/// - Displays the QR code, verification link, and pairing code while polling for a claim.
/// - Silently renews on expiry (`HostedDeviceLinkError.expired` or `DeviceFlowError.authorizationExpired`).
/// - Retries transient failures with exponential backoff (2 s doubling to 30 s, reset on success).
/// - Exchanges the claim's `serverDeviceCode` against the claimed server via `DeviceFlowClient`.
/// - Stores the resulting session via `AppEnvironment.completeDeviceLinkSignIn`.
@MainActor
@Observable
public final class QRLoginViewModel {
    public enum Mode: Equatable, Sendable {
        case password
        case qr
    }

    public enum State: Equatable, Sendable {
        case idle
        case requestingCode
        case awaitingApproval(DeviceCodeResponse)
        case renewing
        case authorizing(serverURL: URL)
        case signedIn(serverURL: URL)
        case declined
        case failed(String)

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle),
                 (.requestingCode, .requestingCode),
                 (.renewing, .renewing),
                 (.declined, .declined):
                return true
            case let (.awaitingApproval(l), .awaitingApproval(r)):
                return l.deviceCode == r.deviceCode
                    && l.userCode == r.userCode
                    && l.verificationUri == r.verificationUri
                    && l.verificationUriComplete == r.verificationUriComplete
                    && l.expiresIn == r.expiresIn
                    && l.interval == r.interval
            case let (.authorizing(l), .authorizing(r)):
                return l == r
            case let (.signedIn(l), .signedIn(r)):
                return l == r
            case let (.failed(l), .failed(r)):
                return l == r
            default:
                return false
            }
        }
    }

    public struct Backoff: Sendable {
        public static let initialDelay: TimeInterval = 2
        public static let maxDelay: TimeInterval = 30
        private static let maxShift = 5

        private var attempt = 0

        public init() {}

        public mutating func next() -> TimeInterval {
            let multiplier = Double(1 << min(attempt, Self.maxShift))
            attempt += 1
            return min(Self.initialDelay * multiplier, Self.maxDelay)
        }

        public mutating func reset() {
            attempt = 0
        }
    }

    /// Extra grace seconds after displayed code expiry so a last-second claim still lands.
    public nonisolated static let claimRedemptionGrace: TimeInterval = 30
    /// Caps the on-screen countdown to 5 minutes, matching web and Android.
    public nonisolated static let maxDisplayedLifetimeSeconds = 5 * 60

    public private(set) var mode: Mode = .password
    public private(set) var state: State = .idle

    public var isPolling: Bool { pairingTask != nil }

    @ObservationIgnored private let requestCode: @Sendable () async throws -> DeviceCodeResponse
    @ObservationIgnored private let pollClaim: @Sendable (DeviceCodeResponse, TimeInterval) async throws -> HostedLinkClaim
    @ObservationIgnored private let exchangeClaimForToken: @Sendable (URL, String, TimeInterval) async throws -> TokenResponse
    @ObservationIgnored private let storeSession: @MainActor (URL, [String], TokenResponse) async throws -> Void
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private let resolveServerURL: @Sendable (String) async throws -> URL
    @ObservationIgnored private var pairingTask: Task<Void, Never>?

    public init(
        environment: AppEnvironment,
        hostedLinkClient: HostedDeviceLinkClient = HostedDeviceLinkClient(
            configuration: HostedDeviceLinkConfiguration(clientPlatform: .ios)
        )
    ) {
        self.requestCode = {
            try await hostedLinkClient.requestCode()
        }
        self.pollClaim = { code, extraGrace in
            try await hostedLinkClient.pollUntilClaim(code, extraGrace: extraGrace)
        }
        self.exchangeClaimForToken = { serverURL, deviceCode, expiresIn in
            let client = DeviceFlowClient(
                configuration: DeviceFlowConfiguration(baseURL: serverURL, clientPlatform: .ios)
            )
            return try await client.pollForToken(
                deviceCode: deviceCode,
                interval: 1,
                expiresIn: expiresIn
            )
        }
        self.storeSession = { serverURL, serverURLs, token in
            try await environment.completeDeviceLinkSignIn(
                serverURL: serverURL,
                serverURLs: serverURLs,
                token: token
            )
        }
        self.sleep = { seconds in
            let milliseconds = Int(max(0, seconds) * 1000)
            try await Task.sleep(for: .milliseconds(milliseconds))
        }
        self.resolveServerURL = { raw in
            try await LoginServerURL.resolve(raw)
        }
    }

    init(
        requestCode: @escaping @Sendable () async throws -> DeviceCodeResponse,
        pollClaim: @escaping @Sendable (DeviceCodeResponse, TimeInterval) async throws -> HostedLinkClaim,
        exchangeClaimForToken: @escaping @Sendable (URL, String, TimeInterval) async throws -> TokenResponse,
        storeSession: @escaping @MainActor (URL, [String], TokenResponse) async throws -> Void,
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { seconds in
            let milliseconds = Int(max(0, seconds) * 1000)
            try await Task.sleep(for: .milliseconds(milliseconds))
        },
        resolveServerURL: @escaping @Sendable (String) async throws -> URL = { raw in
            try await LoginServerURL.resolve(raw)
        }
    ) {
        self.requestCode = requestCode
        self.pollClaim = pollClaim
        self.exchangeClaimForToken = exchangeClaimForToken
        self.storeSession = storeSession
        self.sleep = sleep
        self.resolveServerURL = resolveServerURL
    }

    public func showQRLogin() {
        mode = .qr
        start()
    }

    public func showPasswordLogin() {
        cancel()
        mode = .password
        state = .idle
    }

    public func start() {
        cancel()
        pairingTask = Task { [weak self] in
            guard let self else { return }
            await self.runPairingLoop(initialRenewal: false)
            self.finishPairingTask()
        }
    }

    public func renew() {
        cancel()
        pairingTask = Task { [weak self] in
            guard let self else { return }
            await self.runPairingLoop(initialRenewal: true)
            self.finishPairingTask()
        }
    }

    public func cancel() {
        pairingTask?.cancel()
        pairingTask = nil
    }

    public nonisolated static func displayedVerificationURI(for uri: String) -> String {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), url.host != nil else {
            return "https://playarr.app/link"
        }
        return trimmed
    }

    public nonisolated static func displayedLifetimeSeconds(for code: DeviceCodeResponse) -> Int {
        min(maxDisplayedLifetimeSeconds, max(1, Int(code.expiresIn)))
    }

    public nonisolated static func formatCountdown(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // MARK: - Pairing loop

    /// Clears the finished task's own handle. A cancelled task was replaced or dropped by `cancel()`,
    /// so `pairingTask` may already hold its successor and must be left alone.
    private func finishPairingTask() {
        guard !Task.isCancelled else { return }
        pairingTask = nil
    }

    /// Reports a failure, unless this pairing task was cancelled: its successor owns `state` then.
    private func fail(_ message: String) {
        guard !Task.isCancelled else { return }
        state = .failed(message)
    }

    private func runPairingLoop(initialRenewal: Bool) async {
        var backoff = Backoff()
        var isRenewal = initialRenewal

        while !Task.isCancelled {
            state = isRenewal ? .renewing : .requestingCode

            let code: DeviceCodeResponse
            do {
                code = try await requestCode()
            } catch is CancellationError {
                return
            } catch let error as URLError where error.code == .cancelled {
                return
            } catch let error as HostedDeviceLinkError where error == .expired {
                isRenewal = true
                continue
            } catch let error as HostedDeviceLinkError where Self.isTransient(error) {
                guard await waitBackoff(backoff.next()) else { return }
                continue
            } catch let error as HostedDeviceLinkError {
                fail(Self.message(for: error))
                return
            } catch {
                fail(error.localizedDescription)
                return
            }

            if Task.isCancelled { return }

            backoff.reset()
            state = .awaitingApproval(code)

            guard let claim = await awaitClaim(for: code, backoff: &backoff) else {
                if Task.isCancelled || isFailedState { return }
                isRenewal = true
                continue
            }

            if Task.isCancelled { return }

            let primaryURL: URL
            do {
                primaryURL = try await resolveServerURL(claim.serverURL)
            } catch {
                fail("Playarr returned an invalid server address.")
                return
            }

            if Task.isCancelled { return }

            state = .authorizing(serverURL: primaryURL)

            let remaining = max(TimeInterval(code.expiresIn) - 1, 30)
            guard let token = await redeemClaim(
                claim,
                primaryURL: primaryURL,
                expiresIn: remaining,
                backoff: &backoff
            ) else {
                if Task.isCancelled || state == .declined || isFailedState {
                    return
                }
                isRenewal = true
                continue
            }

            if Task.isCancelled { return }

            do {
                try await storeSession(primaryURL, [claim.serverURL] + claim.serverURLs, token)
                state = .signedIn(serverURL: primaryURL)
            } catch is CancellationError {
                return
            } catch {
                fail(error.localizedDescription)
            }
            return
        }
    }

    private var isFailedState: Bool {
        if case .failed = state { return true }
        return false
    }

    private func awaitClaim(
        for code: DeviceCodeResponse,
        backoff: inout Backoff
    ) async -> HostedLinkClaim? {
        while !Task.isCancelled {
            do {
                let claim = try await pollClaim(code, Self.claimRedemptionGrace)
                backoff.reset()
                return claim
            } catch is CancellationError {
                return nil
            } catch let error as URLError where error.code == .cancelled {
                return nil
            } catch let error as HostedDeviceLinkError where error == .expired {
                return nil
            } catch let error as HostedDeviceLinkError where Self.isTransient(error) {
                guard await waitBackoff(backoff.next()) else { return nil }
                continue
            } catch let error as HostedDeviceLinkError {
                fail(Self.message(for: error))
                return nil
            } catch {
                fail(error.localizedDescription)
                return nil
            }
        }
        return nil
    }

    private func redeemClaim(
        _ claim: HostedLinkClaim,
        primaryURL: URL,
        expiresIn: TimeInterval,
        backoff: inout Backoff
    ) async -> TokenResponse? {
        let deadline = Date().addingTimeInterval(expiresIn)
        while !Task.isCancelled {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                return nil
            }
            do {
                let token = try await exchangeClaimForToken(
                    primaryURL,
                    claim.serverDeviceCode,
                    remaining
                )
                backoff.reset()
                return token
            } catch is CancellationError {
                return nil
            } catch let error as URLError where error.code == .cancelled {
                return nil
            } catch let error as DeviceFlowError {
                switch error {
                case .authorizationExpired:
                    return nil
                case .accessDenied:
                    if !Task.isCancelled { state = .declined }
                    return nil
                case .transport:
                    guard await waitBackoff(backoff.next()) else { return nil }
                    continue
                case .http(let status, _) where status >= 500 || status == 429:
                    guard await waitBackoff(backoff.next()) else { return nil }
                    continue
                default:
                    fail(Self.message(for: error))
                    return nil
                }
            } catch {
                fail(error.localizedDescription)
                return nil
            }
        }
        return nil
    }

    private func waitBackoff(_ delay: TimeInterval) async -> Bool {
        do {
            try await sleep(delay)
            try Task.checkCancellation()
            return true
        } catch {
            return false
        }
    }

    private static func isTransient(_ error: HostedDeviceLinkError) -> Bool {
        switch error {
        case .transportMessage:
            return true
        case .http(let status):
            return status >= 500 || status == 429
        case .invalidBaseURL, .invalidResponse, .expired, .invalidClaim:
            return false
        }
    }

    private static func message(for error: HostedDeviceLinkError) -> String {
        switch error {
        case .expired:
            return "That Playarr link code expired. Try again."
        case .invalidClaim:
            return "Playarr returned an invalid link response."
        case .http(let status):
            return "Playarr linking is unavailable (HTTP \(status))."
        case .invalidBaseURL, .invalidResponse:
            return "Playarr linking is unavailable."
        case .transportMessage(let message):
            return message
        }
    }

    private static func message(for error: DeviceFlowError) -> String {
        switch error {
        case .authorizationExpired:
            return "The pairing code expired. Request a new code."
        case .accessDenied:
            return "The pairing request was declined."
        case .invalidBaseURL:
            return "The server address is invalid."
        case .invalidResponse:
            return "The server returned an invalid response."
        case .http(let status, _):
            return "The server returned an error (\(status))."
        case .oauth:
            return "The server could not complete device pairing."
        case .transport(let underlying), .decoding(let underlying):
            return underlying.localizedDescription
        }
    }
}
