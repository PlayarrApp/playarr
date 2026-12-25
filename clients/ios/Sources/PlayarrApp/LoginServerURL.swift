import Foundation
import PlayarrKit

enum LoginServerURL {
    static func normalise(
        _ value: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory()
    ) throws -> URL {
        let corrected = publicIPv4RelayString(value, portMemory: portMemory)
        let trimmed = corrected.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.host != nil,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            throw APIError.invalidBaseURL
        }

        while components.percentEncodedPath.hasSuffix("/") {
            components.percentEncodedPath.removeLast()
        }
        guard let url = components.url else { throw APIError.invalidBaseURL }
        return url
    }

    static func resolve(
        _ value: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory(),
        probe: ((String) async -> Bool)? = nil
    ) async throws -> URL {
        let resolved = await RelayServerAddress.resolve(value, portMemory: portMemory, probe: probe)
        return try normalise(resolved, portMemory: portMemory)
    }

    static func publicIPv4RelayString(
        _ value: String,
        portMemory: RelayPortMemory = UserDefaultsRelayPortMemory()
    ) -> String {
        RelayServerAddress.publicIPv4RelayString(value, portMemory: portMemory)
    }
}
