import Foundation
import Observation
import PlayarrKit
#if canImport(UIKit)
import UIKit
#endif

protocol TVDeviceAuthorizing: Sendable {
    /// The server this authorizer talks to — lets the retry-across-known-
    /// addresses loop in `startPairing()` (§6.4/§8 Phase 5) tell which
    /// remembered address a given authorizer actually succeeded against.
    var baseURL: URL { get }
    func requestDeviceCode() async throws -> DeviceCodeResponse
    func pollForToken(
        deviceCode: String,
        interval: TimeInterval,
        expiresIn: TimeInterval
    ) async throws -> TokenResponse
}

extension DeviceFlowClient: TVDeviceAuthorizing {}

enum TVPairingState {
    case signedOut
    case requestingCode
    case awaitingApproval(DeviceCodeResponse)
    case signedIn
    case failed(String)
}

enum TVServerAddress {
    static func normalisedURL(
        from input: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory()
    ) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let relayed = RelayServerAddress.publicIPv4RelayString(trimmed, portMemory: portMemory)
        let candidate = relayed.contains("://") ? relayed : "http://\(relayed)"
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.host != nil,
              let url = components.url else {
            return nil
        }
        return url
    }

    static func resolveURL(
        from input: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory(),
        probe: ((String) async -> Bool)? = nil
    ) async -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let resolved = await RelayServerAddress.resolve(trimmed, portMemory: portMemory, probe: probe)
        return normalisedURL(from: resolved, portMemory: portMemory)
    }
}

@MainActor
@Observable
final class TVAppEnvironment {
    static let serverURLKey = "com.playarr.playarr.tvos.serverURL"
    static let deviceIDKey = "com.playarr.playarr.tvos.deviceID"
    /// Placeholder base URL only until a real server arrives via hosted link
    /// claim or Settings. Never the product default for first launch — the
    /// linking device supplies the API host (QR / playarr.app claim).
    static let bootstrapPlaceholderURL = HostedDeviceLinkConfiguration.playarrAppOrigin

    private(set) var apiClient: PlayarrAPIClient
    let liveEvents: LiveEventsCoordinator
    /// Monotonic counter bumped whenever the server pushes a change or resync (views observe to refresh in place).
    private(set) var liveEventsRevision: Int = 0
    /// Most recent invalidations delivered by `/api/v1/events`.
    private(set) var lastLiveInvalidations: [LiveInvalidation] = []
    private(set) var liveEventsState: LiveConnectionState = .idle
    /// Library kinds the profile can browse; `nil` until loaded. A failed read (for example a
    /// household block) leaves the set empty, which hides the Series, Movies and Music tabs as on the web.
    private(set) var catalogKinds: Set<WorkKind>?
    /// Set while the household blocks the profile (outside its schedule, or the budget is spent).
    private(set) var householdBlocked = false
    /// Full household status snapshot (`GET /api/v1/household/status`) for blocked copy and remaining-time badge.
    private(set) var householdStatus: HouseholdStatusSnapshot?
    /// Derived household block state (`nil` when the profile may watch now).
    var householdBlock: HouseholdBlockState? { HouseholdBlockState(status: householdStatus) }
    /// Whole minutes remaining in the last hour of a budget or schedule window, else `nil`.
    var householdRemainingMinutes: Int? { HouseholdFormat.remainingMinutes(status: householdStatus, now: Date()) }
    /// True while a guardian approval request is sending/sent/failed on the blocked screen.
    private(set) var householdRequestState: HouseholdRequestState = .idle

