import Observation
import SwiftUI

/// Theme + language preferences matching web `theme.tsx` / `LanguageProvider`
/// (`playarr-theme` / `playarr-language` localStorage). Used by the pairing
/// stage chrome (`TvStageChrome` on web) so the gate has the same controls.
@MainActor
@Observable
final class TVDisplayPreferences {
    enum ThemePreference: String, CaseIterable, Identifiable {
        case system
        case light
        case dark

        var id: String { rawValue }

        var menuLabel: String {
            switch self {
            case .system: return "System"
            case .light: return "Light"
            case .dark: return "Dark"
            }
        }
    }

    enum LanguagePreference: String, CaseIterable, Identifiable {
        case system
        case en
        case ja
        case th

        var id: String { rawValue }

        var menuLabel: String {
            switch self {
            case .system: return "Auto"
            case .en: return "English"
            case .ja: return "日本語"
            case .th: return "ไทย"
            }
        }
    }

    enum ResolvedTheme {
        case light
        case dark
    }

    /// Web Settings > Appearance > Artwork size (`playarr-artwork-size`): one size for all artwork. Small adds a column
    /// to every card grid and rail, large removes one.
    enum ArtworkSize: String, CaseIterable {
        case small, medium, large
        var columnStep: Int { self == .small ? 1 : self == .large ? -1 : 0 }
    }

    private static let artworkSizeKey = "com.playarr.playarr.tvos.artworkSize"

    var artworkSize: ArtworkSize {
        didSet { defaults.set(artworkSize.rawValue, forKey: Self.artworkSizeKey) }
    }

    /// Web `--card-w` at 1920x1080 (`TVWeb.cardWidth`): the rail minus its padding, split into 3 + step columns.
    var cardWidth: CGFloat { TVWeb.cardWidth(columns: 3 + artworkSize.columnStep) }

    var cardColumns: Int { 3 + artworkSize.columnStep }

    private static let homeCoversKey = "com.playarr.playarr.tvos.homeCovers"

    /// Web Settings > Appearance > Home screen artwork (`playarr-home-view`): portrait covers instead of wide thumbnails on Home.
    /// A launch argument `-com.playarr.playarr.tvos.homeCovers YES` sets it for a capture.
    var homeCovers: Bool {
        didSet { defaults.set(homeCovers, forKey: Self.homeCoversKey) }
    }

    /// Web `--card-w-cover` at 1920x1080: 5 + step columns with 19.2 gaps (2:3 art).
    var coverCardWidth: CGFloat { TVWeb.cardWidthCover(columns: 5 + artworkSize.columnStep) }

    private static let themeKey = "com.playarr.playarr.tvos.theme"
    private static let languageKey = "com.playarr.playarr.tvos.language"

    private let defaults: UserDefaults

    var themePreference: ThemePreference {
        didSet { defaults.set(themePreference.rawValue, forKey: Self.themeKey) }
    }

