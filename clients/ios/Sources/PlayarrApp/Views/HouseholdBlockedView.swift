import PlayarrKit
import SwiftUI

/// Full-screen "not available right now" state shown while the server
/// reports the profile outside its schedule or out of daily watch time.
struct HouseholdBlockedView: View {
    @EnvironmentObject private var localization: PlayarrLocalizationStore
    let block: HouseholdBlockState
    let requestState: HouseholdViewModel.RequestState
    let onAskGuardian: () -> Void
    let onSwitchProfile: () -> Void

    /// Web mobile "not available" empty state: icon medallion with the copy to
    /// its right, then two outlined pill buttons (numbers from the web layout).
    var body: some View {
        ZStack(alignment: .topLeading) {
            WMPageFill()
            WMEmptyStateRow(
                title: HouseholdCopy.title(for: block),
                description: HouseholdCopy.description(for: block, formattedUntil: HouseholdFormat.instant(block.until)),
                lines: 1
            )
            .offset(x: 52, y: 101)
            outlinedButton(localization.t("household.blocked.askGuardian", fallback: HouseholdCopy.askGuardian), width: 254, action: onAskGuardian)
                .disabled(requestState == .sending || requestState == .sent)
                .offset(x: 68, y: 237)
            outlinedButton(localization.t("household.blocked.switchProfile", fallback: HouseholdCopy.switchProfile), width: 146, action: onSwitchProfile)
                .offset(x: 122, y: 297)
            switch requestState {
            case .sent:
                note(localization.t("household.blocked.requestSent", fallback: HouseholdCopy.requestSent), color: WM.inkSoft).offset(x: 66, y: 357)
            case .failed:
                note(HouseholdCopy.requestFailed, color: PlayarrStyle.danger).offset(x: 66, y: 357)
            case .idle, .sending:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topLeading) {
            // Behind the content so its 660 pt size never widens the layout.
            RadialGradient(
                colors: [WM.pink.opacity(0.05), WM.pink.opacity(0)],
                center: .center, startRadius: 0, endRadius: 330
            )
            .frame(width: 660, height: 660)
            .offset(x: -35, y: 20)
            .allowsHitTesting(false)
        }
        .background(WMPageFill())
        .accessibilityElement(children: .contain)
    }

    private func outlinedButton(_ title: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .wm(16, color: WM.ink, text: title)
                .foregroundStyle(WM.ink)
                .frame(width: width, height: 48)
                .overlay(Capsule().strokeBorder(WM.ink.opacity(0.9), lineWidth: 1))
        }
        .parityButtonStyle(.plain)
    }

    private func note(_ text: String, color: Color) -> some View {
        Text(text)
            .wm(9, color: color, text: text)
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
            .frame(width: 258, alignment: .leading)
    }
}

/// "N min left" pill for the last hour of a budget or schedule window.
struct HouseholdRemainingBadge: View {
    let minutes: Int

    var body: some View {
        Text(HouseholdCopy.remaining(minutes: minutes))
            .font(.caption.weight(.semibold))
            .foregroundStyle(PlayarrStyle.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(PlayarrStyle.surfaceStrong.opacity(0.92), in: Capsule())
            .overlay { Capsule().stroke(PlayarrStyle.line, lineWidth: 1) }
            .padding(.top, 8)
    }
}
