using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.Serialization;
using Newtonsoft.Json;
using Playarr.Core.Networking;

namespace Playarr.Core.Models
{
    /// <summary>
    /// What kind of thing a <see cref="Work"/> is. Mirrors
    /// <c>playarr_model::WorkKind</c>.
    /// </summary>
    [JsonConverter(typeof(TolerantEnumConverter))]
    public enum WorkKind
    {
        /// <summary>A kind this build does not know. See <see cref="TolerantEnumConverter"/>.</summary>
        Unknown = 0,

        [EnumMember(Value = "movie")] Movie,
        [EnumMember(Value = "series")] Series,
        [EnumMember(Value = "site")] Site,
        [EnumMember(Value = "artist")] Artist,
        [EnumMember(Value = "author")] Author,
    }

    /// <summary>How much of a work has actually landed on disk.</summary>
    [JsonConverter(typeof(TolerantEnumConverter))]
    public enum Availability
    {
        [EnumMember(Value = "unknown")] Unknown = 0,
        [EnumMember(Value = "pending")] Pending,
        [EnumMember(Value = "processing")] Processing,
        [EnumMember(Value = "partially_available")] PartiallyAvailable,
        [EnumMember(Value = "available")] Available,
        [EnumMember(Value = "deleted")] Deleted,
    }

    [JsonConverter(typeof(TolerantEnumConverter))]
    public enum ImageKind
    {
        Unknown = 0,

        [EnumMember(Value = "poster")] Poster,
        [EnumMember(Value = "backdrop")] Backdrop,
        [EnumMember(Value = "banner")] Banner,
        [EnumMember(Value = "logo")] Logo,
        [EnumMember(Value = "thumb")] Thumb,
    }

    public sealed class ImageAsset
    {
        [JsonProperty("kind")] public ImageKind Kind { get; set; }

        [JsonProperty("url")] public string Url { get; set; } = string.Empty;

        [JsonProperty("width")] public int? Width { get; set; }

        [JsonProperty("height")] public int? Height { get; set; }
    }

    /// <summary>
    /// An identifier for this work at an external metadata provider.
    /// </summary>
    /// <remarks>
    /// The server models the provider as an externally-tagged Rust enum, so
    /// a first-class provider arrives as a bare string (<c>"tmdb"</c>) while
    /// anything else arrives as <c>{"other": "anidb"}</c>. Both shapes are
    /// flattened here into a single <see cref="Provider"/> string, because no
    /// screen in this client branches on the provider -- it only ever
    /// displays or forwards it.
    /// </remarks>
    [JsonConverter(typeof(ExternalRefConverter))]
    public sealed class ExternalRef
    {
        public string Provider { get; set; } = string.Empty;

        public string ExternalId { get; set; } = string.Empty;
    }

    internal sealed class ExternalRefConverter : JsonConverter
    {
        public override bool CanConvert(Type objectType) => objectType == typeof(ExternalRef);

        public override object? ReadJson(
            JsonReader reader,
            Type objectType,
            object? existingValue,
            JsonSerializer serializer)
        {
            var token = Newtonsoft.Json.Linq.JObject.Load(reader);
            var provider = token["provider"];

            return new ExternalRef
            {
                // A bare string for a known provider; {"other": "..."} otherwise.
                Provider = provider?.Type == Newtonsoft.Json.Linq.JTokenType.Object
                    ? provider["other"]?.ToObject<string>() ?? string.Empty
                    : provider?.ToObject<string>() ?? string.Empty,
                ExternalId = token["external_id"]?.ToObject<string>() ?? string.Empty,
            };
        }

        public override void WriteJson(JsonWriter writer, object? value, JsonSerializer serializer)
        {
            if (value is not ExternalRef reference)
            {
                writer.WriteNull();
                return;
            }

            writer.WriteStartObject();
            writer.WritePropertyName("provider");
            writer.WriteValue(reference.Provider);
            writer.WritePropertyName("external_id");
            writer.WriteValue(reference.ExternalId);
            writer.WriteEndObject();
        }
    }