    var languagePreference: LanguagePreference {
        didSet { defaults.set(languagePreference.rawValue, forKey: Self.languageKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        artworkSize = defaults.string(forKey: Self.artworkSizeKey).flatMap(ArtworkSize.init(rawValue:)) ?? .medium
        homeCovers = defaults.bool(forKey: Self.homeCoversKey)
        if let raw = defaults.string(forKey: Self.themeKey),
           let value = ThemePreference(rawValue: raw) {
            themePreference = value
        } else {
            themePreference = .system
        }
        if let raw = defaults.string(forKey: Self.languageKey),
           let value = LanguagePreference(rawValue: raw) {
            languagePreference = value
        } else {
            languagePreference = .system
        }
    }

    var resolvedTheme: ResolvedTheme {
        switch themePreference {
        case .light: return .light
        case .dark: return .dark
        case .system:
            // tvOS has no reliable “system light” for living-room TVs; default
            // dark like the web TV surface when preference is System.
            return .dark
        }
    }

    var colorScheme: ColorScheme {
        resolvedTheme == .light ? .light : .dark
    }

    /// Trigger caption: shows preference name (System / Light / Dark), matching
    /// the web ThemeDropdown trigger.
    var themeTriggerLabel: String {
        switch themePreference {
        case .system: return t("components.themeDropdown.optionSystem", fallback: "System")
        case .light: return t("components.themeDropdown.optionLight", fallback: "Light")
        case .dark: return t("components.themeDropdown.optionDark", fallback: "Dark")
        }
    }

    /// Trigger caption: Auto / English / 日本語 / ไทย.
    var languageTriggerLabel: String {
        switch languagePreference {
        case .system: return t("settings.language.optionSystem", fallback: "Auto")
        case .en: return "English"
        case .ja: return "日本語"
        case .th: return "ไทย"
        }
    }

    /// Resolved UI language (`en`, `th`, or `ja`) honoring `.system` via `Locale.preferredLanguages`.
    var resolvedLanguage: TVLanguage {
        TVLanguage.resolve(preference: languagePreference)
    }

    /// BCP 47 locale for date/time/number formatters (`en_GB`, `th_TH`, or `ja_JP`).
    var locale: Locale {
        resolvedLanguage.locale
    }

    /// True when the resolved UI language is Thai.
    var isThai: Bool {
        resolvedLanguage.isThai
    }

    /// Look up a localised string in the currently selected language.
    func t(_ key: String, fallback: String = "") -> String {
        TVLocalization.t(key, language: resolvedLanguage, fallback: fallback)
    }

    /// Look up a localised string with `{{param}}` interpolation in the currently selected language.
    func tf(_ key: String, _ params: [String: String], fallback: String = "") -> String {
        TVLocalization.tf(key, params, language: resolvedLanguage, fallback: fallback)
    }
}

/// Web auth stage wash — measured from `.login-profile-page` / `.profiles-page`.
enum TVAuthBackgroundStyle {
    /// `.login-profile-page`: `circle 900px at 50% 50%` → transparent 100%.
    case login
    /// `.profiles-page`: `circle at 50% 48%` → transparent 34%.
    case profiles
}

/// Full-bleed auth backdrop matching web layered gradients 1:1 @ 1920×1080.
struct TVAuthStageBackground: View {
    let palette: TVAuthPalette
    var style: TVAuthBackgroundStyle = .login

    var body: some View {
        GeometryReader { geo in
            // Scale fixed CSS px radii with the design canvas height.
            let scale = geo.size.height / DesignTokens.Shell.canvasHeight
            // Farthest-corner radius for percentage-based CSS radials.
            let farthestCorner = hypot(geo.size.width / 2, geo.size.height / 2)

            ZStack {
                // CSS: linear-gradient(145deg, var(--surface), var(--bg) 72%)
                LinearGradient(
                    stops: [
                        .init(color: palette.surface, location: 0),
                        .init(color: palette.bg, location: 0.72),
                        .init(color: palette.bg, location: 1),
                    ],
                    // 145° clockwise from up ≈ down-right on screen.
                    startPoint: UnitPoint(x: 0.18, y: 0.0),
                    endPoint: UnitPoint(x: 0.82, y: 1.0)
                )

                // Rose glow — login uses a fixed 900 CSS-px radius; profiles
                // uses farthest-corner with a 34% transparency stop.
                switch style {
                case .login:
                    // `radial-gradient(circle 900px at 50% 50%, #cf3157 13%, transparent 100%)`
                    RadialGradient(
                        colors: [
                            palette.brandPink.opacity(0.13),
                            Color.clear,
                        ],
                        center: UnitPoint(x: 0.50, y: 0.50),
                        startRadius: 0,
                        endRadius: 900 * scale
                    )
                case .profiles:
                    // `radial-gradient(circle at 50% 48%, #cf3157 13%, transparent 34%)`
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: palette.brandPink.opacity(0.13), location: 0),
                            .init(color: Color.clear, location: 0.34),
                            .init(color: Color.clear, location: 1),
                        ]),
                        center: UnitPoint(x: 0.50, y: 0.48),
                        startRadius: 0,
                        endRadius: farthestCorner
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Auth stage palette that flips with `TVDisplayPreferences.resolvedTheme`
/// (web `:root` light vs `[data-theme="dark"]`).
struct TVAuthPalette {
    let bg: Color
    let surface: Color
    let surfaceStrong: Color
    let ink: Color
    let inkSoft: Color
    let inkMuted: Color
    let lineStrong: Color
    /// Web `--accent`. Dark auth: #dfdcdd (near-white). Light: #675961.
    let accent: Color
    /// Web `--on-accent` (text on primary buttons). Dark: #211d21. Light: #fff.
    let onAccent: Color
    let brandPink: Color
    /// Web `--brand-ink`: the kicker colour (#821e36 light, #eaa6b6 dark).
    var brandInk: Color { isDark ? Color(red: 0xea / 255, green: 0xa6 / 255, blue: 0xb6 / 255) : Color(red: 0x82 / 255, green: 0x1e / 255, blue: 0x36 / 255) }
    let danger: Color
    let isDark: Bool

    static func forTheme(_ theme: TVDisplayPreferences.ResolvedTheme) -> TVAuthPalette {
        switch theme {
        case .dark:
            return TVAuthPalette(
                bg: DesignTokens.Stage.bg,
                surface: DesignTokens.Stage.surface,
                surfaceStrong: DesignTokens.Stage.surfaceStrong,
                ink: DesignTokens.Stage.ink,
                inkSoft: DesignTokens.Stage.inkSoft,
                inkMuted: DesignTokens.Stage.inkMuted,
                lineStrong: Color(red: 0xdf / 255, green: 0xdc / 255, blue: 0xdd / 255).opacity(0.23),
                accent: Color(red: 0xdf / 255, green: 0xdc / 255, blue: 0xdd / 255),
                onAccent: Color(red: 0x21 / 255, green: 0x1d / 255, blue: 0x21 / 255),
                brandPink: DesignTokens.Stage.brandPink,
                danger: DesignTokens.Stage.danger,
                isDark: true
            )
        case .light:
            // Web light `:root` on /login/qr.
            return TVAuthPalette(
                bg: Color(red: 0xf5 / 255, green: 0xf3 / 255, blue: 0xf2 / 255),
                surface: Color(red: 0xfb / 255, green: 0xfa / 255, blue: 0xf9 / 255),
                surfaceStrong: Color.white,
                ink: Color(red: 0x38 / 255, green: 0x26 / 255, blue: 0x21 / 255),
                inkSoft: Color(red: 0x44 / 255, green: 0x3a / 255, blue: 0x40 / 255),
                inkMuted: Color(red: 0x4d / 255, green: 0x42 / 255, blue: 0x48 / 255),
                lineStrong: Color(red: 0x38 / 255, green: 0x26 / 255, blue: 0x21 / 255).opacity(0.28),
                accent: Color(red: 0x67 / 255, green: 0x59 / 255, blue: 0x61 / 255),
                onAccent: Color.white,
                brandPink: DesignTokens.Stage.brandPink,
                danger: Color(red: 0xa8 / 255, green: 0x46 / 255, blue: 0x4c / 255),
                isDark: false
            )
        }
    }
}
