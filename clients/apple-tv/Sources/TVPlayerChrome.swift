import AVFoundation
import PlayarrKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Everything the player chrome shows, so playback and the parity route draw the same view.
struct TVPlayerChromeState {
    var position: Double
    var duration: Double
    var isPlaying: Bool
    var qualityLabel: String
    var selectedQualityID: String
    var menuOpen: Bool
    var isMuted = false
    var audioTracks: [PlayerTrack] = []
    var subtitleTracks: [PlayerTrack] = []
    var selectedAudioID: String?
    var selectedSubtitleID: String?
    var hasPrevious = false
    var hasNext = false
    /// The entries queued after the current one.
    var upcoming: [PlaybackQueueEntry] = []
    var currentTitle = ""
    var healthLines: [String] = []
    /// The icon menu whose panel is open on a parity run (its title), nil when none: the system Menu popup cannot be observed.
    var panel: String?

    var audioLabel: String {
        guard !audioTracks.isEmpty else { return "Audio: Unavailable" }
        let selected = audioTracks.first { $0.id == selectedAudioID } ?? audioTracks[0]
        return "Audio: \(selected.displayName)"
    }

    var subtitleLabel: String {
        "Subtitles: \(subtitleTracks.first { $0.id == selectedSubtitleID }?.displayName ?? "Off")"
    }

    var playlistLabel: String {
        let count = 1 + upcoming.count
        return "Playlist: \(count) \(count == 1 ? "item" : "items")"
    }
}

