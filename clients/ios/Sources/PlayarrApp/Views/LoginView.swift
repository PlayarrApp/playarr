import PlayarrKit
import SwiftUI
import UIKit

struct LoginView: View {
    let environment: AppEnvironment
    var onBack: () -> Void = {}

    @EnvironmentObject private var localization: PlayarrLocalizationStore
    @State private var serverURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var languageMenuOpen = false
    @State private var showingSignup = false
    @State private var qrLogin: QRLoginViewModel
    @State private var qrSecondsRemaining = QRLoginViewModel.maxDisplayedLifetimeSeconds
    @State private var copiedLink = false
    @State private var copiedCode = false
    @FocusState private var focusedField: Field?

    private enum Field { case server, username, password }

    init(environment: AppEnvironment, onBack: @escaping () -> Void = {}) {
        self.environment = environment
        self.onBack = onBack
        _serverURL = State(initialValue: environment.serverBaseURL.absoluteString)
        _qrLogin = State(initialValue: QRLoginViewModel(environment: environment))
        #if DEBUG
        _showingSignup = State(initialValue: ParityLaunch.screen == "signup")
        #endif
    }

    private var activeQRDeviceCode: String? {
        if case .awaitingApproval(let code) = qrLogin.state {
            return code.deviceCode
        }
        return nil
    }

