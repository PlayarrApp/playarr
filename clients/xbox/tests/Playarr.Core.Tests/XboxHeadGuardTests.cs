using System;
using System.IO;
using System.Linq;
using Playarr.Core.Localization;
using Xunit;

namespace Playarr.Core.Tests
{
    /// <summary>Source guards for rules in the UWP head, which this project cannot build or run on Linux.</summary>
    public class XboxHeadGuardTests
    {
        private static string Source(params string[] path)
        {
            var dir = new DirectoryInfo(AppContext.BaseDirectory);
            while (dir != null && !Directory.Exists(Path.Combine(dir.FullName, "src", "Playarr.Xbox", "Views")))
            {
                dir = dir.Parent;
            }

            return File.ReadAllText(Path.Combine(new[] { dir!.FullName, "src", "Playarr.Xbox" }.Concat(path).ToArray()));
        }

        /// <summary>The text from <paramref name="signature"/> to the end of that member's body.</summary>
        private static string Member(string source, string signature)
        {
            var start = source.IndexOf(signature, StringComparison.Ordinal);
            Assert.True(start >= 0, signature + " is missing");
            var end = source.IndexOf("\n        }", start, StringComparison.Ordinal);
            return source.Substring(start, end - start);
        }

        [Fact]
        public void LiveEventsFollowTheSavedSessionAndTheAppLifecycle()
        {
            var app = Source("App.xaml.cs");
            Assert.Contains("Environment.ResumeSavedSession();", app);
            Assert.Contains("Resuming += OnResuming;", app);
            Assert.Contains("OnResuming(object sender, object e) => Environment.SetLiveEventsActive(true);", app);
            Assert.Contains("Environment.SetLiveEventsActive(false);", Member(app, "void OnSuspending("));
        }

        [Fact]
        public void LiveEventsNeverUseTheTokenOfAnotherServer()
        {
            var environment = Source("XboxAppEnvironment.cs");
            Assert.Contains("_liveEvents?.UpdateTransport(", Member(environment, "void AdoptWorkingServerUrl("));

            var save = Member(environment, "bool SaveServerAddress(");
            var stop = save.IndexOf("_liveEvents?.Stop();", StringComparison.Ordinal);
            Assert.InRange(stop, 0, save.IndexOf("RebuildClients();", StringComparison.Ordinal));
        }

        [Fact]
        public void HomeRailsUseTheInAppLanguage()
        {
            Assert.Contains("GetHomeRailsAsync(lang: Lang.Current)", Source("ViewModels", "HomeViewModel.cs"));
        }

        [Fact]
        public void MovingFocusThroughTheAudioListDoesNotReloadTheStream()
        {
            Assert.Contains("x:Name=\"AudioTrackList\" SingleSelectionFollowsFocus=\"False\"", Source("Views", "PlayerPage.xaml"));
        }

        [Fact]
        public void FilterDrawersAskForCloseFocusInEveryLanguage()
        {
            Assert.DoesNotContain("title ==", Source("Views", "Drawer.cs"));
            foreach (var page in new[] { "CalendarPage", "DownloadsPage", "LibraryPage", "SearchPage" })
            {
                Assert.Contains(".filters\"), body, focusClose: true);", Source("Views", page + ".xaml.cs"));
            }
        }

        [Fact]
        public void AnAvatarThatDoesNotLoadIsNotReportedAsASaveFailure()
        {
            foreach (var table in Strings.All.Values)
            {
                Assert.NotEqual(table["settings.profileAvatar.saveFailed"], table["settings.profileAvatar.loadFailed"]);
            }

            var render = Member(Source("Views", "SettingsPage.xaml.cs"), "void RenderAvatar(");
            var load = render.Substring(0, render.IndexOf("var grid", StringComparison.Ordinal));
            Assert.Contains("settings.profileAvatar.loadFailed", load);
            Assert.DoesNotContain("settings.profileAvatar.saveFailed", load);
        }
    }
}
