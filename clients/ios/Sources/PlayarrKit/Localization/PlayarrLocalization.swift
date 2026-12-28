import Combine
import Foundation

/// User-selected app language preference, persisted under `playarr.language`.
public enum PlayarrLanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case en
    case th
    case ja

    public static let defaultsKey = "playarr.language"
    /// Legacy key used by older iOS views before `PlayarrLocalizationStore` existed.
    public static let legacyDefaultsKey = "com.playarr.ios.language"

    public var id: String { rawValue }

    /// Native display label for explicit languages, or `Auto` for system default.
    public var nativeDisplayName: String {
        switch self {
        case .system: "Auto"
        case .en: "English"
        case .th: "ไทย"
        case .ja: "日本語"
        }
    }

    /// Resolves this preference against the device's preferred language identifiers.
    public func resolve(preferredLanguages: [String] = Locale.preferredLanguages) -> PlayarrResolvedLanguage {
        switch self {
        case .en: return .en
        case .th: return .th
        case .ja: return .ja
        case .system:
            for identifier in preferredLanguages {
                if let match = PlayarrResolvedLanguage.from(localeIdentifier: identifier) {
                    return match
                }
            }
            return .en
        }
    }

    /// Loads a stored preference from `UserDefaults`, falling back to the legacy key when unset.
    public static func load(from userDefaults: UserDefaults) -> PlayarrLanguagePreference {
        if let raw = userDefaults.string(forKey: defaultsKey),
           let parsed = PlayarrLanguagePreference(rawValue: raw) {
            return parsed
        }
        if let legacy = userDefaults.string(forKey: legacyDefaultsKey),
           let parsed = PlayarrLanguagePreference(rawValue: legacy) {
            return parsed
        }
        return .system
    }
}

/// Concrete resolved language backed by the generated Playarr string tables.
public enum PlayarrResolvedLanguage: String, CaseIterable, Identifiable, Sendable {
    case en
    case th
    case ja

    public var id: String { rawValue }

    /// Foundation locale identifier (`en_GB`, `th_TH`, `ja_JP`).
    public var localeIdentifier: String {
        switch self {
        case .en: "en_GB"
        case .th: "th_TH"
        case .ja: "ja_JP"
        }
    }

    /// BCP-47 language tag (`en-GB`, `th-TH`, `ja-JP`).
    public var bcp47Tag: String {
        switch self {
        case .en: "en-GB"
        case .th: "th-TH"
        case .ja: "ja-JP"
        }
    }

    /// `Locale` configured for formatting dates, times, and numbers.
    public var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    /// Native display name shown in language pickers.
    public var nativeDisplayName: String {
        switch self {
        case .en: "English"
        case .th: "ไทย"
        case .ja: "日本語"
        }
    }

    /// Whether stacked vowels and tone marks benefit from slightly taller line spacing.
    public var needsTallLineHeight: Bool {
        self == .th
    }

    /// Maps a BCP-47 or underscore locale identifier to a supported language, or `nil`.
    public static func from(localeIdentifier identifier: String) -> PlayarrResolvedLanguage? {
        let base = identifier
            .split(whereSeparator: { $0 == "-" || $0 == "_" })
            .first
            .map { String($0).lowercased() } ?? ""
        return PlayarrResolvedLanguage(rawValue: base)
    }
}

/// Shared localisation state injected at the root of `PlayarrApp`.
/// Changes to `preference` publish immediately so every SwiftUI view updates live without restart.
@MainActor
public final class PlayarrLocalizationStore: ObservableObject {
    @Published public var preference: PlayarrLanguagePreference {
        didSet {
            guard preference != oldValue else { return }
            persist(preference)
        }
    }

    private let userDefaults: UserDefaults
    private let preferredLanguagesProvider: () -> [String]

    public init(
        userDefaults: UserDefaults = .standard,
        preferredLanguagesProvider: @escaping () -> [String] = { Locale.preferredLanguages }
    ) {
        self.userDefaults = userDefaults
        self.preferredLanguagesProvider = preferredLanguagesProvider
        self.preference = PlayarrLanguagePreference.load(from: userDefaults)
    }

    /// Active resolved language after applying system fallback when `preference == .system`.
    public var resolvedLanguage: PlayarrResolvedLanguage {
        preference.resolve(preferredLanguages: preferredLanguagesProvider())
    }

    /// Language resolved from the device's `Locale.preferredLanguages`, independent of any override.
    public var detectedLanguage: PlayarrResolvedLanguage {
        PlayarrLanguagePreference.system.resolve(preferredLanguages: preferredLanguagesProvider())
    }

    /// Display name of `detectedLanguage` formatted in the active `locale` (for "Playarr detected …").
    public var detectedLanguageName: String {
        locale.localizedString(forLanguageCode: detectedLanguage.rawValue) ?? detectedLanguage.nativeDisplayName
    }

    /// Gregorian first weekday (1 = Sunday ... 7 = Saturday) matching the active `locale`.
    public var calendarFirstWeekday: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.firstWeekday
    }

    /// Locale matching the resolved language (`en_GB`, `th_TH`, or `ja_JP`).
    public var locale: Locale {
        resolvedLanguage.locale
    }

    /// Locale identifier (`en_GB`, `th_TH`, or `ja_JP`).
    public var localeIdentifier: String {
        resolvedLanguage.localeIdentifier
    }

    /// Rail language code expected by `/api/v1/home/rails`.
    public var railLanguage: String {
        resolvedLanguage.rawValue
    }

    /// Looks up a translation key in the resolved language, falling back to English,
    /// then to `fallback` (or `key` if `fallback` is empty).
    public func t(_ key: String, fallback: String = "") -> String {
        if let value = PlayarrStrings.value(for: key, language: resolvedLanguage) {
            return value
        }
        if resolvedLanguage != .en,
           let english = PlayarrStrings.value(for: key, language: .en) {
            return english
        }
        return fallback.isEmpty ? key : fallback
    }

    /// Looks up a translation key and replaces `{{param}}` placeholders with values from `params`.
    public func tf(_ key: String, _ params: [String: String], fallback: String = "") -> String {
        var result = t(key, fallback: fallback)
        for (name, value) in params {
            result = result.replacingOccurrences(of: "{{\(name)}}", with: value)
        }
        return result
    }

    private func persist(_ preference: PlayarrLanguagePreference) {
        userDefaults.set(preference.rawValue, forKey: PlayarrLanguagePreference.defaultsKey)
        userDefaults.set(preference.rawValue, forKey: PlayarrLanguagePreference.legacyDefaultsKey)
    }
}
