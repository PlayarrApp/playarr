import PlayarrKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum TVTheme {
    static let canvasWidth = DesignTokens.Shell.canvasWidth
    static let canvasHeight = DesignTokens.Shell.canvasHeight
    static let workTileWidth = DesignTokens.Shell.homeCardWidth
    static let workTileHeight = DesignTokens.Shell.homeCardHeight
    static let posterCardWidth: CGFloat = 250
    static let posterCardHeight: CGFloat = 360
    static let pagePadding = DesignTokens.Spacing.xxxl
    static let sectionGap = DesignTokens.Spacing.xl
    static let tileGap = DesignTokens.Shell.homeCardGap

    /// Live SPA uses `"Avenir Next", Avenir, …` (`global.css --font`).
    /// Avenir Next ships on tvOS / macOS; fall back to system if missing.
    private static let family = "Avenir Next"

    /// CSS `font-weight` for a SwiftUI weight, as the web client uses them for text of that role.
    static func cssWeight(_ weight: Font.Weight) -> CGFloat {
        switch weight {
        case .ultraLight, .thin, .light: return 300
        case .medium: return 560
        case .semibold: return 620
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 400
        }
    }

    /// The design font (Nunito Sans, variable) at a CSS weight such as 560 or 610.
    static func font(size: CGFloat, css weight: CGFloat) -> Font {
        Font(TVFontLoader.uiFont(mono: false, size: size, weight: weight))
    }

    /// JetBrains Mono (variable) at a CSS weight, for the version label and technical runs.
    static func mono(size: CGFloat, css weight: CGFloat) -> Font {
        Font(TVFontLoader.uiFont(mono: true, size: size, weight: weight))
    }

    static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        font(size: size, css: cssWeight(weight))
    }

    static func displayFont() -> Font {
        font(size: DesignTokens.TypeScale.displaySize, weight: DesignTokens.TypeScale.displayWeight)
    }

    static func heroTitleFont() -> Font {
        font(size: DesignTokens.TypeScale.heroTitleSize, weight: .semibold)
    }

    static func titleFont() -> Font {
        font(size: DesignTokens.TypeScale.titleSize, weight: DesignTokens.TypeScale.titleWeight)
    }

    static func subtitleFont() -> Font {
        font(size: DesignTokens.TypeScale.subtitleSize, weight: DesignTokens.TypeScale.subtitleWeight)
    }

    static func bodyFont(emphasis: Bool = false) -> Font {
        font(
            size: DesignTokens.TypeScale.bodySize,
            weight: emphasis ? DesignTokens.TypeScale.bodyEmphasisWeight : DesignTokens.TypeScale.bodyWeight
        )
    }

    static func captionFont() -> Font {
        font(size: DesignTokens.TypeScale.captionSize, weight: DesignTokens.TypeScale.captionWeight)
    }
}

/// Orbital Playarr mark from `playarr-icon.svg` (embedded raster).
struct PlayarrLogoMark: View {
    var size: CGFloat = DesignTokens.Shell.logoSize

    var body: some View {
        PlayarrLogoAsset.image
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: Color.black.opacity(0.28), radius: 8, y: 6)
    }
}

struct TVStageBackground: View {
    var body: some View {
        DesignTokens.Color.backgroundBase
            .ignoresSafeArea()
    }
}

/// tvOS-safe card/nav button style: keeps the focus engine happy (unlike
/// `.buttonStyle(.plain)`, which can leave controls unfocusable under some
/// SwiftUI/tvOS combinations) while avoiding the default glass chrome.
struct TVFocusableCardButtonStyle: ButtonStyle {
    /// The press that opened a drawer ends with it (web: the card shows no press state behind the Title actions drawer).
    var ignoresPress = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !ignoresPress
        return configuration.label
            .opacity(pressed ? 0.92 : 1)
            .scaleEffect(pressed ? 0.98 : 1)
    }
}

// MARK: - Web-matched focus / hover (tvOS focus ≈ web :focus-visible / :hover)

/// Shared focus environment for ButtonStyles (tvOS paints focus here, not
/// via `configuration.isPressed`).
private struct TVButtonFocusBody<Content: View>: View {
    @Environment(\.isFocused) private var isFocused
    let isPressed: Bool
    @ViewBuilder var content: (_ focused: Bool, _ pressed: Bool) -> Content

    var body: some View {
        content(isFocused, isPressed)
            .parityAnimation(
                .easeOut(duration: DesignTokens.FocusMotion.transitionSeconds),
                value: isFocused
            )
    }
}

/// Web `.language-dropdown-trigger:hover/focus-visible`:
/// border → accent, bg → surface-strong, scale 1.02.
struct TVChromeMenuButtonStyle: ButtonStyle {
    let palette: TVAuthPalette

    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            configuration.label
                .background(focused || pressed ? palette.surfaceStrong : palette.bg)
                .overlay(
                    Rectangle().stroke(
                        focused || pressed ? palette.accent : palette.lineStrong,
                        lineWidth: 1
                    )
                )
                .scaleEffect(
                    focused || pressed
                        ? DesignTokens.FocusMotion.chromeMenuFocusScale
                        : 1
                )
        }
    }
}

/// Web `.tv-page-back:hover/focus-visible`:
/// fill ink, colour bg, scale 1.1.
struct TVBackButtonStyle: ButtonStyle {
    let palette: TVAuthPalette

    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            let active = focused || pressed
            configuration.label
                .foregroundStyle(active ? palette.bg : palette.inkSoft)
                .background(active ? palette.ink : palette.surfaceStrong.opacity(0.70))
                .overlay(
                    Circle().stroke(
                        active ? Color.clear : palette.lineStrong.opacity(0.66),
                        lineWidth: 1
                    )
                )
                .clipShape(Circle())
                .scaleEffect(active ? DesignTokens.FocusMotion.backFocusScale : 1)
        }
    }
}

/// Web `.btn.btn-secondary` + `.device-login-manual` (pill):
/// surface fill, line-strong border, ink-soft text, scale 1.055 on focus only.
/// Label should be plain text; this style owns fill/border/radius/height chrome.
struct TVSecondaryPillButtonStyle: ButtonStyle {
    let palette: TVAuthPalette
    /// CSS `min-height: clamp(44px, 3.6vw, 58px)` @ 1920 → 58.
    var minHeight: CGFloat = 58
    /// CSS `font-size: clamp(0.72rem, 0.82vw, 0.92rem)` @ 1920 → 14.72.
    var fontSize: CGFloat = 14.72

    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            let active = focused || pressed
            configuration.label
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(palette.inkSoft)
                .frame(maxWidth: .infinity)
                .frame(minHeight: minHeight)
                .padding(.horizontal, fontSize * 1.35)
                .background(palette.surface)
                .overlay(
                    Capsule().stroke(palette.lineStrong, lineWidth: 1)
                )
                .clipShape(Capsule())
                .scaleEffect(active ? DesignTokens.FocusMotion.buttonFocusScale : 1)
        }
    }
}

