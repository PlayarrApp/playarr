import Foundation

/// Human labels for player audio tracks, matching the web (`lib/trackLabels.ts`)
/// and Android (`PlayarrTrackLabels.kt`) clients: language name, distinguishing
/// title (e.g. Commentary, dub note), codec label (preferring the server's
/// profile-refined `codec_label`), and channel layout joined with " · ".
public enum AudioTrackLabels {
    private static let separator = " \u{00B7} "
    private static let bibliographic: [String: String] = [
        "fre": "fra", "ger": "deu", "dut": "nld", "chi": "zho", "cze": "ces", "gre": "ell", "ice": "isl", "mac": "mkd",
        "mao": "mri", "may": "msa", "per": "fas", "rum": "ron", "slo": "slk", "tib": "bod", "wel": "cym", "arm": "hye",
        "baq": "eus", "bur": "mya", "geo": "kat", "alb": "sqi",
    ]

    public static func languageName(_ code: String?) -> String? {
        guard let trimmed = code?.trimmingCharacters(in: .whitespaces).lowercased(),
              !trimmed.isEmpty,
              trimmed != "und" else { return nil }
        let canonical = bibliographic[trimmed] ?? trimmed
        if let name = Locale(identifier: "en").localizedString(forLanguageCode: canonical),
           name.lowercased() != canonical {
            return name.prefix(1).uppercased() + name.dropFirst()
        }
        return trimmed
    }

    public static func title(_ label: String, code: String?, name: String?) -> String? {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        let normalised = trimmed.lowercased()
        if normalised == code?.trimmingCharacters(in: .whitespaces).lowercased() { return nil }
        if let name, normalised.contains(name.lowercased()) { return nil }
        if normalised.range(of: #"^(audio|subtitles?)\s*\d+$"#, options: .regularExpression) != nil { return nil }
        return trimmed
    }

    public static func codecName(_ codec: String?) -> String? {
        guard let value = codec?.trimmingCharacters(in: .whitespaces).lowercased(),
              !value.isEmpty else { return nil }
        if value.hasPrefix("pcm") { return "PCM" }
        switch value {
        case "ac3": return "AC3"
        case "eac3": return "E-AC3"
        case "truehd": return "TrueHD"
        case "opus": return "Opus"
        case "vorbis": return "Vorbis"
        default: return value.uppercased()
        }
    }

    public static func channelLayout(_ channels: Int?) -> String? {
        switch channels {
        case nil, 0: return nil
        case 1: return "Mono"
        case 2: return "Stereo"
        case 3: return "2.1"
        case 4: return "4.0"
        case 5: return "5.0"
        case 6: return "5.1"
        case 7: return "6.1"
        case 8: return "7.1"
        default: return "\(channels ?? 0) ch"
        }
    }

    public static func audio(
        label: String,
        language: String?,
        codec: String?,
        codecLabel: String? = nil,
        channels: Int?
    ) -> String {
        let name = languageName(language)
        let refined = codecLabel?.trimmingCharacters(in: .whitespaces)
        let displayCodec = (refined?.isEmpty == false) ? refined : codecName(codec)
        let parts = [name, title(label, code: language, name: name), displayCodec, channelLayout(channels)]
            .compactMap { $0 }
        return parts.isEmpty ? label : parts.joined(separator: separator)
    }

    public static func audio(_ track: PlaybackAudioTrackOption) -> String {
        audio(
            label: track.label,
            language: track.language,
            codec: track.codec,
            codecLabel: track.codecLabel,
            channels: track.channels.map(Int.init)
        )
    }
}
