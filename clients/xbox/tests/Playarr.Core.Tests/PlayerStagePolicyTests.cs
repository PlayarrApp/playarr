using Playarr.Core.Playback;
using Xunit;

namespace Playarr.Core.Tests
{
    public class PlayerStagePolicyTests
    {
        [Fact]
        public void PlayMountsThePlayerStageWhileLoading()
        {
            Assert.True(PlayerStagePolicy.StageVisible(isFailed: false));
            Assert.True(PlayerStagePolicy.SpinnerVisible(isLoading: true, isFailed: false));
        }

        [Fact]
        public void OnlyAFailureReplacesTheStage()
        {
            Assert.False(PlayerStagePolicy.StageVisible(isFailed: true));
            Assert.False(PlayerStagePolicy.SpinnerVisible(isLoading: false, isFailed: true));
        }

        [Fact]
        public void BackClosesAnOpenPanelBeforeExiting()
        {
            Assert.Equal(PlayerBackAction.ClosePanel, PlayerStagePolicy.BackAction(panelOpen: true));
            Assert.Equal(PlayerBackAction.Exit, PlayerStagePolicy.BackAction(panelOpen: false));
        }

        [Fact]
        public void SurfaceSelectOnlyTogglesWhenControlsWereVisible()
        {
            Assert.False(PlayerStagePolicy.SurfaceSelectTogglesPlayback(controlsWereVisible: false));
            Assert.True(PlayerStagePolicy.SurfaceSelectTogglesPlayback(controlsWereVisible: true));
        }

        [Fact]
        public void FormatQualityLabelIncludesBitrateOnlyAtOrAboveThreshold()
        {
            Assert.Equal("Original \u00b7 24.3 Mbps", PlayerStagePolicy.FormatQualityLabel("Original", 24_300_000));
            Assert.Equal("Original \u00b7 0.1 Mbps", PlayerStagePolicy.FormatQualityLabel("Original", 50_000));
            Assert.Equal("Original", PlayerStagePolicy.FormatQualityLabel("Original", 49_999));
            Assert.Equal("Original", PlayerStagePolicy.FormatQualityLabel("Original", 0));
            Assert.Equal("Original", PlayerStagePolicy.FormatQualityLabel("Original", null));
        }
    }
}