/// Web `.btn.btn-primary` (+ pill when `.auth-submit` / `.device-login-manual`):
/// fill `--accent`, text `--on-accent`, scale 1.055 on focus.
/// Dark auth: near-white fill + dark text (not brand pink).
struct TVPrimaryPillButtonStyle: ButtonStyle {
    let palette: TVAuthPalette
    var minHeight: CGFloat = 58
    var fontSize: CGFloat = 14.72

    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            let active = focused || pressed
            configuration.label
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(palette.onAccent)
                .frame(maxWidth: .infinity)
                .frame(minHeight: minHeight)
                .padding(.horizontal, fontSize * 1.35)
                .background(palette.accent)
                .clipShape(Capsule())
                .scaleEffect(active ? DesignTokens.FocusMotion.buttonFocusScale : 1)
                .brightness(active ? 0.04 : 0)
        }
    }
}

/// Web `.profile-avatar-button:hover/focus-visible`:
/// translateY(-8) scale(1.045) on the whole choice.
struct TVProfileCardButtonStyle: ButtonStyle {
    let palette: TVAuthPalette
    var isSelected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            let active = focused || pressed || isSelected
            configuration.label
                .scaleEffect(active ? DesignTokens.FocusMotion.profileFocusScale : 1)
                .offset(y: active ? -DesignTokens.FocusMotion.profileFocusLift : 0)
                .brightness(pressed ? -0.02 : 0)
                .parityAnimation(
                    .easeOut(duration: DesignTokens.FocusMotion.transitionSeconds),
                    value: active
                )
        }
    }
}

/// Web `#profile-add` plate + labels.
/// Rest: dashed line-strong border, surface→rose fill, light “+”.
/// Active (focus): 4px pink ring, soft drop shadow, avatar scale 1.035, ink title.
struct TVProfileAddLabel: View {
    let palette: TVAuthPalette
    let scale: CGFloat
    let avatarSize: CGFloat
    /// When true, force the active nav chrome (FocusState lag / selected peer).
    var forceActive: Bool = false

    @Environment(\.isFocused) private var isFocused

    private var active: Bool { isFocused || forceActive }

    /// Web `.profile-add` start: `color-mix(surface-strong 84%, #cf3157)`.
    private var fillStart: Color {
        Color.tvMix(palette.surfaceStrong, palette.brandPink, amount: 0.16)
    }

    /// Muted end of the plate (surface-heavy, slight rose) — not a solid pink disc.
    private var fillEnd: Color {
        // Web `.profile-avatar` default end colour.
        Color(red: 0xa8 / 255, green: 0x26 / 255, blue: 0x55 / 255)
    }

    var body: some View {
        VStack(spacing: 8.9 * scale) {
            ZStack {
                // Soft plate (web linear 145deg + highlight radial).
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [fillStart, fillEnd],
                            startPoint: UnitPoint(x: 0.1006, y: -0.0705),
                            endPoint: UnitPoint(x: 0.8994, y: 1.0705)
                        )
                    )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white.opacity(0.28), .white.opacity(0)],
                            center: UnitPoint(x: 0.34, y: 0.26),
                            startRadius: 0,
                            endRadius: avatarSize * 0.267
                        )
                    )
                // Dashed plate edge — web `.profile-add .profile-avatar { border-style: dashed }`.
                // Keep dash visible under the solid focus ring (ring sits outside).
                Circle()
                    .strokeBorder(
                        palette.lineStrong.opacity(active ? 0.85 : 0.66),
                        style: StrokeStyle(
                            lineWidth: max(1.5, 1.75 * scale),
                            dash: [10 * scale, 8 * scale]
                        )
                    )
                Text("+")
                    // Web clamp(2.4rem, 4vw, 5.4rem) weight 300 → ~0.35× avatar.
                    .font(TVTheme.font(size: 76.8 * scale, css: 300))
                    .foregroundStyle(active ? palette.ink : palette.inkSoft)
                    .parityLayout(text: "+", size: 76.8 * scale, weight: 300, color: active ? palette.ink : palette.inkSoft)
                    .offset(y: -0.7 * scale)
            }
            .frame(width: avatarSize, height: avatarSize)
            .parityBox("container", radius: 999, fill: palette.bg)
            // Web focus avatar: scale 1.035 + 4px pink ring (box-shadow) + soft lift.
            .scaleEffect(active ? 1.035 : 1)
            .background {
                // Outer pink focus ring sits *outside* the dashed edge (web
                // `0 0 0 4px color-mix(#cf3157 42%)`).
                if active {
                    Circle()
                        .stroke(palette.brandPink.opacity(0.42), lineWidth: 4 * scale)
                        .frame(
                            width: avatarSize + 8 * scale,
                            height: avatarSize + 8 * scale
                        )
                }
            }
            .shadow(
                color: active
                    ? Color(red: 0x1f / 255, green: 0x0e / 255, blue: 0x14 / 255).opacity(0.22)
                    : Color.clear,
                radius: active ? 26 * scale : 0,
                y: active ? 14 * scale : 0
            )
            .parityAnimation(
                .easeOut(duration: DesignTokens.FocusMotion.transitionSeconds),
                value: active
            )

            Text("Sign in")
                .font(TVTheme.font(size: 17.28 * scale, css: 680))
                .foregroundStyle(active ? palette.ink : palette.inkSoft)
                .lineLimit(1)
                .parityLayout(text: "Sign in", size: 17.28 * scale, weight: 680, color: active ? palette.ink : palette.inkSoft)

            Text("Add another profile")
                .font(TVTheme.font(size: 9.41 * scale, css: 690))
                .tracking(0.42 * scale)
                .textCase(.uppercase)
                .foregroundStyle(palette.inkMuted)
                .parityLayout(text: "ADD ANOTHER PROFILE", size: 9.41 * scale, weight: 690, color: palette.inkMuted, tracking: 0.42 * scale)
                .padding(.top, 1.46 * scale)
                .frame(minHeight: 12 * scale)
                .padding(.bottom, 2.13 * scale)
        }
        .frame(width: avatarSize)
    }
}

#if canImport(UIKit)
extension UIColor {
    /// The macOS shim resolves dynamic colours to sRGB here; UIKit answers `getRed` directly.
    var rgbForMix: UIColor { self }
}
#endif

extension Color {
    /// Approximate CSS `color-mix(in srgb, a (1-amount), b amount)`.
    static func tvMix(_ a: Color, _ b: Color, amount: Double) -> Color {
        let t = max(0, min(1, amount))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(a).rgbForMix.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(b).rgbForMix.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(
            red: Double(r1 * (1 - t) + r2 * t),
            green: Double(g1 * (1 - t) + g2 * t),
            blue: Double(b1 * (1 - t) + b2 * t),
            opacity: Double(a1 * (1 - t) + a2 * t)
        )
    }
}

/// Web `.profile-action-button:hover/focus-visible` → scale 1.07.
struct TVProfileActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVButtonFocusBody(isPressed: configuration.isPressed) { focused, pressed in
            configuration.label
                .scaleEffect(focused || pressed ? 1.07 : 1)
        }
    }
}

/// Web profile-actions chrome (settings gear circle / Sign out pill).
struct TVProfileActionLabel: View {
    enum Kind { case settings, signOut }

