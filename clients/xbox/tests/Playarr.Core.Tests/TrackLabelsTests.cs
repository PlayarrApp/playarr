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
        public void BareTrackFallsBackToLabelOrId()
        {
            var bare = new PlaybackTrackOption { Id = "bare", Label = "Unknown" };
            Assert.Equal("Unknown", TrackLabels.AudioTrackLabel(bare));
        }
    }
}
