import SwiftUI

/// Page chrome tokens, the native copy of `clients/tv-web/web/src/styles/page-layout.css` (docs/design/page-layout.md,
/// row 13.804). Phone values; the web's tablet values clamp to the same 44 pt control.
enum PlayarrPageTokens {
    /// `--page-control-height`: Back, the period arrows and the icon action tiles.
    static let controlHeight: CGFloat = 44
    /// `--mobile-page-gutter`.
    static let gutter: CGFloat = 16
    /// Header top is `--mobile-top-inset` + 2 pt (`--page-header-top`).
    @MainActor static var headerTop: CGFloat { WM.topInset + 2 }
    /// `--page-body-top` on a phone: where the page body starts, below the header.
    static func bodyTop(topInset: CGFloat) -> CGFloat { topInset + 72 }

    /// Top of the 116 pt empty-state disc on a phone. The web centres it between the page body top and
    /// `--mobile-bottom-clearance` (the 58 pt bar, its offset and one gutter). `above` is the height of any content before it.
    static func emptyStateTop(screenHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat, above: CGFloat = 0) -> CGFloat {
        let top = bodyTop(topInset: topInset) + above
        let bottom = screenHeight - (58 + bottomInset + gutter)
        return max(top, (top + bottom - 116) / 2)
    }
}

/// The one Back button: a round `controlHeight` circle (owner decision Q10). Every page uses this view, never a
/// hand-sized `WMHeaderCircleButton` arrow; `PageChromeSourceGuardTests` fails the build otherwise.
struct PlayarrBackButton: View {
    var label = "Back to Home"
    var role = "link"
    let action: () -> Void

    var body: some View {
        WMHeaderCircleButton(
            width: PlayarrPageTokens.controlHeight,
            height: PlayarrPageTokens.controlHeight,
            glyph: "\u{2190}",
            weight: 400, // the web Back arrow is a plain button glyph, not 720
            role: role,
            name: label,
            action: action
        )
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isLink)
    }
}
