using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json;

namespace Playarr.Core.Models
{
    /// <summary>
    /// The signed-in profile's household state (<c>GET /api/v1/household/status</c>).
    /// <c>State</c> is <c>unrestricted</c>, <c>allowed</c>, <c>outside_schedule</c>,
    /// or <c>budget_exhausted</c>; the server decides and the client mirrors it.
    /// </summary>
    public sealed class HouseholdStatus
    {
        [JsonProperty("restricted")]
        public bool Restricted { get; set; }

        [JsonProperty("state")]
        public string State { get; set; } = "unrestricted";

        [JsonProperty("remaining_seconds")]
        public long? RemainingSeconds { get; set; }

        [JsonProperty("window_ends_at")]
        public string? WindowEndsAt { get; set; }

        [JsonProperty("next_start_at")]
        public string? NextStartAt { get; set; }

        [JsonProperty("resets_at")]
        public string? ResetsAt { get; set; }

        [JsonProperty("daily_budget_minutes")]
        public int? DailyBudgetMinutes { get; set; }

        [JsonProperty("timezone")]
        public string? Timezone { get; set; }

        [JsonProperty("max_rating")]
        public string? MaxRating { get; set; }

        [JsonProperty("guardian_for")]
        public List<string> GuardianFor { get; set; } = new List<string>();
    }

    public sealed class HouseholdApprovalRequest
    {
        [JsonProperty("kind")]
        public string Kind { get; set; } = "time";

        [JsonProperty("subject")]
        public string Subject { get; set; } = "schedule";

        [JsonProperty("note")]
        public string? Note { get; set; }
    }

    public sealed class HouseholdApprovalResponse
    {
        [JsonProperty("id")]
        public string Id { get; set; } = string.Empty;

        [JsonProperty("status")]
        public string Status { get; set; } = string.Empty;
    }

    public enum HouseholdBlockKind
    {
        OutsideSchedule,
        BudgetExhausted
    }

    public sealed class HouseholdBlockState
    {
        public HouseholdBlockState(HouseholdBlockKind kind, string? until)
        {
            Kind = kind;
            Until = until;
        }

        public HouseholdBlockKind Kind { get; }
        public string? Until { get; }
        public string ApprovalSubject => Kind == HouseholdBlockKind.OutsideSchedule ? "schedule" : "budget";
    }

    /// <summary>
    /// Shared household state calculations and wording matching Web, Android, and Apple.
    /// </summary>
    public static class HouseholdState
    {
        public const string AskGuardianLabel = "Ask a guardian for more time";
        public const string SwitchProfileLabel = "Switch profile";
        public const string RequestSentLabel = "Request sent. A guardian can approve it on their profile.";
        public const string RequestFailedLabel = "Couldn't send the request. Try again.";

        public static HouseholdBlockState? BlockFromStatus(HouseholdStatus? status)
        {
            if (status == null)
            {
                return null;
            }
            if (string.Equals(status.State, "outside_schedule", StringComparison.Ordinal))
            {
                return new HouseholdBlockState(HouseholdBlockKind.OutsideSchedule, status.NextStartAt);
            }
            if (string.Equals(status.State, "budget_exhausted", StringComparison.Ordinal))
            {
                return new HouseholdBlockState(HouseholdBlockKind.BudgetExhausted, status.ResetsAt);
            }
            return null;
        }

        public static int? RemainingMinutes(HouseholdStatus? status, DateTimeOffset now)
        {
            if (status == null || !string.Equals(status.State, "allowed", StringComparison.Ordinal))
            {
                return null;
            }
            double? nearest = null;
            if (status.RemainingSeconds.HasValue)
            {
                nearest = status.RemainingSeconds.Value / 60.0;
            }
            if (!string.IsNullOrWhiteSpace(status.WindowEndsAt) &&
                DateTimeOffset.TryParse(status.WindowEndsAt, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var end))
            {
                var diffMinutes = (end - now).TotalMinutes;
                nearest = nearest.HasValue ? Math.Min(nearest.Value, diffMinutes) : diffMinutes;
            }
            if (!nearest.HasValue)
            {
                return null;
            }
            var rounded = Math.Max(0, (int)Math.Ceiling(nearest.Value));
            return rounded <= 60 ? rounded : (int?)null;
        }

        public static string Title(HouseholdBlockKind kind) =>
            kind == HouseholdBlockKind.OutsideSchedule ? "Not available right now" : "That's all for today";

        public static string Description(HouseholdBlockState block, string? formattedUntil)
        {
            if (block.Kind == HouseholdBlockKind.OutsideSchedule)
            {
                return string.IsNullOrWhiteSpace(formattedUntil)
                    ? "This profile can't watch at this time."
                    : $"This profile can watch again at {formattedUntil}.";
            }
            return string.IsNullOrWhiteSpace(formattedUntil)
                ? "Today's watch time is used up."
                : $"Today's watch time is used up. It resets at {formattedUntil}.";
        }

        public static string RemainingLabel(int minutes) => $"{minutes} min left";
    }
}