    enum HouseholdRequestState: Equatable, Sendable {
        case idle
        case sending
        case sent
        case failed
    }
    /// The signed-in user's id (access token subject); picks the profile avatar like the web does.
    private(set) var currentUserID = ""
    /// The server-backed avatar of the signed-in user: a preset id or a custom JPEG; `nil` when none is set.
    private(set) var currentAvatar: ProfileAvatarPreference?
    /// The decoded custom photo, when `currentAvatar` is a usable custom JPEG.
    private(set) var currentAvatarImage: UIImage?
    /// The server-backed preset id, when the avatar is a preset.
    var currentAvatarPreset: String? {
        guard let currentAvatar, currentAvatar.kind == .preset else { return nil }
        return currentAvatar.value
    }
    /// The signed-in profile's display name (shared PlayarrKit rule: never the typed username).
    private(set) var profileName: String?
    private(set) var pairingState: TVPairingState = .signedOut
    private(set) var serverURL: URL
    /// True when the operator (or a prior successful link) configured a
    /// Playarr Server API base. False on first launch → hosted device link.
    private(set) var hasConfiguredServer: Bool

    var serverAddress: String

    private let defaults: UserDefaults
    private let deviceID: UUID
    private var deviceAuthorizer: any TVDeviceAuthorizing
    private let hostedLinkClient: HostedDeviceLinkClient
    /// Session store plugged into `APIClient` so catalog/playback calls send
    /// `Authorization: Bearer …` after pairing.
    private var tokenStore: KeychainTokenStore
    /// The remembered *group* of server addresses for this Apple TV —
    /// `docs/architecture/peer-groups.md` §6.4/§7.1, §8 Phase 5. Mirrors
    /// `AppEnvironment.serverGroupStore` on the iOS target exactly (same
    /// `PlayarrKit` type, since `PlayarrTV.xcodeproj` links that package
    /// product directly) -- one address book for this install, independent
    /// of `serverURL` (the address currently in use).
    private let serverGroupStore: UserDefaultsKnownServerGroupStore
    private var sceneIsActive = true

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.serverGroupStore = UserDefaultsKnownServerGroupStore(defaults: defaults)
        self.hostedLinkClient = HostedDeviceLinkClient(
            configuration: HostedDeviceLinkConfiguration(clientPlatform: .ios)
        )

        let args = ProcessInfo.processInfo.arguments
        let launchURL: URL? = {
            guard let idx = args.firstIndex(of: "-PlayarrServerURL"),
                  args.indices.contains(idx + 1) else { return nil }
            return TVServerAddress.normalisedURL(from: args[idx + 1])
        }()
        let storedURL = defaults.string(forKey: Self.serverURLKey).flatMap(URL.init(string:))
        let resolvedURL = launchURL ?? storedURL
        let effectiveURL = resolvedURL ?? Self.bootstrapPlaceholderURL
        hasConfiguredServer = resolvedURL != nil
        serverURL = effectiveURL
        serverAddress = resolvedURL?.absoluteString ?? ""

        let resolvedDeviceID: UUID
        if let storedID = defaults.string(forKey: Self.deviceIDKey).flatMap(UUID.init(uuidString:)) {
            resolvedDeviceID = storedID
        } else {
            let generatedID = UUID()
            resolvedDeviceID = generatedID
            defaults.set(generatedID.uuidString, forKey: Self.deviceIDKey)
        }
        deviceID = resolvedDeviceID

        let store = Self.makeTokenStore(defaults: defaults, serverURL: effectiveURL)
        tokenStore = store
        let eventsCoordinator = LiveEventsCoordinator(
            transport: URLSessionLiveEventsTransport(baseURL: effectiveURL, tokenProvider: store),
            pollIntervalMs: LiveBackoff.tvPollIntervalMs
        )
        liveEvents = eventsCoordinator

