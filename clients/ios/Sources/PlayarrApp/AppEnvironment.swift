import Foundation
import Observation
import PlayarrKit

/// Composition root for the app's shared services. Constructed once in
/// `PlayarrApp` and threaded down to `RootView`, which hands each
/// screen's view model the one piece of it that screen needs (usually just
/// `apiClient`) — keeps `APIClient`/`DeviceFlowClient` construction and
/// base-URL/token wiring in one place instead of scattered through the
/// view layer.
///
/// `serverBaseURL` is the one piece of app configuration that has to be
/// user-settable: Playarr Server is operator-run software, so this client can
/// never hardcode a single host. It's backed by `UserDefaults` (see
/// `serverBaseURLDefaultsKey`) so the value survives relaunch, and defaults
/// to `http://localhost:8484` for local development against a
/// same-machine/simulator-accessible backend. `SettingsView` is the one
/// place in the UI that changes it.
@MainActor
@Observable
public final class AppEnvironment {
    public enum SessionState: Equatable {
        case restoring
        case signedOut
        case signedIn
    }

    static let serverBaseURLDefaultsKey = "com.playarr.ios.serverBaseURL"
    static let defaultServerBaseURL = URL(string: "http://localhost:8484")!
    static let deviceIDDefaultsKey = "com.playarr.ios.deviceID"
    /// `LoginRequest.deviceName` — a fixed, human-readable label rather than
    /// a `UIKit`-sourced device name (`UIDevice.current.name`), since
    /// `PlayarrKit` (where `APIClientConfiguration` lives) deliberately
    /// has no UIKit dependency — see `Package.swift`'s tvOS-reuse note.
    static let deviceName = "Playarr iOS"

    public private(set) var apiClient: PlayarrAPIClient
    public private(set) var deviceFlowClient: DeviceFlowClient
    /// Owns the download-tickets API glue, the on-device SwiftData store,
    /// and the background `URLSession` transfer engine for the "media
    /// downloads" feature — constructed once here alongside every other
    /// shared service, per this type's own composition-root role.
    public private(set) var downloadRepository: DownloadRepository
    public let liveEvents: LiveEventsCoordinator
    /// Monotonic counter bumped whenever the server pushes a change or resync (views observe to refresh in place).
    public private(set) var liveEventsRevision: Int = 0
    /// Most recent invalidations delivered by `/api/v1/events`.
    public private(set) var lastLiveInvalidations: [LiveInvalidation] = []
    public private(set) var liveEventsState: LiveConnectionState = .idle
    public private(set) var isSignedIn = false
    public private(set) var sessionState: SessionState = .restoring
    public private(set) var currentUserName: String?
    public private(set) var currentUsername: String?
    public private(set) var currentUserID: UUID?
    public private(set) var currentAvatar: ProfileAvatarPreference?

    public var serverBaseURL: URL {
        didSet {
            guard serverBaseURL != oldValue else { return }
            userDefaults.set(serverBaseURL.absoluteString, forKey: Self.serverBaseURLDefaultsKey)
            rebuildClients()
        }
    }

    /// `LoginRequest.deviceID` for `DeviceFlowClient`'s sign-in flow —
    /// generated once per install and persisted in `UserDefaults`, so this
    /// app resends the same device id on every sign-in/refresh from this
    /// install rather than a fresh one each launch (the spec calls this out
    /// explicitly on `LoginRequest.device_id` as required for
    /// `Policy::device_allow`/`max_concurrent_sessions` to reason about one
    /// `Device`).
    public let deviceID: UUID

    @ObservationIgnored private let userDefaults: UserDefaults
    @ObservationIgnored private var tokenStore: KeychainTokenStore
    /// The remembered *group* of server addresses for this account —
    /// `docs/architecture/peer-groups.md` §6.4/§7.1, §8 Phase 5. Unlike
    /// `tokenStore` (rebuilt per-server in `rebuildClients()`), this is
    /// one store for the whole install: a known-server group isn't scoped
    /// to any single address, it's the address *book*.
    @ObservationIgnored private let serverGroupStore: UserDefaultsKnownServerGroupStore
    @ObservationIgnored private let demoMode: Bool
    @ObservationIgnored private var suppressAutomaticSessionRestore = false
    @ObservationIgnored private var sceneIsActive = true

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        #if DEBUG
        self.demoMode = ProcessInfo.processInfo.arguments.contains("--playarr-demo")
        #else
        self.demoMode = false
        #endif