#if canImport(UIKit)
/// Renders an `AVPlayer` without any system transport controls (the chrome is drawn in SwiftUI).
/// The macOS app's version (an `AVPlayerView`) is in macOS/PlatformShims.swift.
struct TVVideoSurface: UIViewRepresentable {
    let player: AVPlayer?

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerLayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
#endif

/// The web TV player chrome (`.player-controls`): minimise and close at the top right, scrubber,
/// transport row and the quality matrix, laid out from the web client's measured geometry.
struct TVPlayerChrome: View {
    var state: TVPlayerChromeState
    var onClose: () -> Void = {}
    var onTogglePlay: () -> Void = {}
    var onToggleQualityMenu: () -> Void = {}
    /// Opens an icon menu's panel on a parity run (title, control).
    var onOpenPanel: (String, TVPlayerControl?) -> Void = { _, _ in }
    var onMinimise: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    var onMute: () -> Void = {}
    var onSelectAudio: (String?) -> Void = { _ in }
    var onSelectSubtitle: (String?) -> Void = { _ in }
    var onPlayEntry: (PlaybackQueueEntry) -> Void = { _ in }
    /// Seeks to an absolute position in seconds (the scrubber's adjustable action and, on the Mac, its drag).
    var onSeek: (Double) -> Void = { _ in }
    /// Nil where the platform has nothing to do: tvOS is always full screen, and neither client casts.
    var onFullscreen: (() -> Void)? = nil
    var onCast: (() -> Void)? = nil
    /// Hidden controls leave only the black stage; the scrim recedes downward (web: 240 ms ease).
    var controlsVisible = true
    /// Focus owned by the player view so it survives the per-tick rebuild after a seek.
    var focus: FocusState<TVPlayerControl?>.Binding?
    /// Static drawing for the parity route (no focus effects).
    var frozen = false
    /// What the quality panel blurs. The parity route passes its own copy of the video frame so the blur
    /// is the web's `blur(24px) saturate(120%)`; playback leaves it nil and the panel uses the system material
    /// over the live video.
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    var menuBackdrop: AnyView?

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The scrim rises from the bottom edge and recedes downward; it never grows from the middle.
            LinearGradient(
                colors: [Color.black.opacity(0), Color.black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: 1920, height: 518.4)
            .placed(x: 0, y: 561.6, w: 1920, h: 518.4)
            .offset(y: controlsVisible ? 0 : 518.4)
            .opacity(controlsVisible ? 1 : 0)

            Group {
                topButtons
                scrubber
                transport
                rightGroup
                if state.menuOpen { qualityMenu }
                if let panel = state.panel { iconPanel(panel) }
            }
            .parityOpacity(controlsVisible ? 1 : 0)
            .parityScrim(Color.black, frame: CGRect(x: 0, y: 561.6, width: 1920, height: 518.4), stops: [(0, 0), (1, 0.82)]) // the scrim drawn above
            .allowsHitTesting(controlsVisible)
        }
        .parityAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.24), value: controlsVisible)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Top right

    private var topButtons: some View {
        ZStack(alignment: .topLeading) {
            Button(action: onMinimise) {
                HStack(spacing: 8.8) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .parityBox("image")
                    Text("Minimise")
                        .font(TVTheme.font(size: 11.2, css: 700))
                        .tracking(0.22)
                        .parityLayout(text: "Minimise", size: 11.2, weight: 700, color: Color.white, tracking: 0.22)
                }
                .foregroundStyle(Color.white)
                .frame(width: 124, height: 48)
                .parityBox("button", text: "Minimise player", radius: 999, fill: Color(red: 12 / 255, green: 10 / 255, blue: 11 / 255), alpha: 0.81)
                .background(Capsule().fill(Color(red: 12 / 255, green: 10 / 255, blue: 11 / 255).opacity(0.81)))
                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.28), radius: 12, y: 8)
                .parityFocusTag("Minimise player")
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel("Minimise player")
            .macPlayerTag("Minimise player")
            .placed(x: 1678, y: 37.8, w: 124, h: 48)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(Color.white)
                    .frame(width: 14, height: 22)
                    .parityBox("image")
                    .frame(width: 48, height: 48)
                    .parityBox("button", text: "Close player", radius: 999, fill: Color(red: 12 / 255, green: 10 / 255, blue: 11 / 255), alpha: 0.58)
                    .background(Circle().fill(Color(red: 12 / 255, green: 10 / 255, blue: 11 / 255).opacity(0.58)))
                    .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.28), radius: 12, y: 8)
                    .parityFocusTag("Close player")
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .accessibilityLabel("Close player")
            .focusEffectDisabled()
            .disabled(!controlsVisible) // not .focusable: on a Button it adds a second, inert focus target
            .modifier(TVFocusTag(binding: focus, control: .close))
            .macPlayerTag("Close player")
            .placed(x: 1814, y: 37.8, w: 48, h: 48)
        }
    }

    // MARK: Scrubber

    /// The scrubber is a slider: the Mac exposes a real `Slider` to accessibility (drag seeks), tvOS an adjustable element
    /// (up and down on the accessibility rotor, left and right on the remote seek by 10 s); Select toggles play.
    private var scrubber: some View {
        let fraction = state.duration > 0 ? min(max(state.position / state.duration, 0), 1) : 0
        let progress = 1780 * fraction
        let value = "\(Self.clock(state.position)) of \(Self.clock(state.duration))"
        let body = TVScrubberBody(progress: progress, showsFocus: !frozen)
            .contentShape(Rectangle())
            .parityFocusTag("Seek") // inside the focusable: isFocused reaches only the descendants of the focus target
            .focusable(controlsVisible)
            .modifier(TVFocusTag(binding: focus, control: .scrubber))
            .parityBox("slider", text: "Seek")
        #if os(macOS)
        return body
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard state.duration > 0 else { return }
                onSeek(state.duration * min(max(drag.location.x / 1780, 0), 1))
            })
            .accessibilityRepresentation {
                Slider(value: Binding(get: { state.position }, set: { onSeek($0) }), in: 0...max(state.duration, 1))
                    .accessibilityLabel("Seek")
                    .accessibilityValue(value)
            }
            .disabled(!controlsVisible)
            .macFocusTarget()
            .macPlayerTag("Seek", name: "seek")
            .placed(x: 70, y: 914, w: 1780, h: 44)
        #else
        return body
            .onTapGesture(perform: onTogglePlay)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Seek")
            .accessibilityValue(value)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onSeek(min(state.position + 10, max(state.duration, 0)))
                case .decrement: onSeek(max(state.position - 10, 0))
                @unknown default: break
                }
            }
            .placed(x: 70, y: 914, w: 1780, h: 44)
        #endif
    }

    // MARK: Transport

    /// The 20 pt icon inside its 64 pt round control (web: icon buttons are 64 x 64 with the icon centred). A control the
    /// player has nothing to do for is disabled and drawn at 0.28 (web: Previous and Next episode without a queue).
    private func iconLabel(_ symbol: String, opacity: Double, enabled: Bool, name: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .regular))
            .foregroundStyle(Color.white.opacity(opacity))
            .frame(width: 20, height: 20)
            .parityBox("image", opacity: enabled ? 1 : 0.28)
            .frame(width: 64, height: 64)
            .parityBox("button", text: name, radius: 50, opacity: enabled ? 1 : 0.28)
            .opacity(enabled ? 1 : 0.28)
            .parityFocusTag(name)
    }

    private func icon(_ symbol: String, x: CGFloat, opacity: Double = 0.92, name: String, enabled: Bool = true, control: TVPlayerControl? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            iconLabel(symbol, opacity: opacity, enabled: enabled, name: name)
        }
        .buttonStyle(TVFocusableCardButtonStyle())
        .focusEffectDisabled()
        .disabled(!enabled)
        .accessibilityLabel(name)
        .modifier(TVOptionalFocusTag(binding: focus, control: control))
        .macPlayerTag(name)
        .placed(x: x - 22, y: 958, w: 64, h: 64, alignment: .center)
    }

    /// An icon that opens a menu of choices (audio, subtitles, playlist, info).
    private func iconMenu<Items: View>(_ symbol: String, x: CGFloat, name: String, control: TVPlayerControl? = nil, @ViewBuilder items: () -> Items) -> some View {
        iconMenuBody(symbol, name: name, control: control, items: items)
            .buttonStyle(TVFocusableCardButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel(name)
            .modifier(TVOptionalFocusTag(binding: focus, control: control))
            .macPlayerMenuTarget(name, name: control == .audio ? "audio" : nil)
            .placed(x: x - 22, y: 958, w: 64, h: 64, alignment: .center)
    }

    /// A parity run opens an app-owned panel (its open state is what the driver reads); playback uses the system Menu.
    @ViewBuilder
    private func iconMenuBody<Items: View>(_ symbol: String, name: String, control: TVPlayerControl?, @ViewBuilder items: () -> Items) -> some View {
        if TVParityLaunch.drivesPlayer {
            Button { onOpenPanel(name, control) } label: { iconLabel(symbol, opacity: 0.92, enabled: true, name: name) }
        } else {
            Menu { items() } label: { iconLabel(symbol, opacity: 0.92, enabled: true, name: name) }
        }
    }

    /// The rows an icon menu offers, for the app-owned panel.
    private func panelRows(_ title: String) -> [String] {
        if title == state.audioLabel { return state.audioTracks.isEmpty ? ["No audio tracks to choose from"] : state.audioTracks.map(\.displayName) }
        if title == state.subtitleLabel { return ["Off"] + state.subtitleTracks.map(\.displayName) }
        if title == state.playlistLabel { return ["Now playing: \(state.currentTitle)"] + state.upcoming.map(\.title) }
        return state.healthLines
    }

    private func iconPanel(_ title: String) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(red: 18 / 255, green: 14 / 255, blue: 17 / 255).opacity(0.9))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .placed(x: 1074.8, y: 540, w: 620, h: 408)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(panelRows(title).enumerated()), id: \.offset) { _, row in
                    Text(row).font(TVTheme.font(size: 12.48, weight: .bold)).foregroundStyle(Color.white).lineLimit(1)
                }
            }
            .placed(x: 1095.5, y: 560, w: 580, h: 368, alignment: .topLeading)
        }
    }

    private static func clock(_ seconds: Double) -> String {
        // A stream that has not reported its duration yet gives NaN or infinity: show 0:00, never crash.
        let total = seconds.isFinite ? max(0, Int(seconds)) : 0
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    private var transport: some View {
        ZStack(alignment: .topLeading) {
            icon("backward.end", x: 92, name: "Previous episode", enabled: state.hasPrevious, action: onPrevious)
            Button(action: onTogglePlay) {
                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Color.white)
                    .frame(width: 20, height: 20)
                    .parityBox("image")
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Color.white.opacity(0.14)))
                    .parityFocusTag(state.isPlaying ? "Pause" : "Play")
            }
            .parityBox("button", text: state.isPlaying ? "Pause" : "Play", radius: 50, fill: Color.white, alpha: 0.14)
            .buttonStyle(TVFocusableCardButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel(state.isPlaying ? "Pause" : "Play")
            .disabled(!controlsVisible) // not .focusable: on a Button it adds a second, inert focus target
            .modifier(TVFocusTag(binding: focus, control: .play))
            .macPlayerTag(state.isPlaying ? "Pause" : "Play", name: "play")
            .placed(x: 147.6, y: 958, w: 64, h: 64)
            icon("forward.end", x: 247.2, name: "Next episode", enabled: state.hasNext, action: onNext)
            HStack(spacing: 0) {
                Text(Self.clock(state.position))
                    .font(TVTheme.font(size: 10.88, css: 400))
                    .foregroundStyle(Color.white)
                    .parityLayout(text: Self.clock(state.position), size: 10.88, weight: 400, color: Color.white)
                Text(" / ")
                    .font(TVTheme.font(size: 10.88, css: 400))
                    .foregroundStyle(Color(red: 119 / 255, green: 107 / 255, blue: 113 / 255))
                    .parityLayout(text: " / ", size: 10.88, weight: 400, color: Color(red: 119 / 255, green: 107 / 255, blue: 113 / 255))
                Text(Self.clock(state.duration))
                    .font(TVTheme.font(size: 10.88, css: 400))
                    .foregroundStyle(Color.white)
                    .parityLayout(text: Self.clock(state.duration), size: 10.88, weight: 400, color: Color.white)
            }
            .fixedSize()
            .frame(width: 58.39, height: 16.31, alignment: .leading)
            .placed(x: 302.78, y: 981.84, w: 58.39, h: 16.31)
            icon(state.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", x: 396.77, opacity: 0.4, name: state.isMuted ? "Unmute" : "Mute", action: onMute)
        }
    }

    private var rightGroup: some View {
        // The web TV player has no fullscreen button, so its group ends one 77.6 pt slot (64 + 13.6 gap) further right.
        let showsFullscreen = onFullscreen != nil && !frozen
        let shift: CGFloat = showsFullscreen ? 0 : 77.6
        return ZStack(alignment: .topLeading) {
            iconMenu("speaker.wave.2.fill", x: 1245.9 + shift, name: state.audioLabel, control: .audio) {
                if state.audioTracks.isEmpty {
                    Text(displayPreferences.t("components.player.controls.noSubtitles", fallback: "No audio tracks to choose from"))
                }
                ForEach(state.audioTracks) { track in
                    Button((track.id == state.selectedAudioID ? "\u{2713} " : "") + track.displayName) { onSelectAudio(track.id) }
                }
            }
            iconMenu("text.rectangle", x: 1323.5 + shift, name: state.subtitleLabel, control: .subtitles) {
                Button((state.selectedSubtitleID == nil ? "\u{2713} " : "") + displayPreferences.t("components.player.controls.off", fallback: "Off")) { onSelectSubtitle(nil) }
                ForEach(state.subtitleTracks) { track in
                    Button((track.id == state.selectedSubtitleID ? "\u{2713} " : "") + track.displayName) { onSelectSubtitle(track.id) }
                }
            }
            iconMenu("text.line.last.and.arrowtriangle.forward", x: 1401.1 + shift, name: state.playlistLabel, control: .playlist) {
                Text("\(displayPreferences.t("pages.player.nowPlaying", fallback: "Now playing")): \(state.currentTitle)")
                ForEach(state.upcoming) { entry in
                    Button(entry.title) { onPlayEntry(entry) }
                }
            }
            Button(action: onToggleQualityMenu) {
                HStack(spacing: 11.8) {
                    Text("HD")
                        .font(TVTheme.font(size: 7.68, weight: .bold))
                        .tracking(0.31)
                        .foregroundStyle(Color.white)
                        .parityLayout(text: "HD", size: 7.68, weight: Int(TVTheme.cssWeight(.bold)), color: Color.white, tracking: 0.31)
                        .frame(width: 28, height: 20)
                    Text(state.qualityLabel)
                        .font(TVTheme.font(size: 10.56, weight: .bold))
                        .tracking(0.11)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .parityLayout(text: state.qualityLabel, size: 10.56, weight: Int(TVTheme.cssWeight(.bold)), color: Color.white, tracking: 0.11)
                }
                .padding(.horizontal, 15.5)
                .frame(width: 173.4, height: 60.5, alignment: .leading)
                .parityBox("button", text: "Quality: \(state.qualityLabel)", radius: 999, fill: state.menuOpen ? Color.white : nil, alpha: 0.15)
                .background(Capsule().fill(Color.white.opacity(state.menuOpen ? 0.15 : 0)))
                .frame(width: 160.45, height: 56)
                .parityFocusTag("Quality: \(state.qualityLabel)")
            }
            .buttonStyle(TVFocusableCardButtonStyle())
            .focusEffectDisabled()
            .disabled(!controlsVisible) // not .focusable: on a Button it adds a second, inert focus target
            .modifier(TVFocusTag(binding: focus, control: .quality))
            .macPlayerTag("Quality: \(state.qualityLabel)")
            .accessibilityLabel("Quality: \(state.qualityLabel)")
            .placed(x: 1456.6 + shift, y: 959.8, w: 173.4, h: 60.5)
            iconMenu("info.circle", x: 1652.8 + shift, name: "Info and playback health", control: .info) {
                ForEach(state.healthLines, id: \.self) { Text($0) }
            }
            icon("macbook.and.iphone", x: 1730.4 + shift, name: displayPreferences.t("remote.playOn.button", fallback: "Play on another device"), enabled: onCast != nil || TVParityLaunch.drivesPlayer, control: .cast, action: onCast ?? {})
            if showsFullscreen {
                icon("arrow.up.left.and.arrow.down.right", x: 1808, name: displayPreferences.t("components.player.controls.enterFullscreen", fallback: "Enter fullscreen"), action: onFullscreen ?? {})
            }
        }
    }

    // MARK: Quality matrix

    private static let tiers: [(name: String, height: String, mbps: [Int])] = [
        ("UHD", "2160p", [12, 20, 35]),
        ("FHD", "1080p", [4, 8, 12]),
        ("HD", "720p", [2, 4, 6]),
        ("SD", "480p", [1, 2, 3]),
    ]

    @ViewBuilder
    private var panelBackdrop: some View {
        if let menuBackdrop {
            menuBackdrop
                .blur(radius: 24)
                .saturation(1.2)
        } else {
            Rectangle().fill(.ultraThinMaterial)
        }
    }

    private var qualityMenu: some View {
        let white54 = Color.white.opacity(0.54)
        let columns: [(String, CGFloat)] = [
            (displayPreferences.t("quality.level.low", fallback: "Low"), 1203.3),
            (displayPreferences.t("quality.level.medium", fallback: "Medium"), 1365.9),
            (displayPreferences.t("quality.level.high", fallback: "High"), 1528.5),
        ]
        let qualityHeading = displayPreferences.t("components.player.controls.qualityHeading", fallback: "QUALITY").uppercased()
        let sourceQuality = displayPreferences.t("components.player.controls.sourceQuality", fallback: "Source quality")
        return ZStack(alignment: .topLeading) {
            panelBackdrop
                .placed(x: 0, y: 0, w: 1920, h: 1080, alignment: .topLeading)
                .frame(width: 1920, height: 1080, alignment: .topLeading)
                .mask(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .frame(width: 620, height: 408)
                        .position(x: 1074.8 + 310, y: 540 + 204)
                        .frame(width: 1920, height: 1080, alignment: .topLeading)
                )
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(red: 18 / 255, green: 14 / 255, blue: 17 / 255).opacity(0.9))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .placed(x: 1074.8, y: 540, w: 620, h: 408)
            Text(qualityHeading)
                .font(TVTheme.font(size: 8.64, weight: .heavy))
                .tracking(1.3)
                .foregroundStyle(Color.white.opacity(0.56))
                .parityLayout(text: qualityHeading, size: 8.64, weight: Int(TVTheme.cssWeight(.heavy)), color: Color.white.opacity(0.56), tracking: 1.3)
                .placed(x: 1084.6, y: 549.8, w: 600, h: 28.9)
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DesignTokens.Color.brandPrimary.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(DesignTokens.Color.brandPrimary.opacity(0.55), lineWidth: 1)
                )
                .placed(x: 1084.6, y: 578.7, w: 600.4, h: 60)
            Text(state.qualityLabel)
                .font(TVTheme.font(size: 12.48, weight: .bold))
                .foregroundStyle(Color.white)
                .parityLayout(text: state.qualityLabel, size: 12.48, weight: Int(TVTheme.cssWeight(.bold)), color: Color.white)
                .placed(x: 1095.5, y: 591.4, w: 300, h: 18.7)
            Text(sourceQuality)
                .font(TVTheme.font(size: 9.28, weight: .regular))
                .foregroundStyle(white54)
                .parityLayout(text: sourceQuality, size: 9.28, weight: Int(TVTheme.cssWeight(.regular)), color: white54)
                .placed(x: 1095.5, y: 612, w: 300, h: 13.9)
            Text("\u{2713}")
                .font(TVTheme.font(size: 11.84, weight: .regular))
                .foregroundStyle(DesignTokens.Color.brandPrimary)
                .parityLayout(text: "\u{2713}", size: 11.84, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.brandPrimary)
                .placed(x: 1658.1, y: 599.8, w: 16, h: 17.8)
            ForEach(columns, id: \.0) { column in
                Text(column.0.uppercased())
                    .font(TVTheme.font(size: 10.24, weight: .heavy))
                    .tracking(0.82)
                    .foregroundStyle(white54)
                    .parityLayout(text: column.0.uppercased(), size: 10.24, weight: Int(TVTheme.cssWeight(.heavy)), color: white54, tracking: 0.82)
                    .placed(x: column.1, y: 646.7, w: 156.6, h: 27.5, alignment: .center)
            }
            ForEach(Array(Self.tiers.enumerated()), id: \.offset) { row, tier in
                let top = 680.2 + CGFloat(row) * 66
                Text(tier.name)
                    .font(TVTheme.font(size: 12.16, weight: .heavy))
                    .foregroundStyle(Color.white)
                    .parityLayout(text: tier.name, size: 12.16, weight: Int(TVTheme.cssWeight(.heavy)), color: Color.white)
                    .placed(x: 1088.6, y: top + 13, w: 104.7, h: 18.2)
                Text(tier.height)
                    .font(TVTheme.font(size: 9.28, weight: .regular))
                    .foregroundStyle(white54)
                    .parityLayout(text: tier.height, size: 9.28, weight: Int(TVTheme.cssWeight(.regular)), color: white54)
                    .placed(x: 1088.6, y: top + 33.1, w: 104.7, h: 13.9)
                ForEach(Array(columns.enumerated()), id: \.offset) { column, spec in
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.055))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
                            )
                            .frame(width: 156.6, height: 60)
                        Text("\(tier.mbps[column]) Mbps")
                            .font(TVTheme.font(size: 12.48, weight: .bold))
                            .foregroundStyle(Color.white)
                            .parityLayout(text: "\(tier.mbps[column]) Mbps", size: 12.48, weight: Int(TVTheme.cssWeight(.bold)), color: Color.white)
                            .placed(x: 10.9, y: 12.7, w: 130, h: 18.7)
                        Text(spec.0)
                            .font(TVTheme.font(size: 9.28, weight: .regular))
                            .foregroundStyle(white54)
                            .parityLayout(text: spec.0, size: 9.28, weight: Int(TVTheme.cssWeight(.regular)), color: white54)
                            .placed(x: 10.9, y: 33.3, w: 130, h: 13.9)
                    }
                    .frame(width: 156.6, height: 60, alignment: .topLeading)
                    .placed(x: spec.1, y: top, w: 156.6, h: 60)
                }
            }
        }
    }
}

