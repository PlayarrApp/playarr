import SwiftUI

struct TVSettingsView: View {
    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @State private var serverError: String?
    @State private var savingServer = false
    @State private var pairingTask: Task<Void, Never>?
    @State private var selectedSection = TVParityLaunch.liveSettingsSection ?? 0
    @FocusState private var focusedSection: Int?

    private var sections: [(number: String, title: String, description: String, width: CGFloat)] {
        [
            ("01", displayPreferences.t("settings.index.appearance.title", fallback: "Appearance"), displayPreferences.t("settings.index.appearance.description", fallback: "Choose this device's theme and home screen artwork."), 369.2),
            ("02", displayPreferences.t("settings.index.profileAvatar.title", fallback: "Profile avatar"), displayPreferences.t("settings.index.profileAvatar.description", fallback: "Choose how your profile appears on this device."), 334.4),
            ("03", displayPreferences.t("settings.index.language.title", fallback: "Language"), displayPreferences.t("settings.language.description", fallback: "Follow this device or keep a language fixed."), 303),
            ("04", displayPreferences.t("settings.index.player.title", fallback: "Player"), displayPreferences.t("settings.playerPreferences.description", fallback: "Choose how Playarr should start quality, subtitles and audio."), 436.7),
            ("05", displayPreferences.t("settings.index.server.title", fallback: "Server connection"), displayPreferences.t("settings.index.server.description", fallback: "Combine libraries from multiple servers in one Playarr interface."), 445.8),
            ("06", displayPreferences.t("settings.index.profileLock.title", fallback: "Profile lock"), displayPreferences.t("settings.index.profileLock.description", fallback: "Require a four-digit PIN before switching profiles."), 344),
            ("07", displayPreferences.t("settings.index.invite.title", fallback: "Invite a friend"), displayPreferences.t("settings.index.invite.description", fallback: "Ask your Playarr Server admin for one friend-invite QR code."), 416.8),
            ("08", displayPreferences.t("settings.index.requestLatency.title", fallback: "Request latency"), displayPreferences.t("settings.index.requestLatency.description", fallback: "Per-route HTTP request latency for admins."), 299.7),
            ("09", displayPreferences.t("settings.index.remote.title", fallback: "Phone remote"), displayPreferences.t("settings.index.remote.description", fallback: "Control this device from your phone, or control another device."), 449.8),
            ("10", displayPreferences.t("settings.index.yourData.title", fallback: "Your data"), displayPreferences.t("settings.index.yourData.description", fallback: "Export your watch progress, playlists and preferences, or import them from another Playarr Server."), 702.8),
            ("11", displayPreferences.t("pages.home.customise.title", fallback: "Customise Home"), displayPreferences.t("pages.home.customise.hint", fallback: "Choose which rails appear on Home and in what order."), 400),
        ]
    }

    /// macOS matches the static web refs (Parity worker B); tvOS keeps its own measured values.
    private func mac<T>(_ macOS: T, _ other: T) -> T {
        #if os(macOS)
        macOS
        #else
        other
        #endif
    }

    /// Web lists Request latency (08) for admins only; the device profile is not one. tvOS keeps the row.
    private var visibleSections: [Int] { sections.indices.filter { $0 != 7 } } // web: Request latency is admin-only