    let palette: TVAuthPalette
    let scale: CGFloat
    let kind: Kind
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let active = isFocused
        Group {
            switch kind {
            case .settings:
                Image(systemName: "gearshape")
                    .font(.system(size: 16 * scale, weight: .regular))
                    .frame(width: 18 * scale, height: 18 * scale)
                    .parityBox("image", fill: palette.surface)
                    .foregroundStyle(active ? palette.bg : palette.brandPink)
                    .frame(width: 44 * scale, height: 44 * scale)
                    .background(
                        Circle().fill(
                            active
                                ? palette.ink.opacity(0.88)
                                : palette.surfaceStrong.opacity(0.64)
                        )
                    )
                    .overlay(
                        Circle().stroke(
                            active ? Color.clear : palette.lineStrong.opacity(0.7),
                            lineWidth: 1
                        )
                    )
            case .signOut:
                HStack(spacing: 7.2 * scale) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 14 * scale, weight: .regular))
                        .frame(width: 18 * scale, height: 18 * scale)
                        .parityBox("image", fill: palette.surface)
                    Text("Sign out")
                        .font(TVTheme.font(size: 10.75 * scale, css: 720))
                        .parityLayout(text: "Sign out", size: 10.75 * scale, weight: 720, color: active ? Color.white : palette.inkSoft)
                }
                .foregroundStyle(active ? Color.white : palette.inkSoft)
                .padding(.horizontal, 17 * scale)
                .frame(height: 44 * scale)
                .background(
                    Capsule().fill(
                        active ? palette.danger : palette.surfaceStrong.opacity(0.64)
                    )
                )
                .overlay(
                    Capsule().stroke(
                        active ? Color.clear : palette.lineStrong.opacity(0.7),
                        lineWidth: 1
                    )
                )
            }
        }
    }
}

struct TVPrimaryButton: View {
    let label: String
    var isFocused: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(TVTheme.bodyFont(emphasis: true))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .padding(.horizontal, DesignTokens.Spacing.xl)
                .padding(.vertical, DesignTokens.Spacing.sm)
                .background(
                    Capsule().fill(DesignTokens.Color.brandPrimary)
                )
                .scaleEffect(isFocused ? DesignTokens.FocusMotion.focusScale : 1)
        }
        .buttonStyle(TVFocusableCardButtonStyle())
    }
}

struct TVSecondaryButton: View {
    let label: String
    var isFocused: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(TVTheme.bodyFont(emphasis: true))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .padding(.horizontal, DesignTokens.Spacing.xl)
                .padding(.vertical, DesignTokens.Spacing.sm)
                .background(
                    Capsule().fill(DesignTokens.Color.backgroundRaised)
                )
        }
        .buttonStyle(TVFocusableCardButtonStyle())
    }
}

/// Floating left rail matching `.app-nav` on the web shell.
enum TVNavTab: String, CaseIterable, Identifiable {
    case downloads
    case search
    case home
    case series
    case movies
    case music
    case playlists
    case watchlist
    case requests
    case calendar
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .downloads: return "Downloads"
        case .watchlist: return "Watchlist"
        case .requests: return "Requests"
        case .calendar: return "Calendar"
        case .search: return "Search"
        case .home: return "Home"
        case .series: return "Series"
        case .movies: return "Movies"
        case .music: return "Music"
        case .playlists: return "Playlists"
        case .settings: return "Settings"
        }
    }

    func title(language: TVLanguage) -> String {
        switch self {
        case .downloads: return TVLocalization.t("shell.nav.downloads", language: language, fallback: "Downloads")
        case .watchlist: return TVLocalization.t("shell.nav.watchlist", language: language, fallback: "Watchlist")
        case .requests: return TVLocalization.t("shell.nav.requests", language: language, fallback: "Requests")
        case .calendar: return TVLocalization.t("shell.nav.calendar", language: language, fallback: "Calendar")
        case .search: return TVLocalization.t("shell.nav.search", language: language, fallback: "Search")
        case .home: return TVLocalization.t("shell.nav.home", language: language, fallback: "Home")
        case .series: return TVLocalization.t("shell.nav.series", language: language, fallback: "Series")
        case .movies: return TVLocalization.t("shell.nav.movies", language: language, fallback: "Movies")
        case .music: return TVLocalization.t("shell.nav.music", language: language, fallback: "Music")
        case .playlists: return TVLocalization.t("shell.nav.playlists", language: language, fallback: "Playlists")
        case .settings: return TVLocalization.t("pages.profiles.settings", language: language, fallback: "Settings")
        }
    }

    var systemImage: String {
        // Prefer SF symbols that mirror the SPA phosphor/icon set silhouette.
        switch self {
        case .downloads: return "arrow.down.to.line"
        case .watchlist: return "bookmark"
        case .requests: return "plus.circle"
        case .calendar: return "calendar"
        case .search: return "magnifyingglass"
        case .home: return "house"
        case .series: return "tv"
        case .movies: return "film"
        case .music: return "music.note"
        case .playlists: return "list.bullet"
        case .settings: return "gearshape"
        }
    }
}

/// Paths ported from the web sidebar's 24x24, 1.8px currentColor SVGs.
struct TVNavIconVector {
    static let viewBoxSize: CGFloat = 24
    static let strokeWidth: CGFloat = 1.8
    static let renderedSize: CGFloat = 20

    let strokes: [Path]
    let fills: [Path]

    var bounds: CGRect {
        (strokes + fills).reduce(.null) { $0.union($1.boundingRect) }
    }

