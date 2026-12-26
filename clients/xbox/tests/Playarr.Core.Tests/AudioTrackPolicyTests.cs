using System;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Playarr.Core.Models;
using Playarr.Core.Networking;
using Playarr.Core.Playback;
using Xunit;

namespace Playarr.Core.Tests
{
    public class AudioTrackPolicyTests
    {
        private static readonly PlaybackTrackOption Source = new PlaybackTrackOption { Id = "source-audio-1", StreamIndex = 1 };
        private static readonly PlaybackTrackOption Dub = new PlaybackTrackOption { Id = "dubarr-1", StreamIndex = 9 };

        [Fact]
        public void ADirectFileSwitchesItsOwnTracksInPlace()
        {
            Assert.False(AudioTrackPolicy.NeedsRenegotiation(PlaybackMode.Direct, Source, 1, 2));
        }

        [Fact]
        public void ATrackOutsideTheAttachedStreamNeedsANewNegotiation()
        {
            Assert.True(AudioTrackPolicy.NeedsRenegotiation(PlaybackMode.Direct, Dub, 1, 1));
            Assert.True(AudioTrackPolicy.NeedsRenegotiation(PlaybackMode.Direct, Source, 1, 1));

            // The server could not probe the source tracks, so the dub is first in the list but not in the file.
            Assert.True(AudioTrackPolicy.NeedsRenegotiation(PlaybackMode.Direct, Dub, 0, 1));

            // An HLS stream's only track is the one the server encoded, here the dub, not the source track at index 0.
            Assert.True(AudioTrackPolicy.NeedsRenegotiation(PlaybackMode.Hls, Source, 0, 1));
        }

        [Fact]
        public async Task PlaybackInfoSendsTheAudioTrackAndPositionOnlyWhenGiven()
        {
            var handler = new QueryHandler();
            var client = new PlayarrApiClient(
                new ApiClientConfiguration(new Uri("https://server.invalid/"), Guid.Empty),
                httpClient: new HttpClient(handler));
            var profile = XboxPlaybackProfile.ForModel(XboxModel.Unknown);

            await client.GetPlaybackInfoAsync(Guid.Empty, profile);
            Assert.DoesNotContain("audio_stream_index", handler.Query);
            Assert.DoesNotContain("start_position_ms", handler.Query);

            await client.GetPlaybackInfoAsync(Guid.Empty, profile, audioStreamIndex: 9, startPositionMs: 125_000);
            Assert.Contains("audio_stream_index=9", handler.Query);
            Assert.Contains("start_position_ms=125000", handler.Query);
        }

        private sealed class QueryHandler : HttpMessageHandler
        {
            public string Query { get; private set; } = string.Empty;

            protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
            {
                Query = request.RequestUri!.Query;
                return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("{\"mode\":\"direct\"}") });
            }
        }
    }
}