        let configuration = Self.apiConfiguration(serverURL: effectiveURL, deviceID: resolvedDeviceID)
        // Optional parity bootstrap: `-PlayarrAccessToken <jwt>` forces signed-in
        // so visual captures hit the production shell with a real catalogue.
        #if DEBUG
        let launchToken: String? = {
            guard let idx = args.firstIndex(of: "-PlayarrAccessToken"),
                  args.indices.contains(idx + 1) else { return nil }
            return args[idx + 1]
        }()
        // `-PlayarrRefreshToken` is the refresh token issued with that access token (the wall passes the pair
        // from one real sign-in); without it the access token is used as given and never refreshed, as the fixture-server
        // parity runs need. Debug builds only: a release build never honours injected tokens.
        let launchRefresh: String? = args.firstIndex(of: "-PlayarrRefreshToken")
            .flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        if let launchToken {
            currentUserID = Self.subject(ofJWT: launchToken) ?? ""
            pairingState = .signedIn
            apiClient = APIClient(
                configuration: configuration,
                tokenProvider: InjectedSessionProvider(accessToken: launchToken, refreshToken: launchRefresh),
                serverGroupStore: serverGroupStore
            )
        } else {
            apiClient = APIClient(configuration: configuration, tokenProvider: store, serverGroupStore: serverGroupStore)
        }
        #else
        let launchToken: String? = nil
        apiClient = APIClient(configuration: configuration, tokenProvider: store, serverGroupStore: serverGroupStore)
        #endif
        deviceAuthorizer = DeviceFlowClient(
            configuration: DeviceFlowConfiguration(
                baseURL: effectiveURL,
                // The current server contract has no separate tvOS case;
                // Apple platforms share the `ios` compatibility/policy row.
                clientPlatform: .ios
            )
        )

        // Restore prior device-link session so relaunch stays signed in.
        // (After every stored property is initialised.)
        // Start with the last signed-in profile name, so an offline start still shows one
        // (the live profile list replaces it as soon as it loads).
        profileName = defaults.string(forKey: Self.lastProfileNameKey)