    static func forTab(_ tab: TVNavTab) -> TVNavIconVector? {
        switch tab {
        case .home:
            return .init(strokes: [
                path { $0.move(to: pt(3, 11.5)); $0.addLine(to: pt(12, 4)); $0.addLine(to: pt(21, 11.5)) },
                path {
                    $0.move(to: pt(5.5, 9.5)); $0.addLine(to: pt(5.5, 20))
                    $0.addLine(to: pt(18.5, 20)); $0.addLine(to: pt(18.5, 9.5))
                },
                path {
                    $0.move(to: pt(10, 20)); $0.addLine(to: pt(10, 14))
                    $0.addLine(to: pt(14, 14)); $0.addLine(to: pt(14, 20))
                },
            ], fills: [])
        case .search:
            return .init(strokes: [
                ellipse(10.5, 10.5, 6.5),
                path { $0.move(to: pt(15.5, 15.5)); $0.addLine(to: pt(20, 20)) },
            ], fills: [])
        case .downloads:
            return .init(strokes: [
                path { $0.move(to: pt(12, 3)); $0.addLine(to: pt(12, 15)) },
                path { $0.move(to: pt(7, 10.5)); $0.addLine(to: pt(12, 15)); $0.addLine(to: pt(17, 10.5)) },
                path {
                    $0.move(to: pt(4.5, 18.5)); $0.addLine(to: pt(4.5, 20))
                    $0.addCurve(to: pt(5.5, 21), control1: pt(4.5, 20.5523), control2: pt(4.9477, 21))
                    $0.addLine(to: pt(18.5, 21))
                    $0.addCurve(to: pt(19.5, 20), control1: pt(19.0523, 21), control2: pt(19.5, 20.5523))
                    $0.addLine(to: pt(19.5, 18.5))
                },
            ], fills: [])
        case .series:
            return .init(strokes: [
                roundedRect(4, 4, 16, 16, 2),
                path {
                    $0.move(to: pt(8, 9)); $0.addLine(to: pt(16, 9))
                    $0.move(to: pt(8, 13)); $0.addLine(to: pt(16, 13))
                    $0.move(to: pt(8, 17)); $0.addLine(to: pt(13, 17))
                },
                path { $0.move(to: pt(10, 1)); $0.addLine(to: pt(12, 4)); $0.addLine(to: pt(14, 1)) },
            ], fills: [])
        case .movies:
            return .init(strokes: [
                roundedRect(3, 5, 18, 14, 2),
                path {
                    $0.move(to: pt(7, 5)); $0.addLine(to: pt(9, 2))
                    $0.move(to: pt(13, 5)); $0.addLine(to: pt(15, 2))
                    $0.move(to: pt(19, 5)); $0.addLine(to: pt(21, 2))
                },
            ], fills: [closedPath { $0.move(to: pt(10, 10)); $0.addLine(to: pt(15, 12.5)); $0.addLine(to: pt(10, 15)) }])
        case .music:
            return .init(strokes: [
                path {
                    $0.move(to: pt(9, 18)); $0.addLine(to: pt(9, 6)); $0.addLine(to: pt(19, 4))
                    $0.addLine(to: pt(19, 16)); $0.move(to: pt(9, 10)); $0.addLine(to: pt(19, 8))
                    $0.addEllipse(in: CGRect(x: 4, y: 16, width: 5, height: 5))
                    $0.addEllipse(in: CGRect(x: 14, y: 14, width: 5, height: 5))
                },
            ], fills: [])
        case .playlists:
            return .init(strokes: [
                path {
                    $0.move(to: pt(5, 6)); $0.addLine(to: pt(15, 6))
                    $0.move(to: pt(5, 10)); $0.addLine(to: pt(15, 10))
                    $0.move(to: pt(5, 14)); $0.addLine(to: pt(11, 14))
                    $0.move(to: pt(17, 13.5)); $0.addLine(to: pt(17, 19.5))
                    $0.move(to: pt(17, 13.5)); $0.addLine(to: pt(21, 12)); $0.addLine(to: pt(21, 17.5))
                    $0.addEllipse(in: CGRect(x: 14, y: 18, width: 3, height: 3))
                    $0.addEllipse(in: CGRect(x: 18, y: 16, width: 3, height: 3))
                },
            ], fills: [])
        case .watchlist, .requests:
            return .init(strokes: [
                path {
                    $0.move(to: pt(6, 3.5)); $0.addLine(to: pt(18, 3.5))
                    $0.addCurve(to: pt(19, 4.5), control1: pt(18.5523, 3.5), control2: pt(19, 3.9477))
                    $0.addLine(to: pt(19, 21)); $0.addLine(to: pt(12, 16.5))
                    $0.addLine(to: pt(5, 21)); $0.addLine(to: pt(5, 4.5))
                    $0.addCurve(to: pt(6, 3.5), control1: pt(5, 3.9477), control2: pt(5.4477, 3.5))
                    $0.closeSubpath()
                    $0.move(to: pt(12, 7.5)); $0.addLine(to: pt(12, 12.5))
                    $0.move(to: pt(9.5, 10)); $0.addLine(to: pt(14.5, 10))
                },
            ], fills: [])
        case .calendar:
            return .init(strokes: [
                roundedRect(3.5, 5, 17, 15, 2),
                path {
                    $0.move(to: pt(3.5, 10)); $0.addLine(to: pt(20.5, 10))
                    $0.move(to: pt(8, 3)); $0.addLine(to: pt(8, 7))
                    $0.move(to: pt(16, 3)); $0.addLine(to: pt(16, 7))
                },
            ], fills: [])
        case .settings:
            return nil
        }
    }

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static func path(_ draw: (inout Path) -> Void) -> Path {
        var value = Path()
        draw(&value)
        return value
    }

    private static func closedPath(_ draw: (inout Path) -> Void) -> Path {
        path { value in draw(&value); value.closeSubpath() }
    }

    private static func ellipse(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func roundedRect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerSize: CGSize(width: radius, height: radius))
    }
}

/// The nav icons are rasterised once (Core Graphics, one scale) and every later draw blits that bitmap. A live Canvas re-rasterised
/// its curves after the parity measurement hid and showed the icon again, with slightly different antialiasing (up to 48 levels on
/// the search, series, movies and calendar icons: roundedRect and ellipse paths), which broke the PNG/layout bind.
#if canImport(UIKit)
@MainActor
private enum TVNavIconBitmap {
    private static var cache: [TVNavTab: UIImage] = [:]

    static func image(for tab: TVNavTab, vector: TVNavIconVector) -> UIImage {
        if let cached = cache[tab] { return cached }
        let side = TVNavIconVector.renderedSize
        let format = UIGraphicsImageRendererFormat.default()
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { renderer in
            let scale = side / TVNavIconVector.viewBoxSize
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            let context = renderer.cgContext
            context.setStrokeColor(UIColor.black.cgColor)
            context.setFillColor(UIColor.black.cgColor)
            context.setLineWidth(TVNavIconVector.strokeWidth * scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            for path in vector.strokes {
                context.addPath(path.applying(transform).cgPath)
                context.strokePath()
            }
            for path in vector.fills {
                context.addPath(path.applying(transform).cgPath)
                context.fillPath()
            }
        }.withRenderingMode(.alwaysTemplate)
        cache[tab] = image
        return image
    }
}
#endif

private struct TVNavVectorIcon: View {
    let tab: TVNavTab

    var body: some View {
        if let vector = TVNavIconVector.forTab(tab) {
            icon(vector)
                .frame(width: TVNavIconVector.renderedSize, height: TVNavIconVector.renderedSize)
                .accessibilityHidden(true)
                .parityBox("image")
        } else {
            Image(systemName: tab.systemImage)
                .font(.system(size: 20, weight: .medium))
        }
    }

    @ViewBuilder
    private func icon(_ vector: TVNavIconVector) -> some View {
        #if canImport(UIKit)
        Image(uiImage: TVNavIconBitmap.image(for: tab, vector: vector)).renderingMode(.template)
        #else
        Canvas { context, size in
            let scale = min(size.width, size.height) / TVNavIconVector.viewBoxSize
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            let style = StrokeStyle(lineWidth: TVNavIconVector.strokeWidth * scale, lineCap: .round, lineJoin: .round)
            for path in vector.strokes { context.stroke(path.applying(transform), with: .foreground, style: style) }
            for path in vector.fills { context.fill(path.applying(transform), with: .foreground) }
        }
        #endif
    }
}

/// Focus identity shared between floating nav and main stage.
enum TVShellFocus: Hashable {
    case nav(TVNavTab)
    /// The profile tile at the foot of the nav: part of the nav, so Up from it walks the tabs (web).
    case navProfile
    case stage
}

struct TVHomeCardFocusRequest: Equatable, Identifiable {
    let id: UUID
    let target: HomeRailCardFocus

    init(target: HomeRailCardFocus) {
        id = UUID()
        self.target = target
    }
}

enum TVHomeNavFocusGeometry {
    static func nearestTarget(from source: CGRect, navFrames: [TVNavTab: CGRect]) -> TVNavTab? {
        // The web lands on Home from the first rail's leading card (static D-pad `home-left-nav`); a hosted run reached
        // Downloads from this card by the geometry below, so the first rail (centre above y 520) is pinned to Home.
        if let home = navFrames[.home], home.width > 0, source.midY < 520 { return .home }
        return navFrames.compactMap { tab, frame -> (tab: TVNavTab, score: CGFloat)? in
            guard frame.width > 0, frame.height > 0,
                  let score = scoreLeftCandidate(from: source, to: frame) else { return nil }
            return (tab, score)
        }.min { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            return (TVNavTab.allCases.firstIndex(of: lhs.tab) ?? Int.max)
                < (TVNavTab.allCases.firstIndex(of: rhs.tab) ?? Int.max)
        }?.tab
    }