/// Applies the shared focus binding when the chrome has one (the parity route draws without).
private struct TVOptionalFocusTag: ViewModifier {
    let binding: FocusState<TVPlayerControl?>.Binding?
    let control: TVPlayerControl?

    func body(content: Content) -> some View {
        if let binding, let control { content.focused(binding, equals: control).modifier(TVAppOwnedFocus(binding: binding, control: control)) } else { content }
    }
}

/// While the suite drives the player the app owns the focus: only the control the app last chose can take focus, so the focus
/// engine's own geometric move for the same press has no other candidate to land on and cannot race the app's explicit order.
private struct TVAppOwnedFocus: ViewModifier {
    let binding: FocusState<TVPlayerControl?>.Binding
    let control: TVPlayerControl

    func body(content: Content) -> some View {
        #if os(tvOS)
        if TVParityLaunch.drivesPlayer { content.focusable(binding.wrappedValue == control) } else { content }
        #else
        content
        #endif
    }
}

private struct TVFocusTag: ViewModifier {
    let binding: FocusState<TVPlayerControl?>.Binding?
    let control: TVPlayerControl

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding, equals: control).modifier(TVAppOwnedFocus(binding: binding, control: control))
        } else {
            content
        }
    }
}

/// The scrubber track in local coordinates. When focused it shows the web focus treatment: a 3 px
/// white ring around the track and the thumb enlarged to 24 px, white with an accent ring.
private struct TVScrubberBody: View {
    @Environment(\.isFocused) private var focusedByRemote
    let progress: CGFloat
    /// The parity route draws the static (unfocused) control.
    var showsFocus = true
    private var isFocused: Bool { showsFocus && focusedByRemote }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 1780, height: 6).offset(y: 19)
            Capsule().fill(Color.white.opacity(0.34)).frame(width: 1380, height: 6).offset(y: 19)
            Capsule().fill(DesignTokens.Color.brandPrimary).frame(width: max(progress, 0), height: 6)
                .parityBox("container", fill: DesignTokens.Color.brandPrimary).offset(y: 19)
            if isFocused {
                Capsule().stroke(Color.white, lineWidth: 3).frame(width: 1786, height: 12).offset(x: -3, y: 16)
                Circle().fill(Color.white)
                    .overlay(Circle().stroke(DesignTokens.Color.brandPrimary, lineWidth: 3))
                    .frame(width: 24, height: 24)
                    .offset(x: progress - 12, y: 10)
            } else {
                Circle().fill(DesignTokens.Color.brandPrimary)
                    .frame(width: 15, height: 15)
                    .offset(x: progress - 7.5, y: 14.5)
            }
        }
        .frame(width: 1780, height: 44, alignment: .topLeading)
        .parityAnimation(.easeOut(duration: DesignTokens.FocusMotion.transitionSeconds), value: isFocused)
        #if DEBUG && (os(tvOS) || os(macOS))
        .onChange(of: focusedByRemote) { _, now in TVParityState.setFocus("Seek", now) }
        #endif
    }
}