        let storedURLString = userDefaults.string(forKey: Self.serverBaseURLDefaultsKey)
        let resolvedURL = storedURLString.flatMap(URL.init(string:)) ?? Self.defaultServerBaseURL
        self.serverBaseURL = resolvedURL

        if let storedDeviceIDString = userDefaults.string(forKey: Self.deviceIDDefaultsKey),
           let parsedDeviceID = UUID(uuidString: storedDeviceIDString) {
            self.deviceID = parsedDeviceID
        } else {
            let generatedDeviceID = UUID()
            userDefaults.set(generatedDeviceID.uuidString, forKey: Self.deviceIDDefaultsKey)
            self.deviceID = generatedDeviceID
        }

        let tokenStore = KeychainTokenStore(
            service: "com.playarr.ios.session",
            account: resolvedURL.absoluteString,
            simulatorDefaults: userDefaults
        )
        self.tokenStore = tokenStore
        self.serverGroupStore = UserDefaultsKnownServerGroupStore(defaults: userDefaults)

        let resolvedAPIClient: PlayarrAPIClient = APIClient(
            configuration: APIClientConfiguration(
                baseURL: resolvedURL,
                clientVersion: InstalledAppVersion.current,
                deviceID: self.deviceID,
                deviceName: Self.deviceName
            ),
            tokenProvider: tokenStore,
            serverGroupStore: serverGroupStore
        )
        self.apiClient = resolvedAPIClient
        self.deviceFlowClient = DeviceFlowClient(
            configuration: DeviceFlowConfiguration(baseURL: resolvedURL)
        )
        // Reads the local `resolvedAPIClient`, not `self.apiClient` — under
        // `@Observable`'s macro expansion, reading a just-assigned property
        // back off `self` here would count as "using self" before every
        // stored property (including `downloadRepository` itself, still
        // mid-assignment on the very next line) is initialized.
        self.downloadRepository = DownloadRepository(apiClient: resolvedAPIClient)
        let eventsCoordinator = LiveEventsCoordinator(
            transport: URLSessionLiveEventsTransport(baseURL: resolvedURL, tokenProvider: tokenStore),
            pollIntervalMs: LiveBackoff.phonePollIntervalMs
        )
        self.liveEvents = eventsCoordinator
        self.currentUserName = userDefaults.string(forKey: Self.userNameDefaultsKey(for: resolvedURL))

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

