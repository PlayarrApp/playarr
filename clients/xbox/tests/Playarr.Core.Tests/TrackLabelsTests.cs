using Playarr.Core.Models;
using Playarr.Core.Playback;
using Xunit;

namespace Playarr.Core.Tests
{
    public class TrackLabelsTests
    {
        [Fact]
        public void DubTrackReadsLikeWebAndAndroid()
        {
            var dub = new PlaybackTrackOption
            {
                Id = "dubarr-1",
                StreamIndex = 9,
                Label = "Test Movie A (German dub)",
                Language = "deu",
                Codec = "ac3",
                CodecLabel = null,
                Channels = 1,
                IsDefault = false,
            };

            Assert.Equal("German \u00B7 AC3 \u00B7 Mono", TrackLabels.AudioTrackLabel(dub));
        }

        [Fact]
        public void CodecLabelTakesPrecedenceOverRawCodec()
        {
            var track = new PlaybackTrackOption
            {
                Id = "source-audio-1",
                StreamIndex = 1,
                Label = "deu",
                Language = "deu",
                Codec = "dts",
                CodecLabel = "DTS-HD MA",
                Channels = 6,
            };

            Assert.Equal("German \u00B7 DTS-HD MA \u00B7 5.1", TrackLabels.AudioTrackLabel(track));
        }

        [Fact]
        public void ActiveAudioTrackIsTheSelectedOneOtherwiseTheFirst()
        {
            var first = new PlaybackTrackOption { Id = "a" };
            var second = new PlaybackTrackOption { Id = "b" };

            Assert.Same(second, TrackLabels.ActiveAudioTrack(new[] { first, second }, "b"));
            Assert.Same(first, TrackLabels.ActiveAudioTrack(new[] { first, second }, null));
            Assert.Same(first, TrackLabels.ActiveAudioTrack(new[] { first }, "gone"));
            Assert.Null(TrackLabels.ActiveAudioTrack(new PlaybackTrackOption[0], null));
        }

        [Fact]
        public void BareTrackFallsBackToLabelOrId()
        {
            var bare = new PlaybackTrackOption { Id = "bare", Label = "Unknown" };
            Assert.Equal("Unknown", TrackLabels.AudioTrackLabel(bare));
        }
    }
}