// MARK: - Remote interaction

/// The focusable controls of the tvOS player chrome.
enum TVPlayerControl: Hashable {
    /// The video itself (web: the player's opening focus, named "video playback surface").
    case surface
    case audio
    case subtitles
    case playlist
    case info
    case scrubber
    case play
    case quality
    case cast
    case close

    /// The menu row in the web's tab order (Left and Right walk it).
    static let menuRow: [TVPlayerControl] = [.audio, .subtitles, .playlist, .quality, .info, .cast]

    /// The part of the menu row Left and Right can reach: a disabled cast control takes no focus.
    static func menuRow(castAvailable: Bool) -> [TVPlayerControl] {
        castAvailable ? menuRow : menuRow.filter { $0 != .cast }
    }
}

enum TVPlayerSelectAction: Equatable {
    case togglePlayPause
    case openQualityMenu
    case close
}

/// Remote behaviour of the player chrome as a pure state machine, so the BACK sequence, SELECT on the
/// scrubber and focus retention across seeks are testable without a UI.
///
/// BACK (Menu) closes an open panel first, returning focus to the control that opened it; the next BACK
/// hides the controls; only a BACK with the controls hidden exits playback.
struct TVPlayerInteraction: Equatable {
    enum BackResult: Equatable {
        case closedMenu
        case hidControls
        case exit
    }