        if demoMode {
            let previewAPIClient = PreviewAPIClient()
            self.apiClient = previewAPIClient
            self.downloadRepository.updateAPIClient(previewAPIClient)
            self.currentUserName = "Thomas"
            self.isSignedIn = true
            self.sessionState = .signedIn
        }
    }

    public func signIn(serverURL: String, username: String, password: String) async throws {
        let url = try await LoginServerURL.resolve(serverURL)

        if url != serverBaseURL {
            prepareServerForSignIn(url)
        }

        let response = try await apiClient.login(
            LoginRequest(
                deviceID: deviceID,
                deviceName: Self.deviceName,
                clientPlatform: .ios,
                clientVersion: InstalledAppVersion.current,
                password: password,
                username: username
            )
        )
        try await setSession(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            tokenType: response.tokenType,
            expiresIn: response.expiresIn,
            peerAddresses: response.peerAddresses
        )
        currentUserName = nil
        currentUsername = nil
        currentUserID = response.userID
        // The profile's display name from the server, never the username that was typed.
        await refreshCurrentProfileName()
        await refreshCurrentAvatar()
    }

    /// Adopts the server discovered through hosted device-link pairing,
    /// stores the resulting session, and refreshes the active profile.
    public func completeDeviceLinkSignIn(
        serverURL: URL,
        serverURLs: [String],
        token: TokenResponse
    ) async throws {
        if serverURL != serverBaseURL {
            prepareServerForSignIn(serverURL)
        }
        let normalisedGroup = Self.distinctNormalisedServerURLs(
            primary: serverURL.absoluteString,
            others: serverURLs
        )
        if !normalisedGroup.isEmpty {
            await serverGroupStore.remember(
                KnownServerGroup(
                    servers: normalisedGroup.map { KnownServer(url: $0) },
                    lastGoodURL: serverURL.absoluteString
                )
            )
        }
        try await setSession(
            accessToken: token.accessToken,
            refreshToken: token.refreshToken,
            tokenType: token.tokenType,
            expiresIn: token.expiresIn
        )
        currentUserName = nil
        currentUsername = nil
        currentUserID = JWTClaims.subject(ofAccessToken: token.accessToken)
        // The caller's pairing task is cancelled as soon as the signed-in shell replaces the login page,
        // so these reads run in a task of their own.
        Task {
            await self.refreshCurrentProfileName()
            await self.refreshCurrentAvatar()
        }
    }

    private static func distinctNormalisedServerURLs(primary: String, others: [String]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for raw in [primary] + others {
            guard let url = try? LoginServerURL.normalise(raw) else { continue }
            let key = url.absoluteString
            if seen.insert(key).inserted {
                ordered.append(key)
            }
        }
        return ordered
    }

    func prepareServerForSignIn(_ url: URL) {
        guard url != serverBaseURL else { return }
        currentUsername = nil
        currentUserID = nil
        suppressAutomaticSessionRestore = true
        defer { suppressAutomaticSessionRestore = false }
        serverBaseURL = url
    }

    public enum ProfileSwitchError: LocalizedError {
        case needsSignIn

        public var errorDescription: String? {
            switch self {
            case .needsSignIn:
                return "Sign in to this profile to add it on this device."
            }
        }
    }

    private func profileTokenStore(for userID: UUID) -> KeychainTokenStore {
        KeychainTokenStore(
            service: "com.playarr.ios.profile-session",
            account: "\(serverBaseURL.absoluteString)#\(userID.uuidString.lowercased())",
            simulatorDefaults: userDefaults
        )
    }

    public func hasSavedSession(for userID: UUID) -> Bool {
        profileTokenStore(for: userID).initialSession != nil
    }

    public func switchProfile(_ profile: AvailableProfile, pin: String?) async throws {
        if profile.isCurrent || profile.id == currentUserID {
            return
        }
        let targetStore = profileTokenStore(for: profile.id)
        guard let saved = await targetStore.currentSession() else {
            throw ProfileSwitchError.needsSignIn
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
        try await setSession(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            tokenType: response.tokenType,
            expiresIn: response.expiresIn,
            peerAddresses: response.peerAddresses,
            userID: response.userID
        )
        currentUserID = response.userID
        currentUsername = nil
        await refreshCurrentProfileName()
        await refreshCurrentAvatar()
    }

    public func beginAccountSignIn() async throws {
        try await tokenStore.clearSession()
        isSignedIn = false
        currentUserID = nil
        currentUsername = nil
        currentAvatar = nil
        sessionState = .signedOut
        liveEvents.stop()
    }

    public func setSession(
        accessToken: String,
        refreshToken: String,
        tokenType: String,
        expiresIn: Int64,
        peerAddresses: PeerAddressBundle? = nil,
        userID: UUID? = nil
    ) async throws {
        let stored = StoredAuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            tokenType: tokenType,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn))
        )
        try await tokenStore.storeSession(stored)
        if let resolvedUserID = userID ?? JWTClaims.subject(ofAccessToken: accessToken) {
            try? await profileTokenStore(for: resolvedUserID).storeSession(stored)
        }
        // §7.1's self-healing address book: fold this login's own
        // `peer_addresses` in when present, otherwise just record that
        // `serverBaseURL` is reachable (the fast path for the *next*
        // reconnect — see `AccessTokenCoordinator.recordOutcome`, which
        // does the identical thing for the transparent refresh/login path).
        if let peerAddresses {
            await serverGroupStore.merge(peerAddresses, successfulURL: serverBaseURL.absoluteString)
        } else {
            await serverGroupStore.recordSuccess(url: serverBaseURL.absoluteString)
        }
        isSignedIn = true
        sessionState = .signedIn
        // The server fixes the user when a stream opens: drop the previous profile's connection and cursor.
        liveEvents.reset()
        syncLiveEvents()
    }

    public func restoreSessionState() async {
        currentUsername = nil
        if demoMode {
            isSignedIn = true
            sessionState = .signedIn
            return
        }
        let storedSession = await tokenStore.currentSession()
        isSignedIn = storedSession != nil
        currentUserID = storedSession.flatMap {
            JWTClaims.subject(ofAccessToken: $0.accessToken.exposeSecret())
        }
        currentUserName = userDefaults.string(forKey: Self.userNameDefaultsKey(for: serverBaseURL))
        sessionState = isSignedIn ? .signedIn : .signedOut
        syncLiveEvents()
        if isSignedIn {
            await refreshCurrentProfileName()
            await refreshCurrentAvatar()
        }
    }

    /// Resolves the signed-in profile's display name from the server's profile list and remembers it;
    /// keeps the remembered name when the list cannot be read.
    public func refreshCurrentProfileName() async {
        currentUsername = nil
        guard let profiles = try? await apiClient.listProfiles(),
              let currentUserID,
              profiles.filter(\.isCurrent).count == 1,
              let current = profiles.first(where: { $0.id == currentUserID && $0.isCurrent }) else {
            return
        }
        currentUsername = current.username
        currentUserName = current.displayName
        userDefaults.set(current.displayName, forKey: Self.userNameDefaultsKey(for: serverBaseURL))
    }

    public func signOut() async throws {
        let signingOutUserID = currentUserID
        try await tokenStore.clearSession()
        if let signingOutUserID {
            try? await profileTokenStore(for: signingOutUserID).clearSession()
        }
        isSignedIn = false
        currentUserID = nil
        currentUsername = nil
        currentAvatar = nil
        sessionState = .signedOut
        liveEvents.stop()
    }

    /// Updates live-event subscription activity when the app moves between foreground and background.
    public func setLiveEventsActive(_ active: Bool) {
        sceneIsActive = active
        syncLiveEvents()
    }

    private func syncLiveEvents() {
        liveEvents.setActive(!demoMode && isSignedIn && sceneIsActive)
    }

    public func refreshCurrentAvatar() async {
        currentAvatar = (try? await apiClient.getProfileAvatar())?.preference
    }

    @discardableResult
    public func updateCurrentAvatar(_ preference: ProfileAvatarPreference) async throws -> ProfileAvatarPreference {
        let saved = try await apiClient.updateProfileAvatar(
            UpdateProfileAvatarRequest(preference: preference)
        )
        let resolved = saved.preference ?? preference
        currentAvatar = resolved
        return resolved
    }

    private func rebuildClients() {
        let tokenStore = KeychainTokenStore(
            service: "com.playarr.ios.session",
            account: serverBaseURL.absoluteString,
            simulatorDefaults: userDefaults
        )
        self.tokenStore = tokenStore
        apiClient = APIClient(
            configuration: APIClientConfiguration(
                baseURL: serverBaseURL,
                clientVersion: InstalledAppVersion.current,
                deviceID: deviceID,
                deviceName: Self.deviceName
            ),
            tokenProvider: tokenStore,
            serverGroupStore: serverGroupStore
        )
        deviceFlowClient = DeviceFlowClient(
            configuration: DeviceFlowConfiguration(baseURL: serverBaseURL)
        )
        // The user just pointed this install at a different server
        // outright (not a same-server re-login — `prepareServerForSignIn`
        // only touches `serverBaseURL`, and therefore only reaches here,
        // when the URL actually changed). Whatever group was remembered
        // belonged to the old address; carrying it forward would make the
        // refresh/login retry-across-the-list above silently try to
        // reconnect to it. `setSession`'s next successful login reseeds a
        // fresh group from that server's own `peer_addresses`.
        Task { await self.serverGroupStore.forget() }
        downloadRepository.updateAPIClient(apiClient)
        liveEvents.updateTransport(
            URLSessionLiveEventsTransport(baseURL: serverBaseURL, tokenProvider: tokenStore),
            resetCursor: true
        )
        isSignedIn = false
        liveEvents.stop()
        currentUserID = nil
        currentAvatar = nil
        currentUserName = userDefaults.string(forKey: Self.userNameDefaultsKey(for: serverBaseURL))
        if suppressAutomaticSessionRestore {
            sessionState = .signedOut
        } else {
            sessionState = .restoring
            Task { await restoreSessionState() }
        }
    }

    private static func userNameDefaultsKey(for url: URL) -> String {
        "com.playarr.ios.currentUserName.\(url.absoluteString)"
    }
}
