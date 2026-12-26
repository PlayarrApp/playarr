@testable import PlayarrApp
import PlayarrKit
import XCTest

final class QRLoginViewModelTests: XCTestCase {
    private static func makeCode(
        deviceCode: String = "ABCD2345.secret",
        userCode: String = "ABCD-2345",
        verificationUri: String = "https://playarr.app/link",
        expiresIn: Int64 = 300,
        interval: Int64 = 2
    ) -> DeviceCodeResponse {
        DeviceCodeResponse(
            deviceCode: deviceCode,
            userCode: userCode,
            verificationUri: verificationUri,
            verificationUriComplete: "\(verificationUri)?user_code=\(userCode)",
            expiresIn: expiresIn,
            interval: interval
        )
    }

    private static func makeClaim(
        userCode: String = "ABCD-2345",
        serverURL: String = "https://media.example.test:8484",
        serverDeviceCode: String = "server-device-code-at-least-16",
        serverURLs: [String] = ["https://media.example.test:8484", "http://192.168.1.20:8484"]
    ) -> HostedLinkClaim {
        HostedLinkClaim(
            userCode: userCode,
            serverURL: serverURL,
            serverDeviceCode: serverDeviceCode,
            serverURLs: serverURLs
        )
    }

    private static func makeToken() -> TokenResponse {
        TokenResponse(
            accessToken: "access-token-value",
            tokenType: "Bearer",
            expiresIn: 3600,
            refreshToken: "refresh-token-value"
        )
    }

    private actor Counter {
        private var value = 0
        func next() -> Int {
            value += 1
            return value
        }
        func current() -> Int { value }
    }

    private actor Recorder<Value: Sendable> {
        private var items: [Value] = []
        func append(_ value: Value) { items.append(value) }
        func snapshot() -> [Value] { items }
    }

    private actor Signal {
        private var released = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            if released { return }
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }

