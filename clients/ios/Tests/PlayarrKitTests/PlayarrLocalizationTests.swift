import Foundation
import XCTest
@testable import PlayarrKit

final class PlayarrLocalizationTests: XCTestCase {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "com.playarr.ios.tests.localization.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    func testLanguagePreferenceResolutionForExplicitLanguages() {
        XCTAssertEqual(PlayarrLanguagePreference.en.resolve(preferredLanguages: ["th-TH"]), .en)
        XCTAssertEqual(PlayarrLanguagePreference.th.resolve(preferredLanguages: ["en-GB"]), .th)
        XCTAssertEqual(PlayarrLanguagePreference.ja.resolve(preferredLanguages: ["en-US"]), .ja)
    }

    func testSystemLanguageResolutionMatchesSupportedLocales() {
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: ["th-TH", "en-GB"]), .th)
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: ["ja_JP", "en-US"]), .ja)
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: ["en-GB"]), .en)
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: ["fr-FR", "th-TH"]), .th)
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: ["de-DE", "es-ES"]), .en)
        XCTAssertEqual(PlayarrLanguagePreference.system.resolve(preferredLanguages: []), .en)
    }

    func testResolvedLanguageLocaleIdentifiersAndDisplayNames() {
        XCTAssertEqual(PlayarrResolvedLanguage.en.localeIdentifier, "en_GB")
        XCTAssertEqual(PlayarrResolvedLanguage.th.localeIdentifier, "th_TH")
        XCTAssertEqual(PlayarrResolvedLanguage.ja.localeIdentifier, "ja_JP")

        XCTAssertEqual(PlayarrResolvedLanguage.en.bcp47Tag, "en-GB")
        XCTAssertEqual(PlayarrResolvedLanguage.th.bcp47Tag, "th-TH")
        XCTAssertEqual(PlayarrResolvedLanguage.ja.bcp47Tag, "ja-JP")

        XCTAssertEqual(PlayarrResolvedLanguage.en.locale.identifier, "en_GB")
        XCTAssertEqual(PlayarrResolvedLanguage.th.locale.identifier, "th_TH")
        XCTAssertEqual(PlayarrResolvedLanguage.ja.locale.identifier, "ja_JP")

        XCTAssertEqual(PlayarrResolvedLanguage.en.nativeDisplayName, "English")
        XCTAssertEqual(PlayarrResolvedLanguage.th.nativeDisplayName, "ไทย")
        XCTAssertEqual(PlayarrResolvedLanguage.ja.nativeDisplayName, "日本語")

        XCTAssertFalse(PlayarrResolvedLanguage.en.needsTallLineHeight)
        XCTAssertTrue(PlayarrResolvedLanguage.th.needsTallLineHeight)
        XCTAssertFalse(PlayarrResolvedLanguage.ja.needsTallLineHeight)
    }

    @MainActor
    func testStorePersistsPreferenceUnderCanonicalAndLegacyKeys() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PlayarrLocalizationStore(
            userDefaults: defaults,
            preferredLanguagesProvider: { ["en-GB"] }
        )
        XCTAssertEqual(store.preference, .system)
        XCTAssertEqual(store.resolvedLanguage, .en)

        store.preference = .th
        XCTAssertEqual(defaults.string(forKey: "playarr.language"), "th")
        XCTAssertEqual(defaults.string(forKey: "com.playarr.ios.language"), "th")
        XCTAssertEqual(store.resolvedLanguage, .th)
        XCTAssertEqual(store.localeIdentifier, "th_TH")
        XCTAssertEqual(store.railLanguage, "th")

        let reloaded = PlayarrLocalizationStore(
            userDefaults: defaults,
            preferredLanguagesProvider: { ["en-GB"] }
        )
        XCTAssertEqual(reloaded.preference, .th)
    }

    @MainActor
    func testStoreFallsBackToLegacyDefaultsKeyWhenCanonicalUnset() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set("ja", forKey: PlayarrLanguagePreference.legacyDefaultsKey)
        let store = PlayarrLocalizationStore(
            userDefaults: defaults,
            preferredLanguagesProvider: { ["en-GB"] }
        )
        XCTAssertEqual(store.preference, .ja)
        XCTAssertEqual(store.resolvedLanguage, .ja)
    }

    @MainActor
    func testInterpolationAndFallbackBehaviour() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PlayarrLocalizationStore(
            userDefaults: defaults,
            preferredLanguagesProvider: { ["en-GB"] }
        )
        store.preference = .en

        let hint = store.tf("settings.language.autoHint", ["language": "Thai"])
        XCTAssertTrue(hint.contains("Thai"), "Expected interpolated value in: \(hint)")
        XCTAssertFalse(hint.contains("{{language}}"))

        let missingWithFallback = store.t("nonexistent.key.for.test", fallback: "Fallback text")
        XCTAssertEqual(missingWithFallback, "Fallback text")

        let missingWithoutFallback = store.t("nonexistent.key.for.test")
        XCTAssertEqual(missingWithoutFallback, "nonexistent.key.for.test")

        let thaiAuto = store.t("settings.language.optionSystem")
        store.preference = .th
        let thaiValue = store.t("settings.language.optionSystem")
        XCTAssertFalse(thaiValue.isEmpty)
        XCTAssertNotEqual(thaiValue, "settings.language.optionSystem")
        XCTAssertFalse(thaiAuto.isEmpty)
    }

    func testGeneratedStringsCompleteForAllLanguages() {
        XCTAssertFalse(PlayarrStrings.allKeys.isEmpty)
        for key in PlayarrStrings.allKeys {
            for lang in PlayarrResolvedLanguage.allCases {
                let value = PlayarrStrings.value(for: key, language: lang)
                XCTAssertNotNil(value, "Missing \(lang.rawValue) translation for key '\(key)'")
            }
        }
    }

    @MainActor
    func testDetectedLanguageAndCalendarFirstWeekdayFollowPreferredLanguages() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let thaiStore = PlayarrLocalizationStore(
            userDefaults: defaults,
            preferredLanguagesProvider: { ["th-TH", "en-GB"] }
        )
        XCTAssertEqual(thaiStore.detectedLanguage, .th)
        XCTAssertEqual(thaiStore.resolvedLanguage, .th)
        XCTAssertEqual(thaiStore.detectedLanguageName, PlayarrResolvedLanguage.th.nativeDisplayName)
        XCTAssertEqual(thaiStore.calendarFirstWeekday, calendarFirstWeekday(language: "th", systemLanguage: "th"))

        thaiStore.preference = .en
        XCTAssertEqual(thaiStore.detectedLanguage, .th)
        XCTAssertEqual(thaiStore.resolvedLanguage, .en)
        XCTAssertEqual(thaiStore.calendarFirstWeekday, calendarFirstWeekday(language: "en", systemLanguage: "th"))
    }
}