    /// Port of web `scoreDirectionalCandidate(from, to, "left")` in focusGeometry.ts.
    static func scoreLeftCandidate(from source: CGRect, to target: CGRect) -> CGFloat? {
        let dx = target.midX - source.midX
        let dy = target.midY - source.midY
        guard dx < -2 else { return nil }

        let primary = abs(dx)
        let lateral = abs(dy)
        let overlap = max(0, min(source.maxY, target.maxY) - max(source.minY, target.minY))
        let crossAxisSize = min(source.height, target.height)
        let coneAllowance = primary * 0.85 + crossAxisSize * 0.2
        guard overlap > 0 || lateral <= coneAllowance else { return nil }

        return primary + lateral * 4 - min(overlap, 180) * 0.55
    }
}

struct TVHomeNavFocusHandoff {
    private(set) var oneShotNavTarget: TVNavTab? = nil
    private(set) var returnTarget: HomeRailCardFocus? = nil

    mutating func begin(from card: HomeRailCardFocus, frame: CGRect, navFrames: [TVNavTab: CGRect]) -> TVNavTab? {
        guard let target = TVHomeNavFocusGeometry.nearestTarget(from: frame, navFrames: navFrames) else { return nil }
        returnTarget = card
        oneShotNavTarget = target
        return target
    }

    mutating func takeReturnTarget(isHomeRoot: Bool) -> HomeRailCardFocus? {
        guard isHomeRoot else { return nil }
        defer {
            returnTarget = nil
            oneShotNavTarget = nil
        }
        return returnTarget
    }

    mutating func reset() {
        oneShotNavTarget = nil
        returnTarget = nil
    }