    var body: some View {
        @Bindable var environment = environment

        ZStack(alignment: .topLeading) {
            TVWebPageBase()
            // Web `.tv-library-grid-panel`: 65% frosted panel on the right.
            TVRailPanelGradient(width: 1248)

            // Web: the selected section is the page subtitle (shared small style), nothing else under the title.
            TVPageHeader(title: displayPreferences.t("settings.index.title", fallback: "Preferences"), detail: sections[selectedSection].title, backFocused: true, backName: displayPreferences.t("settings.index.documentTitle", fallback: "Settings"), backRole: "button")

            // `.settings-option` rows: x 153.6, y 162, 470 (tvOS 480.4) x 91.9, pitch 91.9.
            ForEach(Array(visibleSections.enumerated()), id: \.element) { row, index in
                let section = sections[index]
                let selected = selectedSection == index
                let top = 162 + CGFloat(row) * 91.9
                Button {
                    selectedSection = index
                } label: {
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .fill(selected ? DesignTokens.Color.backgroundRaised : Color.clear)
                            .frame(width: 470.41, height: 91.9)
                        Text(section.number)
                            .font(TVTheme.font(size: 9.92, css: 760))
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .parityLayout(text: section.number, size: 9.92, weight: 760, color: DesignTokens.Color.textPrimary)
                            .placed(x: 32, y: 25.1, w: 32, h: 18.4)
                        Text(section.title)
                            .font(TVTheme.font(size: 29.6, css: 480))
                            .tracking(-1.04)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(displayPreferences.isThai ? 0.78 : 1.0)
                            .parityLayout(text: section.title, size: 29.6, weight: 480, color: DesignTokens.Color.textPrimary, tracking: -1.04)
                            .placed(x: 92, y: 23.8, w: 307.6, h: displayPreferences.isThai ? 52 : 44.4)
                        Text("\u{2192}")
                            .font(TVTheme.font(size: 20.8, weight: .regular))
                            .foregroundStyle(selected ? DesignTokens.Color.textPrimary : DesignTokens.Color.textDisabled)
                            .parityLayout(text: "\u{2192}", size: 20.8, weight: 400, color: selected ? DesignTokens.Color.textPrimary : DesignTokens.Color.textDisabled)
                            .accessibilityHidden(true) // web: aria-hidden
                            .placed(x: selected ? 422.6 : 417.6, y: 30.3, w: 20.8, h: 31.2)
                    }
                    .frame(width: 470.41, height: 91.9, alignment: .topLeading)
                    .parityBox("link", text: "\(section.number) \(section.title)", fill: selected ? DesignTokens.Color.backgroundRaised : nil)
                    .modifier(TVNavItemFocusFill(fill: DesignTokens.Color.backgroundRaised, cornerRadius: 0))
                }
                // Web settings menu: the focused row gets the selected fill and opens its panel; no system platter.
                .buttonStyle(TVFocusableCardButtonStyle())
                .accessibilityLabel("\(section.number) \(section.title)")
                .accessibilityAddTraits(.isLink) // it opens the section
                .focused($focusedSection, equals: index)
                .disabled(TVParityLaunch.frozen) // not .focusable: on a Button it adds a second, inert focus target
                .focusEffectDisabled()
                .pinned(x: 153.59, y: top, w: 470.41, h: 91.9)
            }

            Color.clear.frame(width: 0, height: 0)
                .onChange(of: focusedSection) { _, index in if let index { selectedSection = index } }

            // Focus sections: Right from any row enters the panel even where no control sits level with the row.
            if selectedSection != 0, selectedSection != 4 || TVParityLaunch.frozen {
                TVSettingsPanel(section: selectedSection, menuFocused: focusedSection != nil)
                    .focusSection()
            }

            // Detail panel at x 773.8 (`.settings-detail-panel`).
            VStack(alignment: .leading, spacing: 22) {
                if selectedSection == 0 || (selectedSection == 4 && !TVParityLaunch.frozen) {
                    sectionDetail
                }
            }
            .frame(width: mac(1046, 995), alignment: .topLeading)
            .pinned(x: 773.8, y: selectedSection == 0 ? 0 : 210, w: 995, alignment: .topLeading)
            .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .onDisappear {
            pairingTask?.cancel()
            pairingTask = nil
        }
    }

