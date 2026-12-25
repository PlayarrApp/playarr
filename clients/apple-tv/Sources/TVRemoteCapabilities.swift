import Foundation
import PlayarrKit

/// Capability advertisement and incoming command guard for Apple TV (`tvos`).
/// Unsupported roles (such as capture `input` or unimplemented `text`/`handoff`)
/// stay omitted from registration so controllers hide them.
public enum TVRemoteCapabilities {
    public static let platform = "tvos"

    public static func advertised(
        canNavigate: Bool = false,
        canText: Bool = false,
        canControlPlayback: Bool = false,
        canHandOff: Bool = false
    ) -> [String] {
        RemoteCapabilityAdvertiser.advertised(
            canNavigate: canNavigate,
            canText: canText,
            canControlPlayback: canControlPlayback,
            canHandOff: canHandOff
        )
    }

    public static func supports(_ role: String, in capabilities: [String]) -> Bool {
        capabilities.contains(role)
    }

    public static func unsupportedDetail(for eventKind: String) -> String {
        switch eventKind {
        case "handoff_offer", "handoff_stop":
            return "handoff not supported on this device"
        case "input":
            return "capture input not supported on this device"
        default:
            return "capability not available"
        }
    }
}