        // The saved session is read synchronously first: the async restore below can lose the race
        // against the pairing gate, which starts a code request as soon as it appears and so leaves
        // the signed-out state the restore needs.
        // An expired access token is normal (it lasts 15 minutes): the API client refreshes it with the saved
        // refresh token on the first request, so the app stays signed in like the web. Only a refresh the server
        // rejects (the store is then cleared) signs the device out.
        if launchToken == nil, hasConfiguredServer {
            if let saved = store.initialSession {
                currentUserID = Self.subject(ofJWT: saved.accessToken.exposeSecret()) ?? ""
                pairingState = .signedIn
                if saved.expiresAt <= Date().addingTimeInterval(30) {
                    Task { await self.verifyRestoredSession() }
                }
            }
        }
        eventsCoordinator.onState { [weak self] next in
            self?.liveEventsState = next
        }
        eventsCoordinator.onInvalidation { [weak self] items in
            guard let self else { return }
            self.lastLiveInvalidations = items
            self.liveEventsRevision &+= 1
        }
        eventsCoordinator.onResync { [weak self] in
            guard let self else { return }
            self.lastLiveInvalidations = LiveArea.allCases.map { LiveInvalidation(area: $0, key: nil) }
            self.liveEventsRevision &+= 1
        }
        syncLiveEvents()
    }

    /// Reads the browsable kinds and the household state for the shell (nav tabs, blocked screen).
    static func subject(ofJWT token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["sub"] as? String
    }

    #if DEBUG
    nonisolated static func expiry(ofJWT token: String) -> Date? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = object["exp"] as? Double else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
    #endif

    private func applyAvatar(_ preference: ProfileAvatarPreference?) {
        currentAvatar = preference
        if case .custom(let dataURL) = TVProfileAvatarSource.resolve(preference: preference, userID: currentUserID) {
            currentAvatarImage = TVProfileAvatarSource.image(fromDataURL: dataURL)
        } else {
            currentAvatarImage = nil
        }
    }

    func refreshShellState() async {
        if currentUserID.isEmpty, let session = await tokenStore.currentSession() {
            currentUserID = Self.subject(ofJWT: session.accessToken.exposeSecret()) ?? ""
        }
        // A failed read keeps what the shell already shows; an account with no preference clears it.
        if let setting = try? await apiClient.getProfileAvatar() {
            applyAvatar(setting.preference)
        }
        if let resolved = await apiClient.resolveCurrentProfileName(currentUserID: UUID(uuidString: currentUserID)) {
            profileName = resolved
        }
        let kinds = (try? await apiClient.listCatalogKinds()) ?? []
        // A profile switch cancels this read: its empty answer must not hide the new profile's tabs.
        guard !Task.isCancelled else { return }
        catalogKinds = Set(kinds)
        await refreshHouseholdStatus()
    }

    func refreshHouseholdStatus() async {
        let client = HouseholdClient(transport: apiClient)
        // An answer that arrives after a profile switch belongs to the previous profile.
        let userID = currentUserID
        if let snapshot = try? await client.status() {
            guard userID == currentUserID else { return }
            householdStatus = snapshot
            householdBlocked = HouseholdBlockState(status: snapshot) != nil
            if householdBlock == nil {
                householdRequestState = .idle
            }
        } else if let status = (try? await apiClient.fetchHouseholdStatus()) ?? nil, userID == currentUserID {
            householdStatus = HouseholdStatusSnapshot(
                restricted: status.isBlocked,
                state: status.state,
                nextStartAt: status.nextStartAt,
                resetsAt: status.resetsAt
            )
            householdBlocked = status.isBlocked
            if !householdBlocked {
                householdRequestState = .idle
            }
        }
    }

    func askGuardianForMoreTime() async {
        guard let block = householdBlock, householdRequestState != .sending, householdRequestState != .sent else { return }
        householdRequestState = .sending
        let client = HouseholdClient(transport: apiClient)
        do {
            _ = try await client.requestApproval(subject: block.approvalSubject)
            householdRequestState = .sent
        } catch {
            householdRequestState = .failed
        }
    }

    /// If UserDefaults still holds a non-expired device session, open the
    /// signed-in shell without another QR pass.
    /// Refreshes an expired saved session; signs out only when the server rejected it (not when offline).
    private func verifyRestoredSession() async {
        do {
            _ = try await apiClient.listCatalogKinds()
        } catch {
            if await tokenStore.currentSession() == nil, case .signedIn = pairingState { signOut() }
        }
    }

    /// Default QR gate uses the playarr.app hosted broker so the on-screen
    /// code / QR encode `https://playarr.app/link` (never a server/relay Host).
    /// "Sign in manually" and Settings can force direct RFC 8628.
    static func shouldUseHostedDeviceLink(hasConfiguredServer: Bool) -> Bool {
        // Remembered server alone must not take over the QR gate.
        _ = hasConfiguredServer
        return true
    }

    /// Stores the typed address. A public IPv4 address without a port is tried on 443 and then on 8484.
    /// Returns `false` for an invalid address, or when the task was cancelled while the port was tried.
    @discardableResult
    func saveServerAddress(
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory(),
        probe: (@Sendable (String) async -> Bool)? = nil
    ) async -> Bool {
        guard let url = await TVServerAddress.resolveURL(from: serverAddress, portMemory: portMemory, probe: probe),
              !Task.isCancelled else { return false }
        serverURL = url
        serverAddress = url.absoluteString
        hasConfiguredServer = true
        defaults.set(url.absoluteString, forKey: Self.serverURLKey)
        rebuildClients()
        signOut()
        // The user just pointed this Apple TV at a different server
        // outright. Whatever group was remembered belonged to the old
        // address -- carrying it forward would make `startPairing()`'s
        // retry-across-known-addresses loop silently try to reconnect to
        // it instead of the address just entered.
        await serverGroupStore.forget()
        return true
    }

    /// Starts pairing. Default is hosted playarr.app link (QR gate). Pass
    /// `forceHosted: false` for "Sign in manually" / Settings direct device flow.
    ///
    /// Expired codes renew silently forever (web `DeviceLogin.renewCode` / catch
    /// expired → renew) — never show an error for normal code refresh.
    func startPairing(forceHosted: Bool? = nil) async {
        let useHosted = forceHosted
            ?? Self.shouldUseHostedDeviceLink(hasConfiguredServer: hasConfiguredServer)

        // Loop so expiry auto-refreshes without a failed chrome flash.
        while !Task.isCancelled {
            pairingState = .requestingCode
            do {
                if useHosted {
                    try await startHostedPairing()
                } else {
                    try await startDirectPairing()
                }
                return
            } catch is CancellationError {
                // Leave state alone — a newer renew task or dismiss owns it.
                return
            } catch let error as URLError where error.code == .cancelled {
                return
            } catch let error as HostedDeviceLinkError where error == .expired {
                // Web: isExpiredCodeError → renewCode(); no error UI.
                continue
            } catch let error as DeviceFlowError {
                if case .authorizationExpired = error {
                    continue
                }
                pairingState = .failed(Self.message(for: error))
                return
            } catch let error as HostedDeviceLinkError {
                pairingState = .failed(Self.message(for: error))
                return
            } catch {
                pairingState = .failed(error.localizedDescription)
                return
            }
        }
    }

    /// Web `HOSTED_LINK_CLAIM_REDEMPTION_GRACE_MS` — keep polling briefly after
    /// the displayed code lifetime so a phone that claims at the last second
    /// still lands, then the outer loop requests a fresh code.
    private static let hostedClaimRedemptionGrace: TimeInterval = 30

    private func startHostedPairing() async throws {
        let pending = try await hostedLinkClient.requestCode()
        pairingState = .awaitingApproval(pending)

        // Poll past the on-screen countdown (web grace) before treating as expired.
        let claim = try await hostedLinkClient.pollUntilClaim(
            pending,
            extraGrace: Self.hostedClaimRedemptionGrace
        )
        let primaryURL = try await Self.resolveServerURL(claim.serverURL)
        let groupURLs = Self.distinctServerURLs(
            primary: claim.serverURL,
            others: claim.serverURLs
        )

        adoptWorkingServerURL(primaryURL)
        await serverGroupStore.remember(
            KnownServerGroup(
                servers: groupURLs.map { KnownServer(url: $0) },
                lastGoodURL: primaryURL.absoluteString
            )
        )

        let authorizer = DeviceFlowClient(
            configuration: DeviceFlowConfiguration(baseURL: primaryURL, clientPlatform: .ios)
        )
        deviceAuthorizer = authorizer

        // Remaining TTL on the hosted session; poll interval stays short
        // like the web client after the claim arrives.
        let remaining = max(TimeInterval(pending.expiresIn) - 1, 30)
        let token = try await authorizer.pollForToken(
            deviceCode: claim.serverDeviceCode,
            interval: 1,
            expiresIn: remaining
        )
        try await applyPairedSession(token)
    }

    /// Direct device flow against a configured server, retrying across every
    /// address this Apple TV has remembered for its current server group
    /// (`lastGoodURL` first, §7.1's fast path) before surfacing a failure.
    private func startDirectPairing() async throws {
        let (pending, authorizer) = try await requestDeviceCodeAcrossKnownAddresses()
        if authorizer.baseURL != serverURL {
            adoptWorkingServerURL(authorizer.baseURL)
        }
        deviceAuthorizer = authorizer
        await serverGroupStore.recordSuccess(url: authorizer.baseURL.absoluteString)

        pairingState = .awaitingApproval(pending)
        do {
            let token = try await deviceAuthorizer.pollForToken(
                deviceCode: pending.deviceCode,
                interval: TimeInterval(pending.interval),
                expiresIn: TimeInterval(pending.expiresIn)
            )
            try await applyPairedSession(token)
        } catch let error as DeviceFlowError {
            // Map device-flow expiry into the silent-renew path of startPairing.
            if case .authorizationExpired = error { throw error }
            throw error
        }
    }

    /// Persists the device-flow tokens and rebuilds `apiClient` so every
    /// subsequent catalog/playback call attaches `Authorization`.
    private func applyPairedSession(_ token: TokenResponse) async throws {
        let session = StoredAuthSession(
            accessToken: token.accessToken,
            refreshToken: token.refreshToken,
            tokenType: token.tokenType,
            expiresAt: Date().addingTimeInterval(TimeInterval(max(token.expiresIn, 60)))
        )
        try await tokenStore.storeSession(session)
        let previousUserID = currentUserID
        if let subjectID = JWTClaims.subject(ofAccessToken: token.accessToken) {
            currentUserID = subjectID.uuidString
            if previousUserID.caseInsensitiveCompare(currentUserID) != .orderedSame {
                // The previous profile's household block says nothing about this one.
                householdStatus = nil
                householdBlocked = false
                householdRequestState = .idle
            }
            try? await profileTokenStore(for: subjectID).storeSession(session)
        }
        apiClient = APIClient(
            configuration: Self.apiConfiguration(serverURL: serverURL, deviceID: deviceID),
            tokenProvider: tokenStore,
            serverGroupStore: serverGroupStore
        )
        pairingState = .signedIn
        liveEvents.reset()
        syncLiveEvents()
    }

    /// Tries `requestDeviceCode()` against `serverURL` first, then every
    /// other address this install's `KnownServerGroup` remembers
    /// (`lastGoodURL` first, deduplicated) -- mirrors
    /// `AccessTokenCoordinator.candidateBaseURLs()`/its refresh-retry loop
    /// on the iOS target exactly, applied here to device-code request
    /// instead of token refresh since that's this app's actual "start of
    /// auth" call. Rethrows the last failure once every candidate (at
    /// least `serverURL` itself) has failed.
    private func requestDeviceCodeAcrossKnownAddresses() async throws -> (DeviceCodeResponse, any TVDeviceAuthorizing) {
        var lastError: Error = DeviceFlowError.invalidBaseURL
        for baseURL in await candidateServerURLs() {
            let authorizer: any TVDeviceAuthorizing = baseURL == serverURL
                ? deviceAuthorizer
                : DeviceFlowClient(configuration: DeviceFlowConfiguration(baseURL: baseURL, clientPlatform: .ios))
            do {
                let pending = try await authorizer.requestDeviceCode()
                return (pending, authorizer)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// `serverURL` first (today's only candidate when no group is known --
    /// preserves this environment's original one-address behavior
    /// exactly), then every other address this install's
    /// `KnownServerGroup` remembers.
    private func candidateServerURLs() async -> [URL] {
        var urls: [URL] = [serverURL]
        guard let group = await serverGroupStore.currentGroup() else { return urls }

        var ordered: [String] = []
        if let lastGoodURL = group.lastGoodURL {
            ordered.append(lastGoodURL)
        }
        for server in group.servers where !ordered.contains(server.url) {
            ordered.append(server.url)
        }
        for candidate in ordered {
            guard let url = TVServerAddress.normalisedURL(from: candidate), !urls.contains(url) else { continue }
            urls.append(url)
        }
        return urls
    }

    /// Adopts `url` as the current `serverURL` once pairing has actually
    /// proven it reachable -- persists it the same way `saveServerAddress`
    /// does, and rebuilds `apiClient` so post-pairing catalog/playback
    /// calls target it too. Deliberately doesn't touch `deviceAuthorizer`
    /// (the caller already has the exact authorizer instance that just
    /// succeeded) or call `signOut()` (pairing is still in progress).
    private func adoptWorkingServerURL(_ url: URL) {
        serverURL = url
        serverAddress = url.absoluteString
        hasConfiguredServer = true
        defaults.set(url.absoluteString, forKey: Self.serverURLKey)
        // Re-key the token store to this server before rebuild.
        tokenStore = Self.makeTokenStore(defaults: defaults, serverURL: url)
        apiClient = APIClient(
            configuration: Self.apiConfiguration(serverURL: url, deviceID: deviceID),
            tokenProvider: tokenStore,
            serverGroupStore: serverGroupStore
        )
    }

    func signOut() {
        Task { try? await tokenStore.clearSession() }
        currentUserID = ""
        pairingState = .signedOut
        applyAvatar(nil)
        liveEvents.stop()
    }

    /// Updates live-event subscription activity when the app moves between foreground and background.
    func setLiveEventsActive(_ active: Bool) {
        sceneIsActive = active
        syncLiveEvents()
    }

    func syncLiveEvents() {
        let isSignedIn: Bool
        if case .signedIn = pairingState {
            isSignedIn = true
        } else {
            isSignedIn = false
        }
        liveEvents.setActive(hasConfiguredServer && isSignedIn && sceneIsActive)
    }

    /// Household profiles for the current session (`GET /api/v1/users/profiles`).
    /// Caches the last successful list so the profiles screen can still show
    /// faces after a brief reconnect, matching web's saved-profile fallback.
    /// Times out quickly so Who’s watching never blocks on a hung network
    /// (empty stage must still show the dashed add tile).
    func loadProfiles() async -> [AvailableProfile] {
        let cached = cachedProfiles()
        do {
            let profiles = try await withTimeout(seconds: 4) {
                try await self.apiClient.listProfiles()
            }
            cacheProfiles(profiles)
            return profiles
        } catch {
            return cached
        }
    }

    private func withTimeout<T: Sendable>(
        seconds: Double,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw URLError(.timedOut)
            }
            guard let first = try await group.next() else {
                throw URLError(.timedOut)
            }
            group.cancelAll()
            return first
        }
    }

    enum ProfileSwitchError: LocalizedError {
        case needsPairing

        var errorDescription: String? {
            switch self {
            case .needsPairing:
                return "Link this TV to sign in as this profile."
            }
        }
    }

    private func profileTokenStore(for userID: UUID) -> KeychainTokenStore {
        KeychainTokenStore(
            service: Self.profileSessionService,
            account: "\(serverURL.absoluteString)#\(userID.uuidString.lowercased())",
            simulatorDefaults: defaults
        )
    }

    /// Switch to another household profile using its saved per-profile session
    /// (`/api/v1/auth/refresh` or `/api/v1/auth/unlock`). Throws `ProfileSwitchError.needsPairing`
    /// when no session is saved on this device for that profile.
    func switchToProfile(_ profile: AvailableProfile, pin: String? = nil) async throws {
        if profile.isCurrent || profile.id.uuidString.caseInsensitiveCompare(currentUserID) == .orderedSame {
            return
        }
        let targetStore = profileTokenStore(for: profile.id)
        guard let saved = await targetStore.currentSession() else {
            throw ProfileSwitchError.needsPairing
        }
        let refreshDeviceID = JWTClaims.deviceID(ofAccessToken: saved.accessToken.exposeSecret()) ?? deviceID
        let response: RefreshResponse
        if let pin, !pin.isEmpty {
            response = try await apiClient.unlock(
                UnlockRequest(
                    deviceID: refreshDeviceID,
                    refreshToken: saved.refreshToken.exposeSecret(),
                    pin: pin
                )
            )
        } else {
            response = try await apiClient.refresh(
                RefreshRequest(
                    deviceID: refreshDeviceID,
                    refreshToken: saved.refreshToken.exposeSecret()
                )
            )
        }
        try await applyPairedSession(
            TokenResponse(
                accessToken: response.accessToken,
                tokenType: response.tokenType,
                expiresIn: response.expiresIn,
                refreshToken: response.refreshToken
            )
        )
        defaults.set(profile.displayName, forKey: Self.lastProfileNameKey)
    }

    /// True when this install still has a non-expired access token for the
    /// configured server (profiles API can load without re-pairing).
    func hasUsableSession() async -> Bool {
        guard let session = await tokenStore.currentSession() else { return false }
        return session.expiresAt > Date().addingTimeInterval(30)
    }

    private static let lastProfilesKey = "com.playarr.playarr.tvos.lastProfiles"
    private static let lastProfileNameKey = "com.playarr.playarr.tvos.lastProfileName"

    private func cacheProfiles(_ profiles: [AvailableProfile]) {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        defaults.set(data, forKey: Self.lastProfilesKey)
    }

    private func cachedProfiles() -> [AvailableProfile] {
        guard let data = defaults.data(forKey: Self.lastProfilesKey),
              let profiles = try? JSONDecoder().decode([AvailableProfile].self, from: data) else {
            return []
        }
        return profiles
    }

    private static let sessionService = "com.playarr.playarr.tvos.session"
    private static let profileSessionService = "com.playarr.playarr.tvos.profile-session"

    private static func makeTokenStore(defaults: UserDefaults, serverURL: URL) -> KeychainTokenStore {
        let account = serverURL.absoluteString
        return KeychainTokenStore(
            service: sessionService,
            account: account,
            simulatorDefaults: defaults,
            legacyDefaults: defaults,
            legacyDefaultsKey: "com.playarr.playarr.tvos.session.\(account)"
        )
    }

    private func rebuildClients() {
        tokenStore = Self.makeTokenStore(defaults: defaults, serverURL: serverURL)
        let configuration = Self.apiConfiguration(serverURL: serverURL, deviceID: deviceID)
        apiClient = APIClient(
            configuration: configuration,
            tokenProvider: tokenStore,
            serverGroupStore: serverGroupStore
        )
        deviceAuthorizer = DeviceFlowClient(
            configuration: DeviceFlowConfiguration(baseURL: serverURL, clientPlatform: .ios)
        )
        liveEvents.updateTransport(
            URLSessionLiveEventsTransport(baseURL: serverURL, tokenProvider: tokenStore),
            resetCursor: true
        )
    }

    private static func apiConfiguration(serverURL: URL, deviceID: UUID) -> APIClientConfiguration {
        APIClientConfiguration(
            baseURL: serverURL,
            clientPlatform: .ios,
            clientVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0",
            deviceID: deviceID,
            deviceName: "Playarr Apple TV"
        )
    }

    private static func resolveServerURL(_ raw: String) async throws -> URL {
        guard let url = await TVServerAddress.resolveURL(from: raw) else {
            throw HostedDeviceLinkError.invalidClaim
        }
        return url
    }

    private static func distinctServerURLs(primary: String, others: [String]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for raw in [primary] + others {
            guard let url = TVServerAddress.normalisedURL(from: raw) else { continue }
            let key = url.absoluteString
            if seen.insert(key).inserted {
                ordered.append(key)
            }
        }
        return ordered
    }

    private static func message(for error: DeviceFlowError) -> String {
        switch error {
        case .authorizationExpired: return "The pairing code expired. Request a new code."
        case .accessDenied: return "The pairing request was denied."
        case .invalidBaseURL: return "The server address is invalid."
        case .invalidResponse: return "The server returned an invalid response."
        case .http(let status, _): return "The server returned an error (\(status))."
        case .oauth: return "The server could not complete device pairing."
        case .transport(let underlying), .decoding(let underlying):
            return underlying.localizedDescription
        }
    }

    private static func message(for error: HostedDeviceLinkError) -> String {
        switch error {
        case .expired:
            return "That Playarr link code expired. Try again."
        case .invalidClaim:
            return "Playarr returned an invalid TV link response."
        case .http(let status):
            return "Playarr linking is unavailable (HTTP \(status))."
        case .invalidBaseURL, .invalidResponse:
            return "Playarr linking is unavailable."
        case .transportMessage(let message):
            return message
        }
    }
}

#if DEBUG
/// In-memory session for parity/wall bootstrap. With a refresh token it behaves like a real sign-in: the
/// access token expires when its JWT says, and a refresh the API client performs is kept (the server rotates
/// refresh tokens, so dropping the new one would force a credential-less login on the next refresh).
/// Without one it is a static 24-hour token.
private actor InjectedSessionProvider: AccessTokenProviding {
    private var session: StoredAuthSession

    init(accessToken: String, refreshToken: String?) {
        let expiry = refreshToken.flatMap { _ in TVAppEnvironment.expiry(ofJWT: accessToken) }
        session = StoredAuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken ?? accessToken,
            tokenType: "Bearer",
            expiresAt: expiry ?? Date().addingTimeInterval(86_400)
        )
    }

    func currentSession() -> StoredAuthSession? { session }
    func storeSession(_ session: StoredAuthSession) { self.session = session }
    func clearSession() {}
}
#endif
