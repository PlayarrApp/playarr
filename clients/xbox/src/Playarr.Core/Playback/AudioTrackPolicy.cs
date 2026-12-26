using System;
using Playarr.Core.Models;

namespace Playarr.Core.Playback
{
    /// <summary>Whether the attached stream already carries the audio track a viewer picked.</summary>
    public static class AudioTrackPolicy
    {
        /// <summary>The server's id prefix for a dub track, which is never part of the source file.</summary>
        private const string DubIdPrefix = "dubarr-";

        /// <summary>
        /// Only a direct-play file carries its own source tracks. An HLS stream holds just the track the server encoded,
        /// so every other pick needs a new negotiation. <paramref name="index"/> is the track's position in
        /// <c>PlaybackInfoResponse.AudioTracks</c>, and <paramref name="attachedCount"/> is how many audio tracks the
        /// attached media item has.
        /// </summary>
        public static bool NeedsRenegotiation(PlaybackMode mode, PlaybackTrackOption track, int index, int attachedCount) =>
            mode != PlaybackMode.Direct
            || track.Id.StartsWith(DubIdPrefix, StringComparison.Ordinal)
            || index >= attachedCount;
    }
}