        func release() {
            released = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending {
                waiter.resume()
            }
        }
    }

    @MainActor
    private func waitUntil(
        timeout: TimeInterval = 2.0,
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    func testBackoffDoublesUpToCapAndResets() {
        var backoff = QRLoginViewModel.Backoff()
        XCTAssertEqual(backoff.next(), 2)
        XCTAssertEqual(backoff.next(), 4)
        XCTAssertEqual(backoff.next(), 8)
        XCTAssertEqual(backoff.next(), 16)
        XCTAssertEqual(backoff.next(), 30)
        XCTAssertEqual(backoff.next(), 30)

        backoff.reset()
        XCTAssertEqual(backoff.next(), 2)
    }

    func testDisplayHelpersFormatCountdownAndCapLifetime() {
        let longCode = Self.makeCode(expiresIn: 900)
        XCTAssertEqual(QRLoginViewModel.displayedLifetimeSeconds(for: longCode), 300)

        let shortCode = Self.makeCode(expiresIn: 0)
        XCTAssertEqual(QRLoginViewModel.displayedLifetimeSeconds(for: shortCode), 1)

        XCTAssertEqual(QRLoginViewModel.formatCountdown(300), "5:00")
        XCTAssertEqual(QRLoginViewModel.formatCountdown(65), "1:05")
        XCTAssertEqual(QRLoginViewModel.formatCountdown(0), "0:00")
        XCTAssertEqual(QRLoginViewModel.formatCountdown(-5), "0:00")

        XCTAssertEqual(
            QRLoginViewModel.displayedVerificationURI(for: "https://playarr.app/link"),
            "https://playarr.app/link"
        )
        XCTAssertEqual(
            QRLoginViewModel.displayedVerificationURI(for: ""),
            "https://playarr.app/link"
        )
    }

    @MainActor
    func testStartTransitionsThroughAwaitingApprovalAndStoresSession() async {
        let expectedCode = Self.makeCode()
        let expectedClaim = Self.makeClaim()
        let expectedToken = Self.makeToken()
        let storedURL = Recorder<URL>()
        let storedToken = Recorder<String>()
        let claimGate = Signal()

        let viewModel = QRLoginViewModel(
            requestCode: { expectedCode },
            pollClaim: { code, grace in
                XCTAssertEqual(code.deviceCode, expectedCode.deviceCode)
                XCTAssertEqual(grace, QRLoginViewModel.claimRedemptionGrace)
                await claimGate.wait()
                return expectedClaim
            },
            exchangeClaimForToken: { serverURL, deviceCode, _ in
                XCTAssertEqual(serverURL.absoluteString, "https://media.example.test:8484")
                XCTAssertEqual(deviceCode, expectedClaim.serverDeviceCode)
                return expectedToken
            },
            storeSession: { serverURL, serverURLs, token in
                await storedURL.append(serverURL)
                await storedToken.append(token.accessToken)
                XCTAssertTrue(serverURLs.contains("https://media.example.test:8484"))
            },
            sleep: { _ in }
        )

        XCTAssertEqual(viewModel.mode, .password)
        XCTAssertEqual(viewModel.state, .idle)

        viewModel.showQRLogin()
        XCTAssertEqual(viewModel.mode, .qr)

        let reachedApproval = await waitUntil {
            viewModel.state == .awaitingApproval(expectedCode)
        }
        XCTAssertTrue(reachedApproval)

        await claimGate.release()

        let signedIn = await waitUntil {
            viewModel.state == .signedIn(serverURL: URL(string: "https://media.example.test:8484")!)
        }
        XCTAssertTrue(signedIn)

        let urls = await storedURL.snapshot()
        let tokens = await storedToken.snapshot()
        XCTAssertEqual(urls, [URL(string: "https://media.example.test:8484")!])
        XCTAssertEqual(tokens, ["access-token-value"])
    }

    @MainActor
    func testPendingTransientPollFailuresBackoffThenSucceed() async {
        let code = Self.makeCode()
        let claim = Self.makeClaim()
        let token = Self.makeToken()
        let pollAttempts = Counter()
        let sleepDelays = Recorder<TimeInterval>()

        let viewModel = QRLoginViewModel(
            requestCode: { code },
            pollClaim: { _, _ in
                let attempt = await pollAttempts.next()
                switch attempt {
                case 1:
                    throw HostedDeviceLinkError.transportMessage("network timeout")
                case 2:
                    throw HostedDeviceLinkError.http(status: 503)
                default:
                    return claim
                }
            },
            exchangeClaimForToken: { _, _, _ in token },
            storeSession: { _, _, _ in },
            sleep: { delay in
                await sleepDelays.append(delay)
            }
        )

        viewModel.showQRLogin()

        let signedIn = await waitUntil {
            if case .signedIn = viewModel.state { return true }
            return false
        }
        XCTAssertTrue(signedIn)

        let delays = await sleepDelays.snapshot()
        XCTAssertEqual(delays, [2, 4])
        let attempts = await pollAttempts.current()
        XCTAssertEqual(attempts, 3)
    }

    @MainActor
    func testExpiredHostedCodeSilentlyRenewsToFreshCode() async {
        let firstCode = Self.makeCode(deviceCode: "first.secret", userCode: "AAAA-1111")
        let secondCode = Self.makeCode(deviceCode: "second.secret", userCode: "BBBB-2222")
        let requestCount = Counter()
        let pollCount = Counter()
        let secondGate = Signal()

        let viewModel = QRLoginViewModel(
            requestCode: {
                let n = await requestCount.next()
                return n == 1 ? firstCode : secondCode
            },
            pollClaim: { code, _ in
                let n = await pollCount.next()
                if n == 1 {
                    XCTAssertEqual(code.deviceCode, firstCode.deviceCode)
                    throw HostedDeviceLinkError.expired
                }
                await secondGate.wait()
                return Self.makeClaim(userCode: secondCode.userCode)
            },
            exchangeClaimForToken: { _, _, _ in Self.makeToken() },
            storeSession: { _, _, _ in },
            sleep: { _ in }
        )

        viewModel.showQRLogin()

        let renewed = await waitUntil {
            viewModel.state == .awaitingApproval(secondCode)
        }
        XCTAssertTrue(renewed)

        let requests = await requestCount.current()
        XCTAssertEqual(requests, 2)

        await secondGate.release()

        let signedIn = await waitUntil {
            if case .signedIn = viewModel.state { return true }
            return false
        }
        XCTAssertTrue(signedIn)
    }

    @MainActor
    func testExpiredServerDeviceCodeRenewsHostedCode() async {
        let firstCode = Self.makeCode(deviceCode: "first.secret", userCode: "CCCC-3333")
        let secondCode = Self.makeCode(deviceCode: "second.secret", userCode: "DDDD-4444")
        let requestCount = Counter()
        let exchangeCount = Counter()

        let viewModel = QRLoginViewModel(
            requestCode: {
                let n = await requestCount.next()
                return n == 1 ? firstCode : secondCode
            },
            pollClaim: { code, _ in Self.makeClaim(userCode: code.userCode) },
            exchangeClaimForToken: { _, _, _ in
                let n = await exchangeCount.next()
                if n == 1 {
                    throw DeviceFlowError.authorizationExpired
                }
                return Self.makeToken()
            },
            storeSession: { _, _, _ in },
            sleep: { _ in }
        )

        viewModel.showQRLogin()

        let signedIn = await waitUntil {
            if case .signedIn = viewModel.state { return true }
            return false
        }
        XCTAssertTrue(signedIn)

        let requests = await requestCount.current()
        let exchanges = await exchangeCount.current()
        XCTAssertEqual(requests, 2)
        XCTAssertEqual(exchanges, 2)
    }

    @MainActor
    func testDeclinedApprovalIsTerminal() async {
        let viewModel = QRLoginViewModel(
            requestCode: { Self.makeCode() },
            pollClaim: { _, _ in Self.makeClaim() },
            exchangeClaimForToken: { _, _, _ in throw DeviceFlowError.accessDenied },
            storeSession: { _, _, _ in XCTFail("Session must not be stored when declined") },
            sleep: { _ in }
        )

        viewModel.showQRLogin()

        let declined = await waitUntil { viewModel.state == .declined }
        XCTAssertTrue(declined)
        XCTAssertFalse(viewModel.isPolling)
    }

    @MainActor
    func testNonTransientClaimErrorStopsInFailedState() async {
        let viewModel = QRLoginViewModel(
            requestCode: { Self.makeCode() },
            pollClaim: { _, _ in throw HostedDeviceLinkError.http(status: 400) },
            exchangeClaimForToken: { _, _, _ in Self.makeToken() },
            storeSession: { _, _, _ in XCTFail("Session must not be stored on failure") },
            sleep: { _ in }
        )

        viewModel.showQRLogin()

        let failed = await waitUntil {
            if case .failed(let message) = viewModel.state {
                return message.contains("400")
            }
            return false
        }
        XCTAssertTrue(failed)
        XCTAssertFalse(viewModel.isPolling)
    }

    @MainActor
    func testFallbackToPasswordLoginCancelsPollingAndResetsState() async {
        let code = Self.makeCode()
        let viewModel = QRLoginViewModel(
            requestCode: { code },
            pollClaim: { _, _ in
                try await Task.sleep(for: .seconds(60))
                return Self.makeClaim()
            },
            exchangeClaimForToken: { _, _, _ in Self.makeToken() },
            storeSession: { _, _, _ in XCTFail("Session must not be stored after fallback") },
            sleep: { _ in }
        )

        viewModel.showQRLogin()
        let reachedApproval = await waitUntil {
            viewModel.state == .awaitingApproval(code)
        }
        XCTAssertTrue(reachedApproval)
        XCTAssertTrue(viewModel.isPolling)

        viewModel.showPasswordLogin()
        XCTAssertEqual(viewModel.mode, .password)
        XCTAssertEqual(viewModel.state, .idle)
        XCTAssertFalse(viewModel.isPolling)
    }

    @MainActor
    func testRenewedPairingCanStillBeCancelled() async {
        let requestCount = Counter()
        let cancelledPolls = Recorder<String>()
        let viewModel = QRLoginViewModel(
            requestCode: {
                let n = await requestCount.next()
                return Self.makeCode(deviceCode: "code-\(n)")
            },
            pollClaim: { code, _ in
                do {
                    try await Task.sleep(for: .seconds(60))
                } catch {
                    await cancelledPolls.append(code.deviceCode)
                    throw error
                }
                return Self.makeClaim()
            },
            exchangeClaimForToken: { _, _, _ in Self.makeToken() },
            storeSession: { _, _, _ in XCTFail("Session must not be stored after cancellation") },
            sleep: { _ in }
        )

        viewModel.showQRLogin()
        let firstShown = await waitUntil { viewModel.state == .awaitingApproval(Self.makeCode(deviceCode: "code-1")) }
        XCTAssertTrue(firstShown)

        viewModel.renew()
        let secondShown = await waitUntil { viewModel.state == .awaitingApproval(Self.makeCode(deviceCode: "code-2")) }
        XCTAssertTrue(secondShown)
        // Let the replaced task unwind: it must not drop the handle of its successor.
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(viewModel.isPolling)

        viewModel.showPasswordLogin()
        try? await Task.sleep(for: .milliseconds(100))
        let cancelled = await cancelledPolls.snapshot()
        XCTAssertEqual(cancelled, ["code-1", "code-2"])
        XCTAssertEqual(viewModel.state, .idle)
    }

    @MainActor
    func testClaimAddressIsResolvedBeforeTheTokenExchange() async {
        let exchangedURLs = Recorder<URL>()
        let viewModel = QRLoginViewModel(
            requestCode: { Self.makeCode() },
            pollClaim: { _, _ in Self.makeClaim(serverURL: "https://media.example.test") },
            exchangeClaimForToken: { serverURL, _, _ in
                await exchangedURLs.append(serverURL)
                return Self.makeToken()
            },
            storeSession: { _, _, _ in },
            sleep: { _ in },
            resolveServerURL: { raw in
                await Task.yield() // the production resolver probes the port
                return URL(string: "\(raw):8484")!
            }
        )

        viewModel.showQRLogin()
        let signedIn = await waitUntil {
            viewModel.state == .signedIn(serverURL: URL(string: "https://media.example.test:8484")!)
        }
        XCTAssertTrue(signedIn)
        let urls = await exchangedURLs.snapshot()
        XCTAssertEqual(urls, [URL(string: "https://media.example.test:8484")!])
    }
}