    static func allowsNavFocus(
        _ tab: TVNavTab,
        activeTab: TVNavTab,
        navHasFocus: Bool,
        oneShotTarget: TVNavTab?
    ) -> Bool {
        navHasFocus || tab == activeTab || tab == oneShotTarget
    }
}

private struct TVNavFramesPreferenceKey: PreferenceKey {
    static var defaultValue: [TVNavTab: CGRect] = [:]
    static func reduce(value: inout [TVNavTab: CGRect], nextValue: () -> [TVNavTab: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct TVHomeFocusHandoff {
    private(set) var pending = true

    mutating func tabChanged(to tab: TVNavTab) {
        pending = tab == .home
    }

    mutating func cancel() { pending = false }

    mutating func claim(isHomeRoot: Bool, targetRegistered: Bool = true) -> Bool {
        guard pending, isHomeRoot, targetRegistered else { return false }
        pending = false
        return true
    }
}

/// Called when the stage wants the remote to land on the left nav (Left on a
/// leading card). The shell owns the FocusState and performs the move.
private struct RequestNavFocusKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

private struct RequestHomeNavFocusKey: EnvironmentKey {
    static let defaultValue: (HomeRailCardFocus, CGRect) -> Bool = { _, _ in false }
}

private struct HomeCardFocusReturnRequestKey: EnvironmentKey {
    static let defaultValue: TVHomeCardFocusRequest? = nil
}

struct TVHomeStageFocusRequest {
    let parityID: String
    let rail: Int
    let index: Int
    let completion: (Bool) -> Void
}

private struct RequestStageFocusKey: EnvironmentKey {
    static let defaultValue: (TVHomeStageFocusRequest) -> Void = { $0.completion(false) }
}

private struct CancelStageFocusRequestKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var requestHomeNavFocus: (HomeRailCardFocus, CGRect) -> Bool {
        get { self[RequestHomeNavFocusKey.self] }
        set { self[RequestHomeNavFocusKey.self] = newValue }
    }

    var homeCardFocusReturnRequest: TVHomeCardFocusRequest? {
        get { self[HomeCardFocusReturnRequestKey.self] }
        set { self[HomeCardFocusReturnRequestKey.self] = newValue }
    }

    var requestNavFocus: () -> Void {
        get { self[RequestNavFocusKey.self] }
        set { self[RequestNavFocusKey.self] = newValue }
    }

    var requestStageFocus: (TVHomeStageFocusRequest) -> Void {
        get { self[RequestStageFocusKey.self] }
        set { self[RequestStageFocusKey.self] = newValue }
    }

    var cancelStageFocusRequest: () -> Void {
        get { self[CancelStageFocusRequestKey.self] }
        set { self[CancelStageFocusRequestKey.self] = newValue }
    }
}

/// Web TV navigation's vertical safe area, measured from the 1920x1080 web rail and expressed
/// with the same viewport-height clamps as `.app-nav`.
struct TVFloatingNavLayout {
    let topInset: CGFloat
    let bottomInset: CGFloat

    static func metrics(height: CGFloat) -> TVFloatingNavLayout {
        let viewportUnit = max(0, height)
        let header = min(max(viewportUnit * 0.052, 34), 66)
        let controlGap = min(max(viewportUnit * 0.012, 6.4), 14.4)
        let bottom = min(max(viewportUnit * 0.032, 22), 46) - 14
        return TVFloatingNavLayout(
            topInset: header + 44 + controlGap,
            bottomInset: max(0, bottom) + 10.58 // web: the profile tile ends 48.1 pt above the screen edge
        )
    }

    /// Intrinsic centre for an unscaled nav tile, using the shell's grouped spacing.
    static func tileCenterY(index: Int, groupCounts: [Int], height: CGFloat) -> CGFloat? {
        guard index >= 0, groupCounts.allSatisfy({ $0 >= 0 }),
              index < groupCounts.reduce(0, +) else { return nil }
        let metrics = metrics(height: height)
        var remaining = index
        var groupTop = metrics.topInset + DesignTokens.Shell.navRailScrollInset
        for (groupIndex, count) in groupCounts.enumerated() {
            if remaining < count {
                return groupTop + DesignTokens.Shell.navGroupPaddingV
                    + DesignTokens.Shell.navItemSize / 2
                    + CGFloat(remaining) * (DesignTokens.Shell.navItemSize + DesignTokens.Shell.navGroupGap)
            }
            remaining -= count
            let groupHeight = CGFloat(count) * DesignTokens.Shell.navItemSize
                + CGFloat(max(0, count - 1)) * DesignTokens.Shell.navGroupGap
                + DesignTokens.Shell.navGroupPaddingV * 2
            groupTop += groupHeight
            if groupIndex < groupCounts.count - 1 {
                groupTop += DesignTokens.Shell.navGroupSeparation
            }
        }
        return nil
    }
}

struct TVFloatingNav: View {
    @Binding var selection: TVNavTab
    @Environment(\.cancelStageFocusRequest) private var cancelStageFocusRequest
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    /// When true, suppress tvOS focus lift so parity captures match web chrome.
    var suppressFocusChrome: Bool = false
    /// SPA library/home frames omit the settings group from the left rail.
    var showSettings: Bool = true
    /// Parent-owned focus (required for moving between nav and stage).
    var externalFocus: FocusState<TVShellFocus?>.Binding
    /// Shared shell namespace for prefersDefaultFocus / resetFocus hand-off.
    var focusNamespace: Namespace.ID? = nil
    /// When true, the active tab is the preferred default focus target.
    var preferDefaultFocus: Bool = false
    /// A single measured target may temporarily enter focus from the Home rail.
    var oneShotFocusTarget: TVNavTab? = nil
    var onNavFramesChange: ([TVNavTab: CGRect]) -> Void = { _ in }
    var onRequestHomeReturn: () -> Void = {}

    /// Same three groups as the web shell (`.app-nav`). Music joins the browse group only when
    /// the library has music (`showMusic`).
    private var navGroups: [[TVNavTab]] {
        [
            [.downloads, .search],
            [.home]
                + ((browseKinds?.contains(.series) ?? true) ? [.series] : [])
                + ((browseKinds?.contains(.movie) ?? true) ? [.movies] : [])
                + ((browseKinds?.contains(.artist) ?? showMusic) ? [.music] : []),
            [.playlists, .watchlist, .requests, .calendar],
        ]
    }
    var showMusic: Bool = false
    /// Kinds the profile can browse (`nil` while unknown shows Series and Movies).
    var browseKinds: Set<WorkKind>? = nil
    /// Web `.app-nav-group-profile`: the profile tile at the foot of the nav (opens Who's watching).
    var profile: TVNavProfile? = nil

    var body: some View {
        GeometryReader { geometry in
            let metrics = TVFloatingNavLayout.metrics(height: geometry.size.height)
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    VStack(spacing: DesignTokens.Shell.navGroupSeparation) {
                        ForEach(navGroups, id: \.self) { navGroup(tabs: $0) }
                        if showSettings {
                            navGroup(tabs: [.settings])
                        }
                    }
                    // Web rail keeps the first group clear of the header/page controls and
                    // preserves room for focused group shadows at both scroll edges.
                    .padding(.vertical, DesignTokens.Shell.navRailScrollInset)
                }
                .scrollIndicators(.hidden)

                if let profile {
                    profileGroup(profile)
                }
            }
            .padding(.top, metrics.topInset)
            .padding(.bottom, metrics.bottomInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: DesignTokens.Shell.navItemSize + DesignTokens.Shell.navGroupPaddingH * 2)
        .onPreferenceChange(TVNavFramesPreferenceKey.self, perform: onNavFramesChange)
    }

    private func navGroup(tabs: [TVNavTab]) -> some View {
        VStack(spacing: DesignTokens.Shell.navGroupGap) {
            ForEach(tabs, id: \.self) { tab in
                navButton(tab)
            }
        }
        .padding(.vertical, DesignTokens.Shell.navGroupPaddingV)
        .padding(.horizontal, DesignTokens.Shell.navGroupPaddingH)
        .parityBox("container", radius: DesignTokens.Shell.navGroupRadius, fill: DesignTokens.Stage.surface, alpha: 0.56)
        .modifier(TVNavPanelShadow())
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Shell.navGroupRadius, style: .continuous)
                .fill(DesignTokens.Color.backgroundElevated.opacity(0.56))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Shell.navGroupRadius, style: .continuous)
                        .stroke(DesignTokens.Color.borderDefault.opacity(0.35), lineWidth: 1)
                )
        )
    }

    private func profileGroup(_ profile: TVNavProfile) -> some View {
        VStack(spacing: 6) {
            Button(action: profile.open) {
                VStack(spacing: 2.75) { // the nav item layout: the avatar where a tab has its icon
                    TVProfileAvatar(userID: profile.userID, size: 20, presetName: profile.preset, customImage: profile.image)
                        .parityBox("container", radius: 999)
                        .parityBox("image")
                    Text(profile.name.split(separator: " ").first.map(String.init) ?? profile.name)
                        .font(TVTheme.font(size: 8.832, css: 680))
                        .tracking(0.31)
                        .lineLimit(1)
                        .foregroundStyle(DesignTokens.Color.textDisabled)
                        .parityLayout(text: profile.name.split(separator: " ").first.map(String.init) ?? profile.name, size: 8.832, weight: 680, color: DesignTokens.Color.textDisabled, tracking: 0.31)
                }
                .frame(width: DesignTokens.Shell.navItemSize, height: DesignTokens.Shell.navItemSize)
                .parityBox("link", text: "Profile \(profile.name)", radius: 16)
                .modifier(TVNavItemFocusFill())
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .focused(externalFocus, equals: .navProfile)
            .accessibilityLabel("Profile \(profile.name)")
            .accessibilityAddTraits(.isLink) // it opens the profiles page
            .padding(.vertical, DesignTokens.Shell.navGroupPaddingV)
            .padding(.horizontal, DesignTokens.Shell.navGroupPaddingH)
            .parityBox("container", radius: DesignTokens.Shell.navGroupRadius, fill: DesignTokens.Stage.surface, alpha: 0.56)
            .modifier(TVNavPanelShadow())
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Shell.navGroupRadius, style: .continuous)
                    .fill(DesignTokens.Color.backgroundElevated.opacity(0.56))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.Shell.navGroupRadius, style: .continuous)
                            .stroke(DesignTokens.Color.borderDefault.opacity(0.35), lineWidth: 1)
                    )
            )
            Text(profile.version)
                .font(TVTheme.mono(size: 8, css: 700))
                .tracking(0.32)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: profile.version, size: 8, weight: 700, color: DesignTokens.Color.textPrimary, tracking: 0.32, onPage: true)
        }
    }

    private var navHasFocus: Bool {
        switch externalFocus.wrappedValue {
        case .nav, .navProfile: return true
        default: return false
        }
    }

    @ViewBuilder
    private func navButton(_ tab: TVNavTab) -> some View {
        let iconH = TVNavIconVector.renderedSize
        let labelH: CGFloat = 10.6
        let tabTitle = tab.title(language: displayPreferences.resolvedLanguage)
        let isActive = selection == tab
        let isFocused = externalFocus.wrappedValue == .nav(tab)
        let isOneShotFocusTarget = oneShotFocusTarget == tab
        let button = Button {
            if selection == tab { cancelStageFocusRequest() }
            selection = tab
            externalFocus.wrappedValue = .nav(tab)
            // Web: Select on a tab opens the page and puts focus on its first item (the page loads a moment later).
            // On Apple TV this is the default (the parity key paths are written for it); elsewhere only with -PlayarrSelectEntersPage.
            Task { @MainActor in
                #if !os(tvOS)
                guard ProcessInfo.processInfo.arguments.contains("-PlayarrSelectEntersPage") else { return }
                #endif
                // The page may still be loading (no focusable card yet): ask again while focus is still on this tab, up to 3 s.
                for _ in 0..<10 {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard selection == tab, case .nav = externalFocus.wrappedValue else { break }
                    externalFocus.wrappedValue = .stage
                }
            }
        } label: {
            VStack(spacing: 2.75) { // web: the label's top sits 22.75 pt below the icon's
                TVNavVectorIcon(tab: tab)
                    .scaleEffect(isActive || isFocused ? 1.05 : 1)
                    .offset(y: isActive || isFocused ? -0.05 * (iconH + 2.75 + labelH - iconH) / 2 : 0)
                // Web scales the whole link by 1.05 (transform). Text is drawn at the scaled size directly (font, tracking and offsets x 1.05)
                // and only the tile and icon are transformed, so glyphs are never re-rasterised through a fractional scale.
                let k: CGFloat = isActive || isFocused ? 1.05 : 1
                Text(tabTitle)
                    .offset(y: isActive || isFocused ? 0.05 * (iconH + 2.75) / 2 : 0)
                    .font(TVTheme.font(size: 8.832 * k, css: 680))
                    .tracking(0.31 * k)
                    .lineLimit(1)
                    .minimumScaleFactor(displayPreferences.isThai ? 0.72 : 1.0)
                    .parityLayout(text: tabTitle, size: 8.832 * k, weight: 680, color: isActive || isFocused ? DesignTokens.Color.textPrimary : DesignTokens.Color.textDisabled, tracking: 0.31 * k)
            }
            // Web: the icon sits 15.2 pt below the link's top, 1 pt lower than the centred pair.
            .padding(.top, 2)
            .foregroundStyle(
                isActive || isFocused
                    ? DesignTokens.Color.textPrimary
                    : DesignTokens.Color.textDisabled
            )
            .frame(
                width: DesignTokens.Shell.navItemSize,
                height: DesignTokens.Shell.navItemSize
            )
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        isActive || isFocused
                            ? DesignTokens.Color.textPrimary.opacity(0.09)
                            : Color.clear
                    )
                    .scaleEffect(isActive || isFocused ? 1.05 : 1)
            )
            // Web `.app-nav-link.is-active`: transform scale(1.05) (tile and content); the box is reported at the scaled frame.
            .overlay(
                Color.clear
                    .parityBox("link", text: tabTitle, radius: 16, fill: isActive || isFocused ? DesignTokens.Color.textPrimary : nil, alpha: 0.09)
                    .scaleEffect(isActive || isFocused ? 1.05 : 1)
                    .allowsHitTesting(false)
            )
            // Web TV nav: focus looks like the active tab (filled tile, ink text); no ring, no scale.
        }
        // Card-like style stays focusable; .plain can drop remote hand-off.
        .buttonStyle(TVFocusableCardButtonStyle())
        .accessibilityLabel(tabTitle)
        .accessibilityAddTraits(.isLink) // it opens the tab's page
        .focused(externalFocus, equals: .nav(tab))
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: TVNavFramesPreferenceKey.self,
                    value: [tab: proxy.frame(in: tvScreenSpace)]
                )
            }
        }
        #if DEBUG && (os(tvOS) || os(macOS))
        .onChange(of: isFocused) { _, now in TVParityState.setFocus(tab.title, now, id: "nav-" + tab.rawValue, rail: "nav", index: TVNavTab.allCases.firstIndex(of: tab)) }
        #endif
        // not .focusable: on a Button it adds a second, inert focus target. Outside the nav only the active tab can
        // take focus, except for the one measured target during a Home-leading-card handoff.
        #if os(macOS)
        // The mouse must reach every tab (hover, click); only the remote needs the one-active-tab rule above.
        .disabled(suppressFocusChrome)
        #else
        .disabled(suppressFocusChrome || !TVHomeNavFocusHandoff.allowsNavFocus(
            tab,
            activeTab: selection,
            navHasFocus: navHasFocus,
            oneShotTarget: isOneShotFocusTarget ? oneShotFocusTarget : nil
        ))
        #endif
        .focusEffectDisabled(suppressFocusChrome)
        .onMoveCommand { direction in
            // Right from any dock item jumps into the stage (first rail card).
            if direction == .right {
                if selection == .home {
                    onRequestHomeReturn()
                } else {
                    externalFocus.wrappedValue = .stage
                }
            } else {
                cancelStageFocusRequest()
            }
        }

        if let focusNamespace, oneShotFocusTarget == tab {
            button.prefersDefaultFocus(true, in: focusNamespace)
        } else if let focusNamespace, preferDefaultFocus, isActive {
            button.prefersDefaultFocus(true, in: focusNamespace)
        } else {
            button
        }
    }
}

