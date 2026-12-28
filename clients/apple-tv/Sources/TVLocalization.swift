import Foundation
import SwiftUI

/// Resolved UI language supported by the Apple TV / macOS client.
enum TVLanguage: String, CaseIterable, Identifiable, Sendable {
    case en
    case th
    case ja

    var id: String { rawValue }

    /// BCP 47 locale identifier matching the web client (`en_GB` for English, `th_TH` for Thai, `ja_JP` for Japanese).
    var localeIdentifier: String {
        switch self {
        case .en: return "en_GB"
        case .th: return "th_TH"
        case .ja: return "ja_JP"
        }
    }

    var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    /// True when the active script is Thai (stacked vowels and tone marks need extra vertical breathing room).
    var isThai: Bool {
        self == .th
    }

    /// Extra line spacing applied when rendering Thai text so upper/lower vowels and tone marks are not clipped.
    var lineSpacing: CGFloat {
        isThai ? 4 : 0
    }

    /// Resolve a user preference (plus device preferred languages when `.system`) into a concrete language.
    static func resolve(
        preference: TVDisplayPreferences.LanguagePreference,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> TVLanguage {
        switch preference {
        case .en: return .en
        case .th: return .th
        case .ja: return .ja
        case .system:
            for tag in preferredLanguages {
                let lower = tag.lowercased()
                if lower.hasPrefix("th") { return .th }
                if lower.hasPrefix("ja") { return .ja }
                if lower.hasPrefix("en") { return .en }
            }
            return .en
        }
    }
}

/// Pure localisation lookup backed by `TVStringsTable` (generated from the web translation tables).
enum TVLocalization {
    static func table(for language: TVLanguage) -> [String: String] {
        switch language {
        case .en: return TVStringsTable.en
        case .th: return TVStringsTable.th
        case .ja: return TVStringsTable.ja
        }
    }

    /// Look up a translated string for `key`. Falls back to English, then `fallback` (if non-empty), then `key`.
    static func t(_ key: String, language: TVLanguage, fallback: String = "") -> String {
        if let value = table(for: language)[key] {
            return value
        }
        if language != .en, let enValue = TVStringsTable.en[key] {
            return enValue
        }
        return fallback.isEmpty ? key : fallback
    }

    /// Look up a translated string and interpolate `{{param}}` placeholders.
    static func tf(_ key: String, _ params: [String: String], language: TVLanguage, fallback: String = "") -> String {
        var result = t(key, language: language, fallback: fallback)
        for (name, value) in params {
            result = result.replacingOccurrences(of: "{{\(name)}}", with: value)
        }
        return result
    }
}

// MARK: - SwiftUI Environment

private struct TVLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: TVLanguage = .en
}

extension EnvironmentValues {
    var tvLanguage: TVLanguage {
        get { self[TVLanguageEnvironmentKey.self] }
        set { self[TVLanguageEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// Apply generous line spacing for Thai script so stacked vowels and tone marks never clip.
    func tvThaiTypography(_ language: TVLanguage) -> some View {
        lineSpacing(language.lineSpacing)
    }
}