    var focus: TVPlayerControl? = .surface
    var controlsVisible = true
    var menuOpen = false
    /// The open icon menu panel (parity runs): Back closes it first and leaves focus on the control that opened it.
    var panel: String?

    mutating func back() -> BackResult {
        if panel != nil {
            panel = nil
            return .closedMenu
        }
        if menuOpen {
            menuOpen = false
            focus = .quality
            return .closedMenu
        }
        if controlsVisible {
            controlsVisible = false
            return .hidControls
        }
        return .exit
    }

    /// Any remote activity reveals hidden controls; focus returns to where the user left it.
    mutating func reveal() {
        controlsVisible = true
        if focus == nil { focus = .play }
    }

    mutating func openQualityMenu() {
        menuOpen = true
        focus = .quality
    }

    /// SELECT on the scrubber only toggles play/pause: no scrub commit, no focus change.
    mutating func select() -> TVPlayerSelectAction? {
        guard controlsVisible else {
            reveal()
            return nil
        }
        switch focus {
        case .audio, .subtitles, .playlist, .info, .cast: return nil
        case .surface, .scrubber, .play: return .togglePlayPause
        case .quality:
            openQualityMenu()
            return .openQualityMenu
        case .close: return .close
        case nil: return nil
        }
    }

    /// A seek (left/right) never moves focus; the scrubber keeps it after the seek commits.
    mutating func seeked() {
        controlsVisible = true
    }
}