    @ViewBuilder
    private var sectionDetail: some View {
        @Bindable var environment = environment
        switch selectedSection {
        case 0:
            ZStack(alignment: .topLeading) {
                let colourThemeTitle = displayPreferences.t("settings.appearance.colourThemeLabel", fallback: "Colour theme")
                Text(colourThemeTitle)
                    .font(TVTheme.font(size: 26.4, css: TVWeb.panelTitleWeight))
                    .tracking(-0.92)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: colourThemeTitle, role: "heading", size: 26.4, weight: Int(TVWeb.panelTitleWeight), color: DesignTokens.Color.textPrimary, tracking: -0.92)
                    .placed(x: 0, y: 210, w: 995, h: displayPreferences.isThai ? 48 : 39.6)
                choice([
                    displayPreferences.t("components.themeDropdown.optionSystem", fallback: "System"),
                    displayPreferences.t("components.themeDropdown.optionLight", fallback: "Light"),
                    displayPreferences.t("components.themeDropdown.optionDark", fallback: "Dark"),
                ], selected: displayPreferences.themePreference == .system ? 0 : (displayPreferences.themePreference == .light ? 1 : 2), widths: [342.08, 342.08, 342.08], y: 265.8) { index in
                    displayPreferences.themePreference = [.system, .light, .dark][index]
                }
                Rectangle()
                    .fill(DesignTokens.Color.borderDefault.opacity(0.35))
                    .frame(width: 1046, height: 1)
                    .offset(y: 352.5)
                let homeArtworkTitle = displayPreferences.t("settings.appearance.homeViewTitle", fallback: "Home screen artwork")
                let homeArtworkDesc = displayPreferences.t("settings.appearance.homeViewDescription", fallback: "Show portrait covers instead of wide media thumbnails on the home screen.")
                Text(homeArtworkTitle)
                    .font(TVTheme.font(size: 26.4, css: TVWeb.panelTitleWeight))
                    .tracking(-0.92)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: homeArtworkTitle, role: "heading", size: 26.4, weight: Int(TVWeb.panelTitleWeight), color: DesignTokens.Color.textPrimary, tracking: -0.92)
                    .placed(x: 0, y: 383.8, w: 995, h: displayPreferences.isThai ? 48 : 39.6)
                Text(homeArtworkDesc)
                    .font(TVTheme.font(size: 13.12, weight: .regular))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: homeArtworkDesc, size: 13.12, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                    .placed(x: 0, y: 429, w: 995, h: displayPreferences.isThai ? 28 : 20.3)
                choice([
                    displayPreferences.t("settings.appearance.homeViewThumbnail", fallback: "Thumbnails"),
                    displayPreferences.t("settings.appearance.homeViewCover", fallback: "Covers"),
                ], selected: displayPreferences.homeCovers ? 1 : 0, widths: [517.13, 517.13], y: 465.5) { index in
                    displayPreferences.homeCovers = index == 1
                }
                Rectangle()
                    .fill(DesignTokens.Color.borderDefault.opacity(0.35))
                    .frame(width: 1046, height: 1)
                    .offset(y: 552.5)
                // Web Appearance > Artwork size: one size for all artwork (Home, Library, Search and more).
                let artworkSizeTitle = displayPreferences.t("settings.appearance.artworkSizeTitle", fallback: "Artwork size")
                let artworkSizeDesc = displayPreferences.t("settings.appearance.artworkSizeDescription", fallback: "Sets the size of posters and thumbnails everywhere: Home, Library, Search and more.")
                Text(artworkSizeTitle)
                    .font(TVTheme.font(size: 26.4, css: TVWeb.panelTitleWeight))
                    .tracking(-0.92)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: artworkSizeTitle, role: "heading", size: 26.4, weight: Int(TVWeb.panelTitleWeight), color: DesignTokens.Color.textPrimary, tracking: -0.92)
                    .placed(x: 0, y: 583.8, w: 995, h: displayPreferences.isThai ? 48 : 39.6)
                Text(artworkSizeDesc)
                    .font(TVTheme.font(size: 13.12, weight: .regular))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: artworkSizeDesc, size: 13.12, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                    .placed(x: 0, y: 629, w: 995, h: displayPreferences.isThai ? 28 : 20.3)
                choice([
                    displayPreferences.t("pages.library.sizeSmall", fallback: "Small"),
                    displayPreferences.t("pages.library.sizeMedium", fallback: "Medium"),
                    displayPreferences.t("pages.library.sizeLarge", fallback: "Large"),
                ],
                       selected: TVDisplayPreferences.ArtworkSize.allCases.firstIndex(of: displayPreferences.artworkSize) ?? 1,
                       widths: [342.08, 342.08, 342.08], y: 665.5) { index in
                    displayPreferences.artworkSize = TVDisplayPreferences.ArtworkSize.allCases[index]
                }
            }
            .frame(width: mac(1046, 995), height: 760, alignment: .topLeading) // real height: controls outside a 1-pt frame cannot take focus
        case 4:
            Text("Playarr Server")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.textPrimary)
            TextField(displayPreferences.t("settings.server.serverAddressPlaceholder", fallback: "Server address or URL"), text: $environment.serverAddress)
                .font(TVTheme.bodyFont())
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .padding(DesignTokens.Spacing.md)
                .frame(maxWidth: 520)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DesignTokens.Color.backgroundElevated)
                )
                .textContentType(.URL)
                .autocorrectionDisabled()
            Button(savingServer ? displayPreferences.t("settings.server.connecting", fallback: "Connecting…") : displayPreferences.t("settings.server.connect", fallback: "Connect")) { saveServer() }
            .font(TVTheme.bodyFont(emphasis: true))
            .foregroundStyle(DesignTokens.Color.brandPrimary)
            if let serverError {
                Text(serverError)
                    .font(TVTheme.captionFont())
                    .foregroundStyle(DesignTokens.Color.stateError)
            }
            pairingContent
        default:
            Text(sections[selectedSection].title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text(sections[selectedSection].description)
                .font(TVTheme.bodyFont())
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .frame(maxWidth: 480, alignment: .leading)
        }
    }

    /// Web `.theme-choice`: equal-width bordered 12pt buttons across the 1046pt panel (8pt gap, 56.5pt high); each is a real, focusable choice.
    private func choice(_ labels: [String], selected: Int, widths: [CGFloat], y: CGFloat, onSelect: ((Int) -> Void)? = nil) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                Button { onSelect?(index) } label: {
                    Text(label)
                        .font(TVTheme.font(size: 10.56, css: 900))
                        .foregroundStyle(index == selected ? DesignTokens.Color.backgroundBase : DesignTokens.Color.textDisabled)
                        .parityLayout(text: label, size: 10.56, weight: 900, color: index == selected ? DesignTokens.Color.backgroundBase : DesignTokens.Color.textDisabled)
                        .frame(width: widths[index], height: 56.5)
                        .parityBox("button", text: label, radius: 12, fill: index == selected ? DesignTokens.Stage.ink : DesignTokens.Stage.surfaceSoft, alpha: index == selected ? 1 : 0.64)
                        .parityBackdrop(DesignTokens.Stage.surface)
                        .background(index == selected ? DesignTokens.Color.textPrimary : DesignTokens.Stage.surfaceSoft.opacity(0.64))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DesignTokens.Color.borderDefault.opacity(0.35), lineWidth: 1))
                        .scaleEffect(index == selected ? 1.025 : 1) // web: the chosen option grows
                }
                .buttonStyle(TVRingButtonStyle(cornerRadius: 12))
                .focusEffectDisabled()
                .disabled(onSelect == nil || TVParityLaunch.frozen)
            }
        }
        .pinned(x: 0, y: y, h: 56.5)
    }

    private func themeChip(_ label: String, selected: Bool) -> some View {
        // SPA segmented chips: compact, selected = white fill / dark label.
        Text(label)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(selected ? DesignTokens.Color.backgroundBase : DesignTokens.Color.textSecondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? DesignTokens.Color.textPrimary : Color.clear)
            )
    }

    @ViewBuilder
    private var pairingContent: some View {
        switch environment.pairingState {
        case .signedOut:
            TVPrimaryButton(label: displayPreferences.t("components.deviceLogin.title", fallback: "Pair this Apple TV")) { beginPairing() }
        case .requestingCode:
            ProgressView(displayPreferences.t("components.deviceLogin.creatingCode", fallback: "Requesting a pairing code…"))
                .tint(DesignTokens.Color.brandPrimary)
        case .awaitingApproval(let pending):
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text(pending.verificationUri)
                    .font(TVTheme.bodyFont())
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                Text(pending.userCode)
                    .font(.system(size: 42, weight: .bold, design: .monospaced))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                Button(role: .cancel) {
                    pairingTask?.cancel()
                    pairingTask = nil
                    environment.signOut()
                } label: {
                    Text(displayPreferences.t("components.downloadQualityDrawer.cancel", fallback: "Cancel"))
                }
                .foregroundStyle(DesignTokens.Color.textSecondary)
            }
        case .signedIn:
            Label(displayPreferences.t("settings.server.serverConnectedToast", fallback: "Server connected."), systemImage: "checkmark.circle.fill")
                .foregroundStyle(DesignTokens.Color.stateSuccess)
            Button(role: .destructive) {
                environment.signOut()
            } label: {
                Text(displayPreferences.t("settings.account.signOut", fallback: "Sign out"))
            }
                .foregroundStyle(DesignTokens.Color.stateError)
        case .failed(let message):
            Text(message).foregroundStyle(DesignTokens.Color.stateError)
            TVPrimaryButton(label: displayPreferences.t("components.deviceLogin.tryAgain", fallback: "Try again")) { beginPairing() }
        }
    }

    /// Finding the server's port can take a few seconds; the button stays enabled so it keeps the focus.
    private func saveServer() {
        guard !savingServer else { return }
        savingServer = true
        Task {
            let saved = await environment.saveServerAddress()
            serverError = saved ? nil : "Enter a valid HTTP or HTTPS server address."
            savingServer = false
        }
    }

    private func beginPairing() {
        pairingTask?.cancel()
        pairingTask = Task { await environment.startPairing() }
    }
}
