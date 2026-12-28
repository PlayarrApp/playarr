import PlayarrKit
import SwiftUI

/// Opens Who's watching; the production shell provides it.
struct TVOpenProfilesKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openProfiles: () -> Void {
        get { self[TVOpenProfilesKey.self] }
        set { self[TVOpenProfilesKey.self] = newValue }
    }
}

/// Full-stage state shown instead of the app while the household blocks the profile
/// (web `HouseholdBlockedScreen`): the profile cannot watch outside its schedule or past its budget.
struct TVHouseholdBlockedView: View {
    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @Environment(\.openProfiles) private var openProfiles

    private var block: HouseholdBlockState {
        environment.householdBlock ?? .outsideSchedule(until: nil)
    }

    private var titleText: String {
        switch block {
        case .budgetExhausted:
            return displayPreferences.t("household.blocked.budgetTitle", fallback: HouseholdCopy.title(for: block))
        case .outsideSchedule:
            return displayPreferences.t("household.blocked.scheduleTitle", fallback: HouseholdCopy.title(for: block))
        }
    }

    private var descriptionText: String {
        let formattedUntil = HouseholdFormat.instant(block.until, locale: displayPreferences.locale)
        switch block {
        case .budgetExhausted:
            if let formattedUntil {
                return displayPreferences.tf("household.blocked.budgetDescription", ["time": formattedUntil], fallback: HouseholdCopy.description(for: block, formattedUntil: formattedUntil))
            }
            return displayPreferences.t("household.blocked.budgetDescriptionNoTime", fallback: HouseholdCopy.description(for: block, formattedUntil: nil))
        case .outsideSchedule:
            if let formattedUntil {
                return displayPreferences.tf("household.blocked.scheduleDescription", ["time": formattedUntil], fallback: HouseholdCopy.description(for: block, formattedUntil: formattedUntil))
            }
            return displayPreferences.t("household.blocked.scheduleDescriptionNoTime", fallback: HouseholdCopy.description(for: block, formattedUntil: nil))
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            DesignTokens.Color.backgroundBase.ignoresSafeArea()
            // `.tv-empty-state-art`: a 164 disc with the "details" graphic.
            Circle()
                .fill(DesignTokens.Color.backgroundInputDisabled.opacity(0.54))
                .overlay(Circle().stroke(DesignTokens.Color.borderDefault.opacity(0.5), lineWidth: 1))
                .placed(x: 736.1, y: 129.6, w: 164, h: 164)
            TVDetailsGraphic()
                .stroke(DesignTokens.Color.brandPrimary, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(width: 70, height: 46.7)
                .placed(x: 783.1, y: 188.3, w: 70, h: 46.7)
            Text(titleText)
                .font(TVTheme.font(size: 22.08, css: TVWeb.emptyStateWeight))
                .tracking(-0.44)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: titleText, size: 22.08, weight: Int(TVWeb.emptyStateWeight), color: DesignTokens.Color.textPrimary, tracking: -0.44)
                .placed(x: 942.1, y: 183.4, w: 360, h: 33.1)
            Text(descriptionText)
                .font(TVTheme.font(size: 10.75, weight: .regular))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: descriptionText, size: 10.75, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                .placed(x: 942.1, y: 223.7, w: 360, h: 32.2)
            Button {
                Task { await environment.askGuardianForMoreTime() }
            } label: {
                actionPill(displayPreferences.t("household.blocked.askGuardian", fallback: HouseholdCopy.askGuardian), width: 300.7)
            }
            .buttonStyle(.plain)
            .disabled(environment.householdRequestState == .sending || environment.householdRequestState == .sent)
            .placed(x: 721.1, y: 313.6, w: 300.7, h: 50)
            Button {
                openProfiles()
            } label: {
                actionPill(displayPreferences.t("household.blocked.switchProfile", fallback: HouseholdCopy.switchProfile), width: 165.2)
            }
            .buttonStyle(.plain)
            .placed(x: 1033.8, y: 313.6, w: 165.2, h: 50)
            if environment.householdRequestState == .sent {
                Text(displayPreferences.t("household.blocked.requestSent", fallback: HouseholdCopy.requestSent))
                    .font(TVTheme.font(size: 13, weight: .regular))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .placed(x: 721.1, y: 382, w: 600, h: 24)
            } else if environment.householdRequestState == .failed {
                Text(HouseholdCopy.requestFailed)
                    .font(TVTheme.font(size: 13, weight: .regular))
                    .foregroundStyle(DesignTokens.Color.brandPrimary)
                    .placed(x: 721.1, y: 382, w: 600, h: 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
    }

    private func actionPill(_ label: String, width: CGFloat) -> some View {
        Text(label)
            .font(TVTheme.font(size: 19.2, weight: .regular))
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .parityLayout(text: label, size: 19.2, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textPrimary)
            .frame(width: width, height: 50)
            .overlay(Capsule().stroke(DesignTokens.Color.textPrimary, lineWidth: 1.5))
    }
}

/// "N min left" warning badge shown in the last hour of a budget or schedule window.
struct TVHouseholdRemainingBadge: View {
    @Environment(\.tvLanguage) private var language
    let minutes: Int

    var body: some View {
        Text(TVLocalization.tf("household.remaining", ["minutes": String(minutes)], language: language, fallback: HouseholdCopy.remaining(minutes: minutes)))
            .font(TVTheme.font(size: 13, weight: .semibold))
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(DesignTokens.Color.backgroundInputDisabled.opacity(0.9), in: Capsule())
            .overlay(Capsule().stroke(DesignTokens.Color.borderDefault, lineWidth: 1))
            .allowsHitTesting(false)
    }
}

/// Web `TvEmptyState` "details" graphic (48 x 32 view box): a card with text lines and a dot.
struct TVDetailsGraphic: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 48
        let sy = rect.height / 32
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 7 * sx, y: rect.minY + 5 * sy, width: 34 * sx, height: 22 * sy),
            cornerSize: CGSize(width: 3 * sx, height: 3 * sy)
        )
        path.move(to: p(13, 12)); path.addLine(to: p(27, 12))
        path.move(to: p(13, 17)); path.addLine(to: p(33, 17))
        path.move(to: p(13, 22)); path.addLine(to: p(25, 22))
        path.addEllipse(in: CGRect(x: rect.minX + 33 * sx, y: rect.minY + 9 * sy, width: 4 * sx, height: 4 * sy))
        return path
    }
}