/// What the tvOS player stage shows per playback state. Pressing Play mounts the chrome at once; there is
/// no interstitial. Only a failure replaces the stage, and the spinner is the only loading affordance.
enum TVPlayerStage: Equatable {
    case chrome(videoAttached: Bool, spinner: Bool)
    case failed(String)

    static func resolve(_ state: TVPlayerViewModel.State) -> TVPlayerStage {
        switch state {
        case .idle, .negotiating: return .chrome(videoAttached: false, spinner: true)
        case .ready: return .chrome(videoAttached: true, spinner: false)
        case .failed(let message): return .failed(message)
        }
    }
}

extension View {
    /// The Mac's focus is its own engine, not a SwiftUI focus the labels can read: name the control in parity-state.json
    /// (applied outside the Button, where the focus target reads it). tvOS reads `parityFocusTag` inside the label.
    @ViewBuilder fileprivate func macPlayerTag(_ title: String, preferred: Bool = false, name: String? = nil) -> some View {
        #if os(macOS)
        environment(\.macParityTag, MacParityTag(title: title, id: "player-" + title, rail: nil, index: nil, gridPosition: nil))
            .environment(\.macPreferredFocus, preferred)
            .environment(\.macFocusName, name)
        #else
        self
        #endif
    }

    /// A menu button is not one of the module's shadowed Buttons: on the Mac it needs to be made a focus target as well.
    @ViewBuilder fileprivate func macPlayerMenuTarget(_ title: String, name: String? = nil) -> some View {
        #if os(macOS)
        macFocusTarget().macPlayerTag(title, name: name)
        #else
        self
        #endif
    }
}

extension View {
    /// The video itself as the player's opening focus (web: "video playback surface"): from it Left reaches Play, Right the first
    /// menu control (audio) and Up the seek bar. On tvOS the surface carries these moves in TVPlayerView.
    @ViewBuilder func macPlayerSurfaceTarget(activate: (() -> Void)? = nil) -> some View {
        #if os(macOS)
        macFocusTarget(activate: activate)
            .environment(\.macParityTag, MacParityTag(title: "video playback surface", id: "player-surface", rail: nil, index: nil, gridPosition: nil))
            .environment(\.macPreferredFocus, true)
            .environment(\.macFocusName, "surface")
            .environment(\.macRoutes, [.left: "play", .right: "audio", .up: "seek"])
        #else
        self
        #endif
    }
}
