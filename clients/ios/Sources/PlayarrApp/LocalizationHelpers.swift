import Foundation
import PlayarrKit
import SwiftUI

extension View {
    /// Adds extra line spacing when the active language is Thai so stacked vowels and
    /// tone marks do not clip or collide on multi-line text.
    func playarrThaiLineSpacing(_ localization: PlayarrLocalizationStore, bonus: CGFloat = 4) -> some View {
        lineSpacing(localization.resolvedLanguage.needsTallLineHeight ? bonus : 0)
    }

    /// Ensures text-heavy rows and pills can grow vertically for Thai stacked marks
    /// instead of clipping at a tight fixed height.
    func playarrFlexibleVertical(_ localization: PlayarrLocalizationStore) -> some View {
        modifier(PlayarrThaiFlexibleHeightModifier(isThai: localization.resolvedLanguage.needsTallLineHeight))
    }
}

private struct PlayarrThaiFlexibleHeightModifier: ViewModifier {
    let isThai: Bool

    func body(content: Content) -> some View {
        if isThai {
            content.fixedSize(horizontal: false, vertical: true)
        } else {
            content
        }
    }
}

enum PlayarrLocalizedFormatting {
    static func date(
        _ date: Date,
        locale: Locale,
        dateStyle: DateFormatter.Style = .medium,
        timeStyle: DateFormatter.Style = .none
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = dateStyle
        formatter.timeStyle = timeStyle
        return formatter.string(from: date)
    }

    static func formattedDate(
        _ date: Date,
        locale: Locale,
        format: String,
        timeZone: TimeZone? = TimeZone(identifier: "UTC")
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    static func number(_ value: Int, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    @MainActor
    static func languageOptionLabel(
        _ preference: PlayarrLanguagePreference,
        localization: PlayarrLocalizationStore
    ) -> String {
        switch preference {
        case .system:
            return localization.t("settings.language.optionSystem", fallback: "Auto")
        case .en:
            return PlayarrResolvedLanguage.en.nativeDisplayName
        case .th:
            return PlayarrResolvedLanguage.th.nativeDisplayName
        case .ja:
            return PlayarrResolvedLanguage.ja.nativeDisplayName
        }
    }
}