    var body: some View {
        GeometryReader { proxy in
            let phone = PlayarrLayout.isPhone(proxy.size)
            let topPadding = phone
                ? max(14, proxy.safeAreaInsets.top) + 124
                : min(188, max(128, proxy.size.height * 0.18))
            let bottomPadding = phone
                ? 30 + proxy.safeAreaInsets.bottom
                : min(84, max(42, proxy.size.height * 0.07))

            ZStack(alignment: .topLeading) {
                PlayarrAuthBackground()

                ScrollView {
                    VStack {
                        Spacer(minLength: 0)
                        if qrLogin.mode == .qr {
                            qrAuthPanel(width: proxy.size.width, phone: phone)
                        } else {
                            authPanel(width: proxy.size.width, phone: phone)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: max(0, proxy.size.height - topPadding - bottomPadding))
                    .padding(.top, topPadding)
                    .padding(.bottom, bottomPadding)
                    .padding(.horizontal, phone ? 22 : 24)
                }
                .scrollDismissesKeyboard(.interactively)

                stageChrome(proxy: proxy, phone: phone)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .tint(PlayarrStyle.accent)
        .onDisappear {
            qrLogin.cancel()
        }
        .task(id: activeQRDeviceCode) {
            guard qrLogin.mode == .qr,
                  case .awaitingApproval(let code) = qrLogin.state else { return }
            copiedLink = false
            copiedCode = false
            qrSecondsRemaining = QRLoginViewModel.displayedLifetimeSeconds(for: code)
            while !Task.isCancelled, qrSecondsRemaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled,
                      case .awaitingApproval(let current) = qrLogin.state,
                      current.deviceCode == code.deviceCode else { return }
                qrSecondsRemaining -= 1
            }
            // The pairing loop renews by itself after the claim grace: a renewal here would drop a last-second approval.
        }
        .fullScreenCover(isPresented: $showingSignup) {
            SignupView(
                environment: environment,
                serverURL: $serverURL,
                username: $username,
                isPresented: $showingSignup
            )
        }
    }

    private func authPanel(width: CGFloat, phone: Bool) -> some View {
        let titleSize = phone
            ? min(64, max(40, width * 0.13))
            : min(88, max(36.8, width * 0.042))
        let bodySize: CGFloat = phone ? 16 : 15
        let inputHeight: CGFloat = phone ? 52 : 48

        return VStack(spacing: 0) {
            Text(localization.t("pages.login.kicker", fallback: "Welcome home").uppercased())
                .font(.custom("Avenir Next", fixedSize: 9.28).weight(.heavy))
                .tracking(1.6704)
                .foregroundStyle(PlayarrStyle.muted)
                .frame(minHeight: 13.92)
                .playarrFlexibleVertical(localization)

            Text(localization.t("pages.login.heading", fallback: "Sign in to Playarr"))
                .font(.custom("Avenir Next", fixedSize: titleSize).weight(.medium))
                .tracking(localization.resolvedLanguage.needsTallLineHeight ? 0 : titleSize * -0.072)
                .foregroundStyle(PlayarrStyle.ink)
                .lineLimit(localization.resolvedLanguage.needsTallLineHeight ? 2 : 1)
                .minimumScaleFactor(0.8)
                .frame(minHeight: titleSize * 0.95)
                .playarrFlexibleVertical(localization)
                .padding(.top, 7.2)

            Text(localization.t("pages.login.description", fallback: "Choose your Playarr Server, then save this profile on the current browser."))
                .font(.custom("Avenir Next", fixedSize: bodySize))
                .foregroundStyle(PlayarrStyle.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(bodySize * 0.5 + (localization.resolvedLanguage.needsTallLineHeight ? 4 : 0))
                .frame(maxWidth: phone ? .infinity : 400)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .padding(.bottom, 32)

            VStack(alignment: .leading, spacing: 0) {
                authLabel(localization.t("pages.login.serverUrlLabel", fallback: "Server URL"))
                loginField(
                    placeholder: localization.t("pages.login.serverUrlPlaceholder", fallback: "Server address or URL"),
                    text: $serverURL,
                    field: .server,
                    contentType: .URL,
                    height: inputHeight,
                    fontSize: bodySize
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)

                Text(localization.t("pages.login.directConnectionHint", fallback: "Your browser connects directly to this server. Playarr does not proxy your login."))
                    .font(.custom("Avenir Next", fixedSize: 10.88))
                    .foregroundStyle(PlayarrStyle.muted)
                    .lineSpacing(5.44 + (localization.resolvedLanguage.needsTallLineHeight ? 3 : 0))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8.8)

                authLabel(localization.t("pages.login.usernameLabel", fallback: "Username"))
                    .padding(.top, 19.2)
                loginField(
                    placeholder: "",
                    text: $username,
                    field: .username,
                    contentType: .username,
                    height: inputHeight,
                    fontSize: bodySize
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                authLabel(localization.t("pages.login.passwordLabel", fallback: "Password"))
                    .padding(.top, 19.2)
                SecureField("", text: $password)
                    .font(.custom("Avenir Next", fixedSize: bodySize))
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .playarrWebInputStyle(
                        height: inputHeight,
                        focused: focusedField == .password,
                        error: errorMessage != nil
                    )

                if let errorMessage {
                    Text(errorMessage)
                        .font(.custom("Avenir Next", fixedSize: 12))
                        .foregroundStyle(PlayarrStyle.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                }

                Button(action: submit) {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView().tint(PlayarrStyle.onAccent).controlSize(.small)
                        }
                        Text(isSubmitting ? localization.t("pages.login.submitting", fallback: "Signing in…") : localization.t("pages.login.submit", fallback: "Sign in"))
                    }
                    .font(.custom("Avenir Next", fixedSize: 11.52).weight(.heavy))
                    .foregroundStyle(PlayarrStyle.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(PlayarrStyle.accent, in: Capsule())
                }
                .parityButtonStyle(.plain)
                .disabled(isSubmitting)
                .opacity(isSubmitting ? 0.45 : 1)
                .padding(.top, 24)

                Button(action: {
                    focusedField = nil
                    copiedLink = false
                    copiedCode = false
                    qrLogin.showQRLogin()
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 13, weight: .semibold))
                        Text(localization.t("pages.login.qrSubmit", fallback: "Sign in with QR code"))
                    }
                    .font(.custom("Avenir Next", fixedSize: 11.52).weight(.bold))
                    .foregroundStyle(PlayarrStyle.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(PlayarrStyle.surface.opacity(0.65), in: Capsule())
                    .overlay { Capsule().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
                }
                .parityButtonStyle(.plain)
                .disabled(isSubmitting)
                .padding(.top, 12)
                .accessibilityIdentifier("login.qrButton")

                Button("Have an invitation? Create account") { showingSignup = true }
                    .font(.custom("Avenir Next", fixedSize: 11.5).weight(.semibold))
                    .foregroundStyle(PlayarrStyle.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .parityButtonStyle(.plain)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: 560)
        .multilineTextAlignment(.center)
    }

    private func qrAuthPanel(width: CGFloat, phone: Bool) -> some View {
        let titleSize = phone
            ? min(52, max(36, width * 0.115))
            : min(72, max(36.8, width * 0.04))
        let bodySize: CGFloat = phone ? 15 : 15
        let qrSize: CGFloat = phone ? 200 : 240
        let codeSize: CGFloat = phone ? 34 : 42

        return VStack(spacing: 0) {
            Text(localization.t("pages.login.kicker", fallback: "Welcome home").uppercased())
                .font(.custom("Avenir Next", fixedSize: 9.28).weight(.heavy))
                .tracking(1.6704)
                .foregroundStyle(PlayarrStyle.muted)
                .frame(minHeight: 13.92)
                .playarrFlexibleVertical(localization)

            Text(localization.t("pages.login.heading", fallback: "Sign in to Playarr"))
                .font(.custom("Avenir Next", fixedSize: titleSize).weight(.medium))
                .tracking(localization.resolvedLanguage.needsTallLineHeight ? 0 : titleSize * -0.072)
                .foregroundStyle(PlayarrStyle.ink)
                .lineLimit(localization.resolvedLanguage.needsTallLineHeight ? 2 : 1)
                .minimumScaleFactor(0.8)
                .frame(minHeight: titleSize * 0.95)
                .playarrFlexibleVertical(localization)
                .padding(.top, 7.2)

            Text(localization.t("pages.login.qrDescription", fallback: "Scan the QR code with another signed-in device, or visit the link and enter the pairing code."))
                .font(.custom("Avenir Next", fixedSize: bodySize))
                .foregroundStyle(PlayarrStyle.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(bodySize * 0.45 + (localization.resolvedLanguage.needsTallLineHeight ? 4 : 0))
                .frame(maxWidth: phone ? .infinity : 420)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .padding(.bottom, 24)

            qrStateContent(qrSize: qrSize, codeSize: codeSize, phone: phone)

            Button(action: {
                qrLogin.showPasswordLogin()
            }) {
                Text(localization.t("components.deviceLogin.signInManually", fallback: "Sign in with password"))
                    .font(.custom("Avenir Next", fixedSize: 11.52).weight(.bold))
                    .foregroundStyle(PlayarrStyle.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(PlayarrStyle.surface.opacity(0.65), in: Capsule())
                    .overlay { Capsule().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
            }
            .parityButtonStyle(.plain)
            .padding(.top, 24)
            .accessibilityIdentifier("login.passwordFallbackButton")
        }
        .frame(maxWidth: 560)
        .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private func qrStateContent(qrSize: CGFloat, codeSize: CGFloat, phone: Bool) -> some View {
        switch qrLogin.state {
        case .idle, .requestingCode:
            qrProgressRow(localization.t("components.deviceLogin.creatingCode", fallback: "Creating a pairing code…"))
        case .renewing:
            qrProgressRow(localization.t("components.deviceLogin.creatingCode", fallback: "Refreshing pairing code…"))
        case .authorizing:
            qrProgressRow(localization.t("pages.login.submitting", fallback: "Signing you in…"))
        case .signedIn:
            qrProgressRow("Signed in. Loading your library…")
        case .awaitingApproval where qrSecondsRemaining <= 0:
            // Expired, but still polled for the claim grace: nobody should scan it any more.
            qrProgressRow("Refreshing pairing code…")
        case .awaitingApproval(let code):
            let displayURI = QRLoginViewModel.displayedVerificationURI(for: code.verificationUri)
            let linkTarget = URL(string: code.verificationUriComplete) ?? URL(string: displayURI)

            VStack(spacing: phone ? 12 : 14) {
                if let image = QRLoginCodeRenderer.image(for: code.verificationUriComplete) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: qrSize, height: qrSize)
                        .padding(14)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.22), radius: 20, y: 10)
                        .accessibilityLabel("QR code to sign in to Playarr")
                }

                Text("Or open this link on another device")
                    .font(.custom("Avenir Next", fixedSize: 13))
                    .foregroundStyle(PlayarrStyle.muted)
                    .padding(.top, 4)

                HStack(spacing: 8) {
                    if let linkTarget {
                        Link(displayURI, destination: linkTarget)
                            .font(.custom("Avenir Next", fixedSize: phone ? 15 : 17).weight(.bold))
                            .foregroundStyle(PlayarrStyle.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    } else {
                        Text(displayURI)
                            .font(.custom("Avenir Next", fixedSize: phone ? 15 : 17).weight(.bold))
                            .foregroundStyle(PlayarrStyle.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    Button {
                        UIPasteboard.general.string = code.verificationUriComplete
                        copiedLink = true
                    } label: {
                        Image(systemName: copiedLink ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(copiedLink ? PlayarrStyle.accent : PlayarrStyle.inkSoft)
                            .frame(width: 30, height: 30)
                    }
                    .parityButtonStyle(.plain)
                    .accessibilityLabel(copiedLink ? "Verification link copied" : "Copy verification link")
                }

                Text("Enter this pairing code")
                    .font(.custom("Avenir Next", fixedSize: 13))
                    .foregroundStyle(PlayarrStyle.muted)
                    .padding(.top, 2)

                HStack(spacing: 10) {
                    Text(code.userCode)
                        .font(.system(size: codeSize, weight: .heavy, design: .monospaced))
                        .tracking(codeSize * 0.1)
                        .foregroundStyle(PlayarrStyle.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .textSelection(.enabled)
                        .accessibilityLabel("Pairing code \(code.userCode)")

                    Button {
                        UIPasteboard.general.string = code.userCode
                        copiedCode = true
                    } label: {
                        Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(copiedCode ? PlayarrStyle.accent : PlayarrStyle.inkSoft)
                            .frame(width: 34, height: 34)
                    }
                    .parityButtonStyle(.plain)
                    .accessibilityLabel(copiedCode ? "Pairing code copied" : "Copy pairing code")
                }

                Text(localization.t("components.deviceLogin.waitingApproval", fallback: "Waiting for approval…"))
                    .font(.custom("Avenir Next", fixedSize: 12.5))
                    .foregroundStyle(PlayarrStyle.muted)

                Text(localization.tf("components.deviceLogin.refreshesIn", ["time": QRLoginViewModel.formatCountdown(qrSecondsRemaining)], fallback: "Refreshes in \(QRLoginViewModel.formatCountdown(qrSecondsRemaining))"))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(PlayarrStyle.inkSoft)
                    .accessibilityLabel(localization.tf("components.deviceLogin.refreshesIn", ["time": QRLoginViewModel.formatCountdown(qrSecondsRemaining)], fallback: "Code refreshes in \(QRLoginViewModel.formatCountdown(qrSecondsRemaining))"))
            }
            .frame(maxWidth: .infinity)
        case .declined:
            VStack(spacing: 14) {
                Text("The pairing request was declined on the other device.")
                    .font(.custom("Avenir Next", fixedSize: 14))
                    .foregroundStyle(PlayarrStyle.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: { qrLogin.renew() }) {
                    Text("Get a new code")
                        .font(.custom("Avenir Next", fixedSize: 11.52).weight(.heavy))
                        .foregroundStyle(PlayarrStyle.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(PlayarrStyle.accent, in: Capsule())
                }
                .parityButtonStyle(.plain)
            }
            .frame(maxWidth: 420)
        case .failed(let message):
            VStack(spacing: 14) {
                Text(message)
                    .font(.custom("Avenir Next", fixedSize: 14))
                    .foregroundStyle(PlayarrStyle.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: { qrLogin.start() }) {
                    Text(localization.t("components.deviceLogin.tryAgain", fallback: "Try again"))
                        .font(.custom("Avenir Next", fixedSize: 11.52).weight(.heavy))
                        .foregroundStyle(PlayarrStyle.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(PlayarrStyle.accent, in: Capsule())
                }
                .parityButtonStyle(.plain)
            }
            .frame(maxWidth: 420)
        }
    }

    private func qrProgressRow(_ label: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(PlayarrStyle.accent)
            Text(label)
                .font(.custom("Avenir Next", fixedSize: 15))
                .foregroundStyle(PlayarrStyle.muted)
        }
        .frame(minHeight: 160)
    }

    private func authLabel(_ title: String) -> some View {
        Text(localization.resolvedLanguage.needsTallLineHeight ? title : title.uppercased())
            .font(.custom("Avenir Next", fixedSize: 11.2).weight(.heavy))
            .tracking(localization.resolvedLanguage.needsTallLineHeight ? 0 : 0.896)
            .foregroundStyle(PlayarrStyle.muted)
            .frame(minHeight: 16.8)
            .playarrFlexibleVertical(localization)
            .padding(.bottom, 7.2)
    }

    private func loginField(
        placeholder: String,
        text: Binding<String>,
        field: Field,
        contentType: UITextContentType?,
        height: CGFloat,
        fontSize: CGFloat
    ) -> some View {
        TextField("", text: text, prompt: Text(placeholder).foregroundStyle(PlayarrStyle.muted))
            .font(.custom("Avenir Next", fixedSize: fontSize))
            .multilineTextAlignment(.leading)
            .textContentType(contentType)
            .focused($focusedField, equals: field)
            .submitLabel(field == .server ? .next : .next)
            .onSubmit { focusedField = field == .server ? .username : .password }
            .playarrWebInputStyle(
                height: height,
                focused: focusedField == field || (field == .server && focusedField == nil),
                error: false
            )
    }

    private func stageChrome(proxy: GeometryProxy, phone: Bool) -> some View {
        let topInset = max(14, proxy.safeAreaInsets.top)
        let logoTop = phone ? topInset : min(66, max(34, proxy.size.height * 0.052))
        let languageTop = max(
            phone ? topInset : 0,
            min(58, max(30, proxy.size.height * 0.046))
        )
        let languageRight = phone ? 14 : min(44, max(18, proxy.size.width * 0.022))

        return ZStack(alignment: .topLeading) {
            Image("PlayarrLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: phone ? 42 : 38)
                .offset(x: phone ? 21 : 42.73, y: logoTop)
                .accessibilityHidden(true)

            Button(action: {
                if qrLogin.mode == .qr {
                    qrLogin.showPasswordLogin()
                } else {
                    onBack()
                }
            }) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 12.8, weight: .regular))
                    .foregroundStyle(PlayarrStyle.inkSoft)
                    .frame(width: phone ? 42 : 38, height: phone ? 42 : 38)
                    .background(PlayarrStyle.surfaceStrong.opacity(0.7), in: Circle())
                    .overlay { Circle().stroke(PlayarrStyle.line.opacity(1.3), lineWidth: 1) }
            }
            .parityButtonStyle(.plain)
            .offset(x: phone ? 74 : 62.55, y: logoTop)
            .accessibilityLabel("Back")

            languagePicker
                .frame(width: 168)
                .offset(
                    x: proxy.size.width - languageRight - 168,
                    y: languageTop
                )
        }
        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
    }

    private var languagePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { languageMenuOpen.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "globe")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(PlayarrStyle.muted)
                    Text(PlayarrLocalizedFormatting.languageOptionLabel(localization.preference, localization: localization))
                        .font(.custom("Avenir Next", fixedSize: 11.52).weight(.heavy))
                        .foregroundStyle(PlayarrStyle.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PlayarrStyle.muted)
                        .rotationEffect(.degrees(languageMenuOpen ? 180 : 0))
                }
                .padding(.horizontal, 18.4)
                .frame(width: 168, height: 48)
                .background(PlayarrStyle.background)
                .overlay { Rectangle().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
            }
            .parityButtonStyle(.plain)
            .accessibilityIdentifier("login.languagePicker")

            if languageMenuOpen {
                VStack(spacing: 0) {
                    ForEach(PlayarrLanguagePreference.allCases) { option in
                        languageOption(option)
                    }
                }
                .frame(width: 168)
                .background(PlayarrStyle.surfaceStrong)
                .overlay { Rectangle().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
                .shadow(color: .black.opacity(0.18), radius: 24, y: 12)
            }
        }
    }

    private func languageOption(_ option: PlayarrLanguagePreference) -> some View {
        let label = PlayarrLocalizedFormatting.languageOptionLabel(option, localization: localization)
        return Button {
            localization.preference = option
            languageMenuOpen = false
        } label: {
            HStack {
                Text(label)
                    .lineLimit(1)
                Spacer()
                if localization.preference == option { Image(systemName: "checkmark") }
            }
            .font(.custom("Avenir Next", fixedSize: 11.52).weight(.semibold))
            .foregroundStyle(PlayarrStyle.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
        }
        .parityButtonStyle(.plain)
    }

    private func submit() {
        guard !isSubmitting else { return }
        guard !serverURL.isEmpty, !username.isEmpty, !password.isEmpty else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            do {
                let correctedURL = try await LoginServerURL.resolve(serverURL)
                serverURL = correctedURL.absoluteString
                try await environment.signIn(
                    serverURL: correctedURL.absoluteString,
                    username: username,
                    password: password
                )
            } catch let error as APIError {
                errorMessage = error.displayMessage
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}

private struct SignupView: View {
    let environment: AppEnvironment
    @Binding var serverURL: String
    @Binding var username: String
    @Binding var isPresented: Bool
    @State private var inviteToken = ""
    @State private var displayName = ""
    @State private var email = ""
    @State private var newUsername = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var submitting = false

    var body: some View {
        GeometryReader { proxy in
            let phone = PlayarrLayout.isPhone(proxy.size)
            ZStack(alignment: .topLeading) {
                PlayarrAuthBackground()

                ScrollView {
                    VStack(spacing: 0) {
                        Text("YOU’RE INVITED")
                            .font(.custom("Avenir Next", fixedSize: 9.5).weight(.heavy))
                            .tracking(1.7)
                            .foregroundStyle(PlayarrStyle.muted)
                        Text("Create your Playarr account")
                            .font(.custom("Avenir Next", fixedSize: phone ? 39 : 56).weight(.medium))
                            .tracking(phone ? -2.8 : -4)
                            .foregroundStyle(PlayarrStyle.ink)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                        Text("Use the invitation and Playarr Server you received. Your credentials go directly to that server.")
                            .font(.custom("Avenir Next", fixedSize: 13))
                            .foregroundStyle(PlayarrStyle.muted)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 500)
                            .padding(.top, 14)
                            .padding(.bottom, 28)

                        VStack(alignment: .leading, spacing: 18) {
                            signupField("Server URL") {
                                TextField("Server address or URL", text: $serverURL)
                                    .textContentType(.URL).keyboardType(.URL)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            signupField("Invitation token") {
                                TextField("One-use invitation", text: $inviteToken)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            signupField("Display name") { TextField("How you’ll appear", text: $displayName).textContentType(.name) }
                            signupField("Username") {
                                TextField("Username", text: $newUsername)
                                    .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            signupField("Email · optional") {
                                TextField("you@example.com", text: $email)
                                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            signupField("Password") { SecureField("Create a password", text: $password).textContentType(.newPassword) }

                            if let errorMessage {
                                Text(errorMessage).font(.caption).foregroundStyle(PlayarrStyle.danger)
                            }

                            Button(submitting ? "Creating account…" : "Create account") { submit() }
                                .parityButtonStyle(PlayarrPrimaryButtonStyle())
                                .frame(maxWidth: .infinity)
                                .disabled(submitting || inviteToken.isEmpty || displayName.isEmpty || newUsername.isEmpty || password.isEmpty)
                        }
                        .padding(phone ? 20 : 28)
                        .frame(maxWidth: 590)
                        .background(PlayarrStyle.surfaceStrong.opacity(0.76))
                        .overlay { Rectangle().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, phone ? 18 : 28)
                    .padding(.top, phone ? max(105, proxy.safeAreaInsets.top + 70) : 120)
                    .padding(.bottom, max(36, proxy.safeAreaInsets.bottom + 24))
                }
                .scrollDismissesKeyboard(.interactively)

                HStack {
                    Image("PlayarrLogo").resizable().scaledToFit().frame(width: 30, height: 42)
                    Spacer()
                    Button("Back to sign in") { isPresented = false }
                        .font(.custom("Avenir Next", fixedSize: 11.5).weight(.bold))
                        .foregroundStyle(PlayarrStyle.ink)
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(PlayarrStyle.surfaceStrong.opacity(0.76), in: Capsule())
                        .overlay { Capsule().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
                }
                .padding(.horizontal, phone ? 20 : 42)
                .padding(.top, max(18, proxy.safeAreaInsets.top))
            }
        }
        .preferredColorScheme(.dark)
    }

    private func signupField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label.uppercased())
                .font(.custom("Avenir Next", fixedSize: 10.5).weight(.heavy))
                .tracking(0.8).foregroundStyle(PlayarrStyle.muted)
            content()
                .font(.custom("Avenir Next", fixedSize: 15))
                .padding(.horizontal, 14).frame(height: 50)
                .background(PlayarrStyle.background.opacity(0.66))
                .overlay { Rectangle().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
        }
        .foregroundStyle(PlayarrStyle.ink)
    }

    private func submit() {
        submitting = true
        errorMessage = nil
        Task {
            do {
                let url = try await LoginServerURL.resolve(serverURL)
                if url != environment.serverBaseURL { environment.prepareServerForSignIn(url) }
                _ = try await environment.apiClient.signup(
                    SignupRequest(
                        displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                        email: email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : email,
                        inviteToken: inviteToken.trimmingCharacters(in: .whitespacesAndNewlines),
                        password: password,
                        username: newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
                serverURL = url.absoluteString
                username = newUsername
                isPresented = false
            } catch let error as APIError { errorMessage = error.displayMessage }
            catch { errorMessage = error.localizedDescription }
            submitting = false
        }
    }
}

private struct PlayarrAuthBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [PlayarrStyle.surface, PlayarrStyle.background],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [PlayarrStyle.pink.opacity(0.13), .clear],
                center: UnitPoint(x: 0.5, y: 0.48),
                startRadius: 0,
                endRadius: 290
            )
        }
        .ignoresSafeArea()
    }
}

private extension View {
    func playarrWebInputStyle(height: CGFloat, focused: Bool, error: Bool) -> some View {
        self
            .textFieldStyle(.plain)
            .foregroundStyle(PlayarrStyle.ink)
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(focused ? PlayarrStyle.surfaceStrong : .clear)
            .overlay {
                Rectangle().stroke(
                    error ? PlayarrStyle.danger : focused ? PlayarrStyle.accent : PlayarrStyle.lineStrong,
                    lineWidth: 1
                )
            }
            .overlay {
                if focused {
                    Rectangle()
                        .stroke(PlayarrStyle.accent, lineWidth: 3)
                        .padding(-7)
                }
            }
            .scaleEffect(focused ? 1.015 : 1)
            .animation(.easeOut(duration: 0.18), value: focused)
    }
}
