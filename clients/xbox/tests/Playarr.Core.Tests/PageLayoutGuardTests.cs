using System;
using System.IO;
using System.Linq;
using Xunit;

namespace Playarr.Core.Tests
{
    /// <summary>
    /// Source guard for the shared page anatomy (docs/design/page-layout.md sections 2 and 7.2, row 13.808): a page gets its
    /// Back button and title from <c>Ui.PageHeader</c> and its Filters tile from <c>Ui.ActionTile</c>, never its own.
    /// </summary>
    public class PageLayoutGuardTests
    {
        /// <summary>Pages that must render the shared header.</summary>
        private static readonly string[] Headered =
        {
            "CalendarPage", "DownloadsPage", "LibraryPage", "PlaylistPage", "PlaylistsPage", "RequestsPage", "SearchPage",
            "SettingsPage", "WatchlistPage", "WorkDetailPage",
        };

        /// <summary>No page header: Home, the player (own chrome), the profile picker and sign-in.</summary>
        private static readonly string[] Exempt = { "HomePage", "LoginPage", "PlayerPage", "ProfilesPage" };

        private static string ViewsDir()
        {
            var dir = new DirectoryInfo(AppContext.BaseDirectory);
            while (dir != null && !Directory.Exists(Path.Combine(dir.FullName, "src", "Playarr.Xbox", "Views")))
            {
                dir = dir.Parent;
            }

            return Path.Combine(dir!.FullName, "src", "Playarr.Xbox", "Views");
        }

        private static string Source(string page) =>
            string.Concat(new[] { ".xaml", ".xaml.cs" }.Select(ext => Path.Combine(ViewsDir(), page + ext)).Where(File.Exists).Select(File.ReadAllText));

        [Fact]
        public void EveryPageIsRegistered()
        {
            var pages = Directory.GetFiles(ViewsDir(), "*Page.xaml").Select(f => Path.GetFileNameWithoutExtension(f)!);
            Assert.Empty(pages.Except(Headered).Except(Exempt));
        }

        [Fact]
        public void HeaderedPagesUseTheSharedHeader()
        {
            Assert.Empty(Headered.Where(p => !Source(p).Contains("Ui.PageHeader(")));
        }

        [Fact]
        public void NoPageDrawsItsOwnBackTitleOrFilters()
        {
            var offenders = Headered.Where(p =>
            {
                var src = Source(p);
                return src.Contains("PlayarrPageTitle") || src.Contains("Ui.BackButton(") || src.Contains("x:Name=\"BackButton\"")
                    || src.Contains("Text=\"Filters\"") || src.Contains("Text = \"Filters\"");
            });
            Assert.Empty(offenders);
        }

        /// <summary>A ScrollViewer clips inside its own Padding, so focus room for one must go on its content.</summary>
        [Fact]
        public void FocusRoomOfAScrollViewerGoesOnItsContent()
        {
            var src = File.ReadAllText(Path.Combine(ViewsDir(), "CardFocus.cs"));
            Assert.Contains("list is ScrollViewer { Content: FrameworkElement content }", src);
            Assert.Contains("content.Margin = new Thickness(content.Margin.Left + left", src);
        }

        /// <summary>The drawer title keeps clear of the close button, and the month grid draws no title over its day names.</summary>
        [Fact]
        public void TitlesDoNotOverlapTheirNeighbours()
        {
            Assert.Contains("new Thickness(0, 6, CloseWidth + CloseGap, 0)", File.ReadAllText(Path.Combine(ViewsDir(), "Drawer.cs")));
            Assert.DoesNotContain("\"MMMM yyyy\"", Source("CalendarPage")); // a full date such as "d MMMM yyyy" is fine
        }

        /// <summary>Web's D-pad row stops on the audio button between Next and Subtitles.</summary>
        [Fact]
        public void PlayerRowStopsOnTheAudioButton()
        {
            Assert.Contains("NextButton, AudioButton, SubtitlesButton, QueueButton", Source("PlayerPage"));
        }
    }
}