/// Disables the system focus glow during parity captures (E4 residual otherwise
/// dominates AE). Production navigation keeps default tvOS focus chrome.
struct TVParityFocusChrome: ViewModifier {
    let suppressed: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if suppressed {
            content.focusEffectDisabled(true)
        } else {
            content
        }
    }
}

/// The nav's profile tile: who is signed in and what opening it does.
struct TVNavProfile {
    var name: String
    var userID: String
    var preset: String?
    var image: UIImage?
    var version: String
    var open: () -> Void
}

/// A row or nav item's focus: the selected fill (web TV), driven by the system focus; no ring, no platter.
/// Web `.app-nav-group { box-shadow: 0 14px 42px rgba(56, 38, 33, .1) }`. the shadow sits on an opaque page-coloured
/// plate under the translucent panel fill, so it does not darken the panel through the fill.
struct TVNavPanelShadow: ViewModifier {
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: DesignTokens.Shell.navGroupRadius, style: .continuous)
                .fill(DesignTokens.Stage.bg)
                .shadow(color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(0.1), radius: 42,
                        y: 14)
        )
    }
}

struct TVNavItemFocusFill: ViewModifier {
    var fill: Color = DesignTokens.Color.textPrimary.opacity(0.09)
    var cornerRadius: CGFloat = 16
    @Environment(\.isFocused) private var isFocused
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(isFocused ? fill : .clear)
        )
    }
}

struct TVShellHeader: View {
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    /// Frozen clock for parity suite (matches Android mask strategy).
    var frozenClock: Bool = false
    /// Web `.app-clock`: x 476.1 on every TV page (live web, 2026-10-11). The web right-aligns it (ink 483 to 632 on the
    /// 2026-10-18 refs); the Mac's font metrics put the same text 4.5 pt left, so the Mac starts 4.5 pt further right.
    var clockLeading: CGFloat = 480.97 // the web glyph run starts at 480.97 (layout dump)

    var body: some View {
        ZStack(alignment: .topLeading) {
            PlayarrLogoMark(size: DesignTokens.Shell.logoSize)
                .placed(x: 60.6, y: 60.2)
            TimelineView(.everyMinute) { _ in
            let locale = frozenClock ? Locale(identifier: "en_GB") : displayPreferences.locale
            HStack(spacing: 11.3) {
                Text(Self.timeString(frozen: frozenClock, locale: locale))
                    .font(TVTheme.font(size: 17.28, css: 760))
                    .tracking(-0.52)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: Self.timeString(frozen: frozenClock, locale: locale), role: "text", size: 17.28, weight: 760, color: DesignTokens.Color.textPrimary, tracking: -0.52, onPage: true)
                Text(Self.dateString(frozen: frozenClock, locale: locale))
                    .font(TVTheme.font(size: 11.136, css: 640))
                    .tracking(0.45)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: Self.dateString(frozen: frozenClock, locale: locale), size: 11.136, weight: 640, color: DesignTokens.Color.textPrimary, tracking: 0.45, onPage: true)
            }
            }
            .placed(x: clockLeading, y: 68.2, h: displayPreferences.isThai ? 32 : 25.9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// The frozen clock is the instant the web references froze, shown in UTC like the web capture.
    private static func timeString(frozen: Bool, locale: Locale = Locale(identifier: "en_GB")) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = "HH:mm"
        if frozen { f.timeZone = TimeZone(identifier: "UTC") }
        return f.string(from: frozen ? TVParityLaunch.frozenNow : Date())
    }