    /// <summary>
    /// One catalog entry -- a film, a series, an artist, an author, a site.
    /// Mirrors <c>playarr_model::Work</c>.
    /// </summary>
    public sealed class Work
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("kind")] public WorkKind Kind { get; set; }

        [JsonProperty("external_refs")] public IList<ExternalRef> ExternalRefs { get; set; } = new List<ExternalRef>();

        [JsonProperty("title")] public string Title { get; set; } = string.Empty;

        [JsonProperty("sort_title")] public string SortTitle { get; set; } = string.Empty;

        [JsonProperty("overview")] public string? Overview { get; set; }

        [JsonProperty("images")] public IList<ImageAsset> Images { get; set; } = new List<ImageAsset>();

        [JsonProperty("genres")] public IList<string> Genres { get; set; } = new List<string>();

        [JsonProperty("tags")] public IList<string> Tags { get; set; } = new List<string>();

        [JsonProperty("added_at")] public DateTimeOffset AddedAt { get; set; }

        [JsonProperty("monitored")] public bool Monitored { get; set; }

        [JsonProperty("availability")] public Availability Availability { get; set; }

        /// <summary>ISO release date; the only source of a title's year (never <see cref="AddedAt"/>).</summary>
        [JsonProperty("release_date")] public string? ReleaseDate { get; set; }

        /// <summary>ISO date a series ended; set by the server only once the source reports it ended.</summary>
        [JsonProperty("end_date")] public string? EndDate { get; set; }

        /// <summary>
        /// Client-side only: on Home's On deck rail a series is shown as the episode to resume, with its season. Never
        /// serialised.
        /// </summary>
        [JsonIgnore] public Episode? OnDeckEpisode { get; set; }

        [JsonIgnore] public int OnDeckSeason { get; set; }

        [JsonIgnore] public ResumePlan? StackedResumePlan { get; set; }

        /// <summary>Client-side only: how far a part-watched title is (0..100), drawn as the card's progress line; null otherwise.</summary>
        [JsonIgnore] public double? WatchPercent { get; set; }

        /// <summary>Client-side only: the card shows the brand dot for a title with no watch history (web <c>WatchStateOverlay</c>).</summary>
        [JsonIgnore] public bool ShowUnwatched { get; set; }

        /// <summary>
        /// The best artwork of <paramref name="kind"/>, or <c>null</c>. A
        /// convenience for the tile and detail views, which both want "the
        /// poster" without caring that the server returns a list.
        /// </summary>
        public ImageAsset? Image(ImageKind kind)
        {
            foreach (var image in Images)
            {
                if (image.Kind == kind)
                {
                    return image;
                }
            }

            return null;
        }
    }

    /// <summary>Alphabet grouping and jump selection for the library's A-Z rail.</summary>
    public static class LibraryAlphabet
    {
        private const string Ascending = "#ABCDEFGHIJKLMNOPQRSTUVWXYZ";

        /// <summary>Returns the title's first normalized A-Z letter, or # for symbols and empty titles.</summary>
        public static char LetterFor(Work work)
        {
            var title = (string.IsNullOrWhiteSpace(work.SortTitle) ? work.Title : work.SortTitle).Trim();
            if (title.Length == 0) return '#';
            var first = title.Normalize(System.Text.NormalizationForm.FormD)
                .FirstOrDefault(c => System.Globalization.CharUnicodeInfo.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark);
            first = char.ToUpperInvariant(first);
            return first >= 'A' && first <= 'Z' ? first : '#';
        }

        /// <summary>Finds the first title at or after a letter in the current sort order, or the final title.</summary>
        public static int FindJumpIndex(IReadOnlyList<Work> works, char letter, bool descending)
        {
            if (works.Count == 0) return -1;
            var alphabet = descending ? new string(Ascending.Reverse().ToArray()) : Ascending;
            var targetPosition = alphabet.IndexOf(letter);
            if (targetPosition < 0) return -1;
            for (var i = 0; i < works.Count; i++)
            {
                if (alphabet.IndexOf(LetterFor(works[i])) >= targetPosition) return i;
            }
            return works.Count - 1;
        }
    }

    /// <summary>Decides whether a library refresh may reclaim focus and which work should receive it.</summary>
    public static class LibraryFocusRestore
    {
        public static Guid? ResolveTarget(IReadOnlyList<Guid> orderedIds, Guid? retainedId, bool gridOwnedFocus, bool userMoved)
        {
            if (!gridOwnedFocus || userMoved || orderedIds.Count == 0)
            {
                return null;
            }

            if (retainedId is Guid retained && orderedIds.Contains(retained))
            {
                return retained;
            }

            return orderedIds[0];
        }

        /// <summary>Leaves an outstanding claim active while its item container is not realised.</summary>
        public static bool ShouldContinueClaim(bool gridOwnedFocus, bool userMoved) => gridOwnedFocus && !userMoved;

        public static bool IsFocusComplete(Guid? focusedId, Guid targetId, bool userMoved) => !userMoved && focusedId == targetId;
    }

    /// <summary>Tracks the first library focus claim until it settles or the user cancels it.</summary>
    public sealed class LibraryInitialFocusState
    {
        public bool IsPending { get; private set; }
        public bool WasCancelledByUser { get; private set; }
        public bool ShouldStartClaim => IsPending && !WasCancelledByUser;

        public void Begin()
        {
            IsPending = true;
            WasCancelledByUser = false;
        }

        public void Settle() => IsPending = false;

        public bool CancelForUserInput()
        {
            var wasPending = IsPending;
            IsPending = false;
            WasCancelledByUser = true;
            return wasPending;
        }

        public bool ShouldCaptureRefresh(bool refreshPending, bool resultsOrLoadingChanged, bool gridOwnedFocus) =>
            !refreshPending && !IsPending && resultsOrLoadingChanged && gridOwnedFocus;
    }

    public sealed class CatalogPage
    {
        [JsonProperty("items")] public IList<Work> Items { get; set; } = new List<Work>();

        [JsonProperty("total")] public long? Total { get; set; }
    }

    public sealed class Season
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("series_work_id")] public Guid SeriesWorkId { get; set; }

        [JsonProperty("season_number")] public int SeasonNumber { get; set; }

        [JsonProperty("title")] public string? Title { get; set; }

        [JsonProperty("overview")] public string? Overview { get; set; }

        [JsonProperty("monitored")] public bool Monitored { get; set; }

        [JsonProperty("availability")] public Availability Availability { get; set; }
    }

    public sealed class Episode
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("season_id")] public Guid SeasonId { get; set; }

        [JsonProperty("episode_number")] public int EpisodeNumber { get; set; }

        [JsonProperty("title")] public string? Title { get; set; }

        [JsonProperty("overview")] public string? Overview { get; set; }

        [JsonProperty("air_date")] public string? AirDate { get; set; }

        [JsonProperty("runtime_minutes")] public int? RuntimeMinutes { get; set; }

        [JsonProperty("images")] public IList<ImageAsset> Images { get; set; } = new List<ImageAsset>();

        [JsonProperty("monitored")] public bool Monitored { get; set; }

        [JsonProperty("availability")] public Availability Availability { get; set; }
    }

    /// <summary>
    /// An episode plus the media file that actually plays it.
    /// <see cref="MediaFileId"/> is <c>null</c> until a file has synced.
    /// </summary>
    public sealed class EpisodeDetail
    {
        [JsonProperty("episode")] public Episode Episode { get; set; } = new Episode();

        [JsonProperty("media_file_id")] public Guid? MediaFileId { get; set; }

        [JsonProperty("runtime_ms")] public long? RuntimeMs { get; set; }
    }

    public sealed class SeasonDetail
    {
        [JsonProperty("season")] public Season Season { get; set; } = new Season();

        [JsonProperty("episodes")] public IList<EpisodeDetail> Episodes { get; set; } = new List<EpisodeDetail>();
    }

    /// <summary>
    /// A work's playable children, discriminated by the parent's kind.
    /// </summary>
    /// <remarks>
    /// The server serialises this as an externally-tagged Rust enum: the
    /// bare string <c>"Movie"</c> for a film (whose playable leaf is the
    /// work itself, via <see cref="WorkDetail.MediaFileId"/>), or a
    /// single-key object such as <c>{"Series": [...]}</c> otherwise. This
    /// client only renders series children today, so album and book payloads
    /// are recognised and counted but not modelled in detail.
    /// </remarks>
    [JsonConverter(typeof(WorkChildrenConverter))]
    public sealed class WorkChildren
    {
        public WorkKind ParentKind { get; set; } = WorkKind.Movie;

        public IList<SeasonDetail> Seasons { get; set; } = new List<SeasonDetail>();
    }

    internal sealed class WorkChildrenConverter : JsonConverter
    {
        public override bool CanConvert(Type objectType) => objectType == typeof(WorkChildren);

        public override object? ReadJson(
            JsonReader reader,
            Type objectType,
            object? existingValue,
            JsonSerializer serializer)
        {
            if (reader.TokenType == JsonToken.String)
            {
                // "Movie" -- no children; the work is its own playable leaf.
                return new WorkChildren { ParentKind = WorkKind.Movie };
            }

            var token = Newtonsoft.Json.Linq.JObject.Load(reader);

            if (token["Series"] is { } series)
            {
                return new WorkChildren
                {
                    ParentKind = WorkKind.Series,
                    Seasons = series.ToObject<List<SeasonDetail>>(serializer) ?? new List<SeasonDetail>(),
                };
            }

            if (token["Artist"] is not null)
            {
                return new WorkChildren { ParentKind = WorkKind.Artist };
            }

            if (token["Author"] is not null)
            {
                return new WorkChildren { ParentKind = WorkKind.Author };
            }

            return new WorkChildren { ParentKind = WorkKind.Unknown };
        }

        public override bool CanWrite => false;

        public override void WriteJson(JsonWriter writer, object? value, JsonSerializer serializer) =>
            throw new NotSupportedException("WorkChildren is response-only");
    }

    public sealed class WorkDetail
    {
        [JsonProperty("work")] public Work Work { get; set; } = new Work();

        [JsonProperty("children")] public WorkChildren Children { get; set; } = new WorkChildren();

        /// <summary>
        /// The playable leaf for a film. Always <c>null</c> for series,
        /// artist and author works -- their leaves are their children -- and
        /// <c>null</c> for a film too until a file has synced for it.
        /// </summary>
        [JsonProperty("media_file_id")] public Guid? MediaFileId { get; set; }

        [JsonProperty("runtime_ms")] public long? RuntimeMs { get; set; }

        /// <summary>
        /// Every playable file of the work with its runtime: the film itself, or each episode with a file. What the
        /// web's "Mark as Watched/Unwatched" updates (MediaContextMenu <c>playableLeaves</c>).
        /// </summary>
        public IList<(Guid MediaFileId, long RuntimeMs)> PlayableLeaves()
        {
            var leaves = new List<(Guid, long)>();
            if (MediaFileId is { } film)
            {
                leaves.Add((film, RuntimeMs ?? 0));
            }

            foreach (var season in Children.Seasons)
            {
                foreach (var episode in season.Episodes)
                {
                    if (episode.MediaFileId is { } file)
                    {
                        leaves.Add((file, episode.RuntimeMs ?? 0));
                    }
                }
            }

            return leaves;
        }
    }

    public sealed class AvailableProfile
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("username")] public string Username { get; set; } = string.Empty;

        [JsonProperty("display_name")] public string DisplayName { get; set; } = string.Empty;

        [JsonProperty("pin_locked")] public bool PinLocked { get; set; }

        [JsonProperty("is_current")] public bool IsCurrent { get; set; }
    }

    /// <summary>The account's profile avatar preference: a preset id, or a resized JPEG data URL.</summary>
    public sealed class ProfileAvatarPreference
    {
        [JsonProperty("kind")] public string Kind { get; set; } = string.Empty;

        [JsonProperty("value")] public string Value { get; set; } = string.Empty;
    }

    public sealed class ProfilePinSettingResponse
    {
        [JsonProperty("pin_locked")] public bool PinLocked { get; set; }
    }

    public sealed class ProfileAvatarSettingResponse
    {
        [JsonProperty("preference")] public ProfileAvatarPreference? Preference { get; set; }
    }

    /// <summary>One server-computed Home rail (<c>GET /api/v1/home/rails</c>); empty rails are omitted, titles localised.</summary>
    public sealed class HomeRail
    {
        [JsonProperty("id")] public string Id { get; set; } = string.Empty;

        [JsonProperty("kind")] public string Kind { get; set; } = string.Empty;

        [JsonProperty("library")] public string? Library { get; set; }

        [JsonProperty("title")] public string Title { get; set; } = string.Empty;

        [JsonProperty("title_key")] public string TitleKey { get; set; } = string.Empty;

        [JsonProperty("items")] public IList<Work> Items { get; set; } = new List<Work>();

        [JsonProperty("total")] public int Total { get; set; }
    }

    /// <summary>One rail of <c>GET /api/v1/home/rails/preferences</c>: every rail the admin enabled, in the caller's order.</summary>
    public sealed class RailPreferenceEntry
    {
        [JsonProperty("id")] public Guid Id { get; set; }
        [JsonProperty("title")] public string Title { get; set; } = string.Empty;
        [JsonProperty("hidden")] public bool Hidden { get; set; }
    }

    public sealed class RailPreferencesResponse
    {
        [JsonProperty("rails")] public IList<RailPreferenceEntry> Rails { get; set; } = new List<RailPreferenceEntry>();
    }

    /// <summary>A chapter embedded in the media container (<c>GET /api/v1/media/{id}/chapters</c>).</summary>
    public sealed class MediaChapter
    {
        [JsonProperty("index")] public int Index { get; set; }

        [JsonProperty("title")] public string? Title { get; set; }

        [JsonProperty("start_ms")] public long StartMs { get; set; }

        [JsonProperty("end_ms")] public long? EndMs { get; set; }
    }

    /// <summary>One place to pick a series up: the plan's target and each chooser option.</summary>
    public sealed class ResumeOption
    {
        [JsonProperty("kind")] public string Kind { get; set; } = string.Empty;

        [JsonProperty("episode_id")] public Guid EpisodeId { get; set; }

        [JsonProperty("media_file_id")] public Guid? MediaFileId { get; set; }

        [JsonProperty("label")] public string Label { get; set; } = string.Empty;

        [JsonProperty("title")] public string? Title { get; set; }

        [JsonProperty("position_ms")] public long PositionMs { get; set; }

        [JsonProperty("progress_percent")] public int ProgressPercent { get; set; }

        [JsonProperty("last_watched_at")] public string? LastWatchedAt { get; set; }
    }

    /// <summary>The server's plan for a series' primary button: <c>action</c> is "start", "restart" or "resume".</summary>
    public sealed class ResumePlan
    {
        [JsonProperty("series_work_id")] public Guid SeriesWorkId { get; set; }

        [JsonProperty("action")] public string Action { get; set; } = string.Empty;

        [JsonProperty("needs_choice")] public bool NeedsChoice { get; set; }

        [JsonProperty("target")] public ResumeOption? Target { get; set; }

        [JsonProperty("options")] public IList<ResumeOption> Options { get; set; } = new List<ResumeOption>();

        [JsonIgnore] public bool IsStacked => NeedsChoice && Options.Count > 1;
    }

    public sealed class Person
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("name")] public string Name { get; set; } = string.Empty;

        [JsonProperty("headshot_url")] public string? HeadshotUrl { get; set; }
    }

    public sealed class Credit
    {
        [JsonProperty("id")] public Guid Id { get; set; }

        [JsonProperty("person")] public Person Person { get; set; } = new Person();

        [JsonProperty("character")] public string? Character { get; set; }

        [JsonProperty("job")] public string? Job { get; set; }
    }

    /// <summary><c>GET /api/v1/catalog/{id}/credits</c>.</summary>
    public sealed class WorkCredits
    {
        [JsonProperty("cast")] public IList<Credit> Cast { get; set; } = new List<Credit>();

        [JsonProperty("crew")] public IList<Credit> Crew { get; set; } = new List<Credit>();
    }

    /// <summary>A choice in the playback-options drawer: a quality, audio track or subtitle track.</summary>
    public sealed class PlaybackChoice
    {
        [JsonProperty("id")] public string Id { get; set; } = string.Empty;

        [JsonProperty("label")] public string Label { get; set; } = string.Empty;
    }

    public sealed class MediaPlaybackPreferences
    {
        [JsonProperty("quality_id")] public string? QualityId { get; set; }

        [JsonProperty("audio_track_id")] public string? AudioTrackId { get; set; }

        [JsonProperty("subtitle_track_id")] public string? SubtitleTrackId { get; set; }
    }

    public sealed class MediaPlaybackOptions
    {
        [JsonProperty("quality_options")] public IList<PlaybackChoice> QualityOptions { get; set; } = new List<PlaybackChoice>();

        [JsonProperty("audio_tracks")] public IList<PlaybackChoice> AudioTracks { get; set; } = new List<PlaybackChoice>();

        [JsonProperty("subtitle_tracks")] public IList<PlaybackChoice> SubtitleTracks { get; set; } = new List<PlaybackChoice>();

        [JsonProperty("preferences")] public MediaPlaybackPreferences Preferences { get; set; } = new MediaPlaybackPreferences();
    }

    public sealed class HomeRailsResponse
    {
        [JsonProperty("rails")] public IList<HomeRail> Rails { get; set; } = new List<HomeRail>();

        [JsonProperty("lang")] public string Lang { get; set; } = string.Empty;
    }

    /// <summary>Card captions, matching the web's <c>lib/workYear.ts</c>.</summary>
    public static class WorkLabels
    {
        /// <summary>"2011", or "2011–2019" for a series that ended in a later year; null without a release year.</summary>
        public static string? YearRange(Work work)
        {
            var start = YearOf(work.ReleaseDate);
            if (start == null)
            {
                return null;
            }

            var end = YearOf(work.EndDate);
            return end != null && end > start ? $"{start}\u2013{end}" : start.Value.ToString(System.Globalization.CultureInfo.InvariantCulture);
        }

        /// <summary>The web On deck caption for an episode card: "Series title · S02:E03".</summary>
        public static string OnDeckCaption(Work series) =>
            $"{series.Title} \u00b7 S{series.OnDeckSeason:00}:E{series.OnDeckEpisode?.EpisodeNumber ?? 0:00}";

        /// <summary>"Movie · 2019" or "Series · 2011–2019"; the bare kind label when no year is known.</summary>
        public static string KindWithYear(Work work)
        {
            var label = KindLabel(work.Kind);
            var years = YearRange(work);
            return years == null ? label : label.Length == 0 ? years : $"{label} \u00b7 {years}";
        }

        /// <summary>
        /// Library title order, as the web's <c>Intl.Collator(undefined, {numeric: true, sensitivity: "base"})</c> on
        /// <c>sort_title || title</c>: case-insensitive, digit runs compared as numbers ("2 …" before "10 …").
        /// </summary>
        public static int CompareTitles(Work a, Work b) =>
            NaturalCompare(
                string.IsNullOrEmpty(a.SortTitle) ? a.Title : a.SortTitle,
                string.IsNullOrEmpty(b.SortTitle) ? b.Title : b.SortTitle);

        public static int NaturalCompare(string x, string y)
        {
            int i = 0, j = 0;
            while (i < x.Length && j < y.Length)
            {
                if (char.IsDigit(x[i]) && char.IsDigit(y[j]))
                {
                    int si = i, sj = j;
                    while (i < x.Length && char.IsDigit(x[i])) i++;
                    while (j < y.Length && char.IsDigit(y[j])) j++;
                    var nx = x.Substring(si, i - si).TrimStart('0');
                    var ny = y.Substring(sj, j - sj).TrimStart('0');
                    var c = nx.Length != ny.Length ? nx.Length.CompareTo(ny.Length) : string.CompareOrdinal(nx, ny);
                    if (c != 0) return c;
                    continue;
                }

                var d = string.Compare(x[i].ToString(), y[j].ToString(), System.Globalization.CultureInfo.InvariantCulture,
                    System.Globalization.CompareOptions.IgnoreCase | System.Globalization.CompareOptions.IgnoreNonSpace);
                if (d != 0) return d;
                i++; j++;
            }

            return (x.Length - i).CompareTo(y.Length - j);
        }

        /// <summary>Singular kind label ("Movie", "Series"); empty for kinds the web does not label.</summary>
        public static string KindLabel(WorkKind kind) => kind switch
        {
            WorkKind.Movie => "Movie",
            WorkKind.Series => "Series",
            WorkKind.Artist => "Artist",
            WorkKind.Author => "Author",
            _ => string.Empty,
        };

        private static int? YearOf(string? value)
        {
            if (string.IsNullOrEmpty(value)
                || !DateTimeOffset.TryParse(value, System.Globalization.CultureInfo.InvariantCulture,
                    System.Globalization.DateTimeStyles.AssumeUniversal, out var date))
            {
                return null;
            }

            var year = date.UtcDateTime.Year;
            return year > 0 ? year : (int?)null;
        }
    }
}
