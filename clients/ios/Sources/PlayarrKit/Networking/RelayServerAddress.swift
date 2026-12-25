import Foundation

public enum RelayPort: String, Sendable, Equatable {
    case defaultHTTPS = "443"
    case legacy = "8484"
}

public protocol RelayPortMemory: Sendable {
    func port(for hostname: String) -> RelayPort?
    func remember(_ port: RelayPort, for hostname: String)
}

public final class UserDefaultsRelayPortMemory: RelayPortMemory, @unchecked Sendable {
    public static let defaultsKey = "playarr:relayPort.v1"

    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func port(for hostname: String) -> RelayPort? {
        lock.lock()
        defer { lock.unlock() }
        let dict = (defaults.dictionary(forKey: Self.defaultsKey) as? [String: String]) ?? [:]
        return dict[hostname.lowercased()].flatMap(RelayPort.init(rawValue:))
    }

    public func remember(_ port: RelayPort, for hostname: String) {
        lock.lock()
        defer { lock.unlock() }
        var dict = (defaults.dictionary(forKey: Self.defaultsKey) as? [String: String]) ?? [:]
        dict[hostname.lowercased()] = port.rawValue
        defaults.set(dict, forKey: Self.defaultsKey)
    }
}

public final class InMemoryRelayPortMemory: RelayPortMemory, @unchecked Sendable {
    private var ports: [String: RelayPort] = [:]
    private let lock = NSLock()

    public init() {}

    public func port(for hostname: String) -> RelayPort? {
        lock.lock()
        defer { lock.unlock() }
        return ports[hostname.lowercased()]
    }

    public func remember(_ port: RelayPort, for hostname: String) {
        lock.lock()
        defer { lock.unlock() }
        ports[hostname.lowercased()] = port
    }
}

/// Shared public-IPv4 relay URL normalisation and 443 -> 8484 connection fallback
/// for iOS and tvOS (`PlayarrKit`). Mirrors `clients/tv-web/web/src/lib/loginServerUrl.ts`.
public enum RelayServerAddress {
    public static let relayHost = "relay.playarr.app"
    public static let legacyRelayPort = 8484
    public static let probeTimeout: TimeInterval = 3.0

    public static func publicIPv4RelayString(
        _ value: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory()
    ) -> String {
        let input = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate: String
        if input.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*://"#, options: .regularExpression) != nil {
            candidate = input
        } else if input.hasPrefix("//") {
            candidate = "http:\(input)"
        } else {
            candidate = "http://\(input)"
        }

        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.user == nil,
              components.password == nil,
              let host = components.host,
              let octets = encodedRelayOctets(host) ?? publicIPv4Octets(host) else {
            return value
        }

        let relayHostName = "v4-\(octets.map(String.init).joined(separator: "-")).\(relayHost)"
        let path = components.percentEncodedPath == "/" ? "" : components.percentEncodedPath
        let query = components.percentEncodedQuery.map { "?\($0)" } ?? ""
        let fragment = components.percentEncodedFragment.map { "#\($0)" } ?? ""
        let explicitPort = components.port.map(String.init) ?? typedPort(in: candidate)
        let remembered = explicitPort == nil ? portMemory.port(for: relayHostName) : nil
        let port: String
        if let explicitPort {
            port = ":\(explicitPort)"
        } else if remembered == .legacy {
            port = ":\(legacyRelayPort)"
        } else {
            port = ""
        }
        return "https://\(relayHostName)\(port)\(path)\(query)\(fragment)"
    }

    public static func isPortlessRelayURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              components.scheme?.lowercased() == "https",
              components.port == nil,
              typedPort(in: value) == nil,
              let host = components.host,
              encodedRelayOctets(host) != nil else {
            return false
        }
        return true
    }

    public static func fallbackURL(for value: String) -> String? {
        guard isPortlessRelayURL(value),
              let regex = try? NSRegularExpression(pattern: #"^(https://[^/?#]+)(.*)$"#),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let originRange = Range(match.range(at: 1), in: value),
              let restRange = Range(match.range(at: 2), in: value) else {
            return nil
        }
        return "\(value[originRange]):\(legacyRelayPort)\(value[restRange])"
    }

    /// A real `GET /api/system/version`, short timeout; true only for an HTTP 2xx answer.
    public static func probeCandidate(
        _ baseURL: String,
        session: URLSession = .shared,
        timeout: TimeInterval = probeTimeout
    ) async -> Bool {
        var trimmed = baseURL
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: "\(trimmed)/api/system/version") else { return false }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            return (200...299).contains(http.statusCode)
        } catch {
            return false
        }
    }

    /// Normalises `value` and, for a port-less relay URL, tries port 443 first and falls back to
    /// port 8484 when 443 fails to connect, fails TLS, or times out. The working port is remembered.
    /// Explicit ports, remembered ports, and private/non-relay addresses are returned unprobed.
    public static func resolve(
        _ value: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory(),
        probe: ((String) async -> Bool)? = nil
    ) async -> String {
        let primary = publicIPv4RelayString(value, portMemory: portMemory)
        guard isPortlessRelayURL(primary),
              let host = URLComponents(string: primary)?.host?.lowercased() else {
            return primary
        }
        if portMemory.port(for: host) == .defaultHTTPS {
            return primary
        }
        let probeFn = probe ?? { candidate in await probeCandidate(candidate) }
        if await probeFn(primary) {
            portMemory.remember(.defaultHTTPS, for: host)
            return primary
        }
        guard let fallback = fallbackURL(for: primary) else {
            return primary
        }
        if await probeFn(fallback) {
            portMemory.remember(.legacy, for: host)
            return fallback
        }
        return primary
    }

    private static func typedPort(in candidate: String) -> String? {
        let pattern = #"^[A-Za-z][A-Za-z0-9+.-]*://(?:[^/?#@]*@)?[^/?#:]*:(\d+)(?:[/?#]|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: candidate, range: NSRange(candidate.startIndex..., in: candidate)),
              let range = Range(match.range(at: 1), in: candidate) else {
            return nil
        }
        return String(candidate[range])
    }

    private static func encodedRelayOctets(_ host: String) -> [Int]? {
        let pattern = #"^v4-(\d{1,3})-(\d{1,3})-(\d{1,3})-(\d{1,3})\.relay\.playarr\.app$"#
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(host.startIndex..., in: host)
        guard let match = expression.firstMatch(in: host, range: range), match.numberOfRanges == 5 else {
            return nil
        }
        let values = (1..<5).compactMap { index -> String? in
            guard let range = Range(match.range(at: index), in: host) else { return nil }
            return String(host[range])
        }
        return publicIPv4Octets(values.joined(separator: "."))
    }

    private static func publicIPv4Octets(_ host: String) -> [Int]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let octets = parts.compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ 0...255 ~= $0 }) else { return nil }

        let first = octets[0]
        let second = octets[1]
        let third = octets[2]
        let reserved = first == 0 || first == 10 || first == 127 ||
            (first == 100 && 64...127 ~= second) ||
            (first == 169 && second == 254) ||
            (first == 172 && 16...31 ~= second) ||
            (first == 192 && second == 0 && (third == 0 || third == 2)) ||
            (first == 192 && second == 88 && third == 99) ||
            (first == 192 && second == 168) ||
            (first == 198 && 18...19 ~= second) ||
            (first == 198 && second == 51 && third == 100) ||
            (first == 203 && second == 0 && third == 113) || first >= 224
        return reserved ? nil : octets
    }
}