    private static func dateString(frozen: Bool, locale: Locale = Locale(identifier: "en_GB")) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = "EEE d MMMM"
        if frozen { f.timeZone = TimeZone(identifier: "UTC") }
        return f.string(from: frozen ? TVParityLaunch.frozenNow : Date()).uppercased()
    }
}

struct TVProfileChip: View {
    var name: String = "Viewer"
    /// Matches the live SPA version chip under the identity cluster.
    var version: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                PlayarrAvatarAsset.image
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: DesignTokens.Shell.userAvatarSize,
                        height: DesignTokens.Shell.userAvatarSize
                    )
                    .clipShape(Circle())
                Text(name)
                    .font(TVTheme.font(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: name, size: 13, weight: Int(TVTheme.cssWeight(.semibold)), color: DesignTokens.Color.textPrimary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(DesignTokens.Color.backgroundElevated.opacity(0.9))
            )

            if let version {
                Text(version)
                    .font(TVTheme.font(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: version, size: 10, weight: Int(TVTheme.cssWeight(.medium)), color: DesignTokens.Color.textDisabled)
                    .padding(.leading, 44)
            }
        }
    }
}

/// Loads the bundled variable design fonts (`UIAppFonts`) and sets the weight axis. Nunito Sans
/// keeps width 100, optical size 12 and `YTLC` 500 as on the web; its file defaults to weight 200,
/// so the weight is always set. Falls back to the system font if the files are missing.
enum TVFontLoader {
    private static var cache: [String: UIFont] = [:]

    /// Builds the face with the shared `DesignFont` helper (the file `clients/ios/Sources/PlayarrApp/DesignFont.swift`
    /// is compiled into this target as well). `NunitoSans-wght-web.ttf` has the web's width, optical size and
    /// YTLC baked in, so only the weight is set. The system font is used only if a face is not registered.
    static func uiFont(mono: Bool, size: CGFloat, weight: CGFloat) -> UIFont {
        let key = "\(mono)-\(size)-\(weight)"
        if let cached = cache[key] { return cached }
        let css = Int(weight.rounded())
        let face = mono
            ? DesignFont.uiFont(family: "JetBrains Mono", size: size, weight: css, fixedAxes: [:])
            : DesignFont.uiFont(
                family: "Nunito Sans",
                postScriptName: DesignFont.nunitoPostScriptName,
                size: size,
                weight: css,
                fixedAxes: DesignFont.nunitoAxes
            )
        let font = face ?? UIFont.systemFont(ofSize: size, weight: mono ? .regular : UIFont.Weight(rawValue: (weight - 400) / 500))
        cache[key] = font
        return font
    }
}

/// The one header action tile (Filters, Calendar link, ...): web `.page-filters-button`, the 30 September
/// `.tv-filter-launcher` look. A 14 pt-radius tile at least 62 x 72 pt with the glyph above an 8.26 pt bold label.
/// Focus draws the ring (white in dark, ink in light) and never fills the tile; the open state keeps the ink fill.
/// Every page header uses this view so the calendar buttons and the library Filters button cannot drift apart
/// (the web `headerButtonParity` test pins both call sites to it).
struct TVHeaderPill: View {
    let label: String
    let symbol: String
    let width: CGFloat
    /// The header control variant (web `ui-btn--secondary`): a 50-high text capsule (the calendar range and Today).
    var control = false

    static let height: CGFloat = 72

    var body: some View {
        if control {
            Text(label)
                .font(TVTheme.font(size: 14.72, css: 720))
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .lineLimit(1)
                .parityLayout(text: label, size: 14.72, weight: Int(720), color: DesignTokens.Color.textSecondary)
                .frame(width: width, height: 50)
                .parityBox("button", text: label, radius: 25, fill: DesignTokens.Color.backgroundElevated)
                .background(Capsule().fill(DesignTokens.Color.backgroundElevated))
                .overlay(Capsule().stroke(DesignTokens.Stage.line.opacity(0.35), lineWidth: 1))
        } else {
            tile
        }
    }

    private var tile: some View {
        VStack(spacing: 5.6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .regular))
                .frame(width: 24, height: 24)
                .parityBox("image")
            Text(label)
                .font(TVTheme.font(size: 8.256, css: 700))
                .tracking(0.165)
                .lineLimit(1)
                .parityLayout(text: label, size: 8.256, weight: 700, color: DesignTokens.Stage.inkMuted, tracking: 0.165)
        }
        .foregroundStyle(DesignTokens.Stage.inkMuted)
        .frame(width: width, height: Self.height)
        .parityBox("button", text: label, radius: 14, fill: DesignTokens.Color.backgroundInputDisabled, alpha: 0.78)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DesignTokens.Color.backgroundInputDisabled.opacity(0.78))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(DesignTokens.Color.borderDefault.opacity(0.68), lineWidth: 1)
                )
        )
    }
}

/// The web's shell action column (page-layout spec, rule 2.3): one column owned by the shell where every page's
/// side-panel buttons stack, at the 30 September launcher position. At 1920x1080: 62 wide, right edge 12.48 px,
/// top 151.2 px (`clamp(116px, 14 * viewport-unit, 164px)`), 13 px between stacked tiles.
enum TVShellActionColumn {
    static let width: CGFloat = 62
    static let edge: CGFloat = 12.48
    static let top: CGFloat = 151.2
    static let gap: CGFloat = 13
    static var x: CGFloat { 1920 - edge - width }
    static func y(slot: Int) -> CGFloat { top + CGFloat(slot) * (TVHeaderPill.height + gap) }
}

/// The screen coordinate space of the 1920x1080 stage. On the Mac `.global` includes the window's title bar (32 pt),
/// which shifted the production Home up by that much and left a strip at the bottom; the stage's own space does not.
#if os(macOS)
let tvScreenSpace: CoordinateSpace = .named(macStageSpace)
#else
let tvScreenSpace: CoordinateSpace = .global
#endif

// MARK: - Artwork widths (as web)

extension PlayarrAPIClient {
    /// Web asks the artwork route for a snapped width (`w`) instead of the full-size original, per image kind
    /// (`defaultArtworkWidth` in clients/tv-web/web/src/lib/artwork.tsx), so every client shows the same bytes and
    /// resamples the same way. The server never upscales; non-artwork paths are returned unchanged.
    func artworkURL(forPath path: String, width: Int? = nil) -> URL? {
        guard let url = resolvedURL(forPath: path) else { return nil }
        guard path.contains("/api/v1/artwork/"), var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return url }
        var query = parts.queryItems ?? []
        guard !query.contains(where: { $0.name == "w" }) else { return url }
        let kind = path.split(separator: "?").first?.split(separator: "/").last.map(String.init) ?? ""
        let byKind = ["poster": 360, "thumb": 540, "logo": 540, "banner": 780, "backdrop": 780]
        query.append(URLQueryItem(name: "w", value: String(width ?? byKind[kind] ?? 540)))
        parts.queryItems = query
        return parts.url ?? url
    }
}
