using System;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using Playarr.Core.Models;

namespace Playarr.Core.Playback
{
    /// <summary>
    /// Human labels for player audio tracks, matching the web (<c>lib/trackLabels.ts</c>)
    /// and Android (<c>PlayarrTrackLabels.kt</c>) clients: language name, distinguishing
    /// title, codec label (preferring <see cref="PlaybackTrackOption.CodecLabel"/>), and
    /// channel layout joined with " · ".
    /// </summary>
    public static class TrackLabels
    {
        private const string Separator = " \u00B7 ";

        private static readonly IReadOnlyDictionary<string, string> LanguageNames =
            new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                ["eng"] = "English", ["en"] = "English",
                ["spa"] = "Spanish", ["es"] = "Spanish",
                ["fra"] = "French", ["fre"] = "French", ["fr"] = "French",
                ["deu"] = "German", ["ger"] = "German", ["de"] = "German",
                ["ita"] = "Italian", ["it"] = "Italian",
                ["por"] = "Portuguese", ["pt"] = "Portuguese",
                ["jpn"] = "Japanese", ["ja"] = "Japanese",
                ["kor"] = "Korean", ["ko"] = "Korean",
                ["zho"] = "Chinese", ["chi"] = "Chinese", ["zh"] = "Chinese",
                ["hin"] = "Hindi", ["hi"] = "Hindi",
                ["ara"] = "Arabic", ["ar"] = "Arabic",
                ["tha"] = "Thai", ["th"] = "Thai",
                ["rus"] = "Russian", ["ru"] = "Russian",
                ["nld"] = "Dutch", ["dut"] = "Dutch", ["nl"] = "Dutch",
                ["swe"] = "Swedish", ["sv"] = "Swedish",
                ["nor"] = "Norwegian", ["no"] = "Norwegian",
                ["dan"] = "Danish", ["da"] = "Danish",
                ["fin"] = "Finnish", ["fi"] = "Finnish",
                ["pol"] = "Polish", ["pl"] = "Polish",
                ["tur"] = "Turkish", ["tr"] = "Turkish",
                ["heb"] = "Hebrew", ["he"] = "Hebrew",
                ["ell"] = "Greek", ["gre"] = "Greek", ["el"] = "Greek",
                ["ces"] = "Czech", ["cze"] = "Czech", ["cs"] = "Czech",
                ["hun"] = "Hungarian", ["hu"] = "Hungarian",
                ["ron"] = "Romanian", ["rum"] = "Romanian", ["ro"] = "Romanian",
                ["ukr"] = "Ukrainian", ["uk"] = "Ukrainian",
                ["vie"] = "Vietnamese", ["vi"] = "Vietnamese",
                ["ind"] = "Indonesian", ["id"] = "Indonesian",
            };

        private static readonly Regex GenericTrackTitle =
            new Regex(@"^(audio|subtitles?)\s*\d+$", RegexOptions.IgnoreCase | RegexOptions.Compiled);

        public static string? LanguageName(string? code)
        {
            var trimmed = code?.Trim().ToLowerInvariant();
            if (string.IsNullOrEmpty(trimmed) || trimmed == "und")
                return null;
            return LanguageNames.TryGetValue(trimmed, out var name) ? name : trimmed;
        }

        public static string? TrackTitle(string? label, string? code, string? languageName)
        {
            var trimmed = label?.Trim();
            if (string.IsNullOrEmpty(trimmed))
                return null;
            var normalised = trimmed.ToLowerInvariant();
            if (!string.IsNullOrEmpty(code) && normalised == code.Trim().ToLowerInvariant())
                return null;
            if (!string.IsNullOrEmpty(languageName) && normalised.Contains(languageName.ToLowerInvariant()))
                return null;
            if (GenericTrackTitle.IsMatch(normalised))
                return null;
            return trimmed;
        }

        public static string? AudioCodecName(string? codec)
        {
            var value = codec?.Trim().ToLowerInvariant();
            if (string.IsNullOrEmpty(value))
                return null;
            if (value.StartsWith("pcm", StringComparison.Ordinal))
                return "PCM";
            return value switch
            {
                "ac3" => "AC3",
                "eac3" => "E-AC3",
                "truehd" => "TrueHD",
                "opus" => "Opus",
                "vorbis" => "Vorbis",
                _ => value.ToUpperInvariant(),
            };
        }

        public static string? ChannelLayout(int? channels)
        {
            if (channels is null || channels <= 0)
                return null;
            return channels.Value switch
            {
                1 => "Mono",
                2 => "Stereo",
                3 => "2.1",
                4 => "4.0",
                5 => "5.0",
                6 => "5.1",
                7 => "6.1",
                8 => "7.1",
                _ => $"{channels.Value} ch",
            };
        }

        /// <summary>
        /// The track the audio button names, as on web: the selected one, otherwise the first.
        /// Null only when the title has no audio track, which is when the button is disabled.
        /// </summary>
        public static PlaybackTrackOption? ActiveAudioTrack(IEnumerable<PlaybackTrackOption> tracks, string? selectedId)
        {
            PlaybackTrackOption? first = null;
            foreach (var track in tracks)
            {
                if (track.Id == selectedId) return track;
                first ??= track;
            }

            return first;
        }

        public static string AudioTrackLabel(PlaybackTrackOption track)
        {
            var language = LanguageName(track.Language);
            var title = TrackTitle(track.Label, track.Language, language);
            var refined = track.CodecLabel?.Trim();
            var codec = !string.IsNullOrEmpty(refined) ? refined : AudioCodecName(track.Codec);
            var layout = ChannelLayout(track.Channels);

            var parts = new List<string>(4);
            if (language is not null) parts.Add(language);
            if (title is not null) parts.Add(title);
            if (codec is not null) parts.Add(codec);
            if (layout is not null) parts.Add(layout);

            return parts.Count > 0 ? string.Join(Separator, parts) : (track.Label ?? track.Id);
        }
    }
}
