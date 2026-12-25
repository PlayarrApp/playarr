namespace Playarr.Core.Playback
{
    /// <summary>What the BACK button does inside the player.</summary>
    public enum PlayerBackAction
    {
        /// <summary>Close the open track panel and return focus to the control that opened it.</summary>
        ClosePanel,

        /// <summary>Leave playback.</summary>
        Exit,
    }

    /// <summary>
    /// Pure rules for the player page: Play opens the player directly (black
    /// stage, title, at most a small spinner) while the session is negotiated.
    /// There is no interstitial page or full-screen message; only a failure
    /// replaces the stage, with its error panel.
    /// </summary>
    public static class PlayerStagePolicy
    {
        /// <summary>The video stage is shown for every state except a failure.</summary>
        public static bool StageVisible(bool isFailed) => !isFailed;

        /// <summary>The small buffering spinner overlays the stage while the stream is negotiated.</summary>
        public static bool SpinnerVisible(bool isLoading, bool isFailed) => isLoading && !isFailed;

        /// <summary>Panels close first, one level per press; only then does BACK exit.</summary>
        public static PlayerBackAction BackAction(bool panelOpen) =>
            panelOpen ? PlayerBackAction.ClosePanel : PlayerBackAction.Exit;

        /// <summary>
        /// Surface Select/OK only reveals hidden controls; it toggles playback only
        /// when the controls were already visible.
        /// </summary>
        public static bool SurfaceSelectTogglesPlayback(bool controlsWereVisible) => controlsWereVisible;

        /// <summary>
        /// Minimum source bitrate shown on quality labels (0.05 Mbps = 50,000 bps),
        /// matching web's `formatMbps` so unknown or tiny bitrates never render "0.0 Mbps".
        /// </summary>
        public const long MinDisplayBitrateBps = 50_000;

        /// <summary>
        /// Formats a quality button/row label: "{name} · 24.3 Mbps" when bitrate is known
        /// and at least 0.05 Mbps, else plain "{name}".
        /// </summary>
        public static string FormatQualityLabel(string name, long? bitrateBps)
        {
            if (bitrateBps is { } bps && bps >= MinDisplayBitrateBps)
            {
                return $"{name} \u00b7 {bps / 1e6:0.0} Mbps";
            }

            return name;
        }
    }
}
