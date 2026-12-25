using System;
using System.Linq;
using System.ComponentModel;
using Windows.UI.Text;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Media;
using Windows.UI.Xaml.Media.Imaging;
using Windows.UI.Xaml.Navigation;
using Windows.UI.Xaml.Shapes;
using Playarr.Core.Localization;
using Playarr.Core.Models;
using Playarr.Xbox;
using Playarr.Xbox.ViewModels;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// A work's detail screen: title/overview/genres/backdrop, and for a
    /// <see cref="WorkKind.Series"/> a browsable season/episode list, with
    /// a "Play" affordance that navigates to <see cref="PlayerPage"/> once
    /// a playable media file id is resolvable.
    /// </summary>
    /// <remarks>
    /// Follows <see cref="LoginPage"/>'s established
    /// page/ViewModel/<c>Render()</c> pattern (see that type's own remarks
    /// for the full writeup), with one necessary deviation: this page takes
    /// a <see cref="Guid"/> work id as its navigation parameter, which
    /// <see cref="Frame.Navigate(Type, object)"/> only hands to
    /// <see cref="OnNavigatedTo"/> (via <c>NavigationEventArgs.Parameter</c>)
    /// -- a page's own constructor is parameterless and runs before that
    /// parameter exists. <see cref="WorkDetailViewModel"/> is therefore
    /// constructed in <see cref="OnNavigatedTo"/> rather than this page's
    /// constructor. This is safe without extra guarding because this
    /// project never sets <c>NavigationCacheMode</c>, so <see cref="Frame"/>
    /// creates a fresh page instance -- and therefore a fresh constructor
    /// call -- for every navigation to this page; <see cref="OnNavigatedTo"/>
    /// is never called twice against the same instance.
    /// </remarks>
    public sealed partial class WorkDetailPage : Page
    {
        private WorkDetailViewModel _viewModel = null!;
        private Work? _backdropWork;
        private readonly Ui.PageHeaderParts _header;

        /// <summary>The title's kind once loaded; read by the parity trace.</summary>
        internal WorkKind? Kind => _viewModel?.Work?.Kind;

        public WorkDetailPage()
        {
            InitializeComponent();
            Theme.ApplyStage(this); // flat surface ground; the page wash is a separate layer, as on the web
            EdgeFade.AttachVertical(Root, RailsScroll, 833, true);
            _header = Ui.PageHeader(Root, string.Empty, null, () => App.Navigation.GoBack());
            BackdropLayer.Opacity = Theme.KeyArtGroupOpacity;
            BackdropImageMaskWash.Fill = Theme.KeyArtImageMaskWash();
            BackdropFade.Fill = Theme.KeyArtStageHorizontalWash(0.22);
            BackdropRightWash.Fill = Theme.KeyArtStageWashRight();
            BackdropVerticalFade.Fill = Theme.KeyArtVerticalWash();
            BackdropStageWashLeft.Fill = Theme.KeyArtStageWashLeft();
            PlaybackButton = Ui.WithIcon(Ui.Filled(Ui.Pill(Lang.T("pages.workDetail.playbackButtonLabel"), OpenPlaybackDrawer, 142)), "\u2637");
            PlaybackButton.Height = 64;
            WebFont.Apply(EpisodeTitleText, 570);
            LayoutExport.Heading(EpisodeTitleText);
            // Web: the focused primary action turns brand pink with white ink (the resting one is the ink pill).
            PlayButton.GotFocus += (s, e) => PaintPlay(true);
            PlayButton.LostFocus += (s, e) => PaintPlay(false);
        }

        private void PaintPlay(bool focused)
        {
            var resources = Application.Current.Resources;
            // The focused primary action turns brand red (#a52745, both themes) with white ink and grows 6 %.
            PlayButton.Background = focused ? new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Color.FromArgb(255, 0xA5, 0x27, 0x45)) : (Windows.UI.Xaml.Media.Brush)resources["PlayarrInk"];
            PlayScale.ScaleX = PlayScale.ScaleY = focused ? 1.06 : 1;
            var ink = focused ? new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Colors.White) : (Windows.UI.Xaml.Media.Brush)resources["PlayarrBg"];
            PlayLabel.Foreground = ink;
            PlayIcon.Foreground = ink;
        }

        protected override void OnNavigatedTo(NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);

            var workId = e.Parameter is Guid id ? id : Guid.Empty;
            _viewModel = new WorkDetailViewModel(App.Environment, workId);
            _viewModel.PropertyChanged += ViewModel_PropertyChanged;
            _viewModel.Load();
            Render();
        }

        protected override void OnNavigatedFrom(NavigationEventArgs e)
        {
            _viewModel.PropertyChanged -= ViewModel_PropertyChanged;
            base.OnNavigatedFrom(e);
        }

        private void ViewModel_PropertyChanged(object sender, PropertyChangedEventArgs e) => Render();

        /// <summary>
        /// Pushes the ViewModel's current state onto this page's named
        /// elements. See <see cref="LoginPage"/>'s remarks for why this is
        /// one unconditional method rather than a per-property handler.
        /// </summary>
        private void Render()
        {
            LoadingRing.IsActive = _viewModel.IsLoading;

            var hasError = !string.IsNullOrEmpty(_viewModel.ErrorMessage);
            ErrorText.Text = _viewModel.ErrorMessage ?? string.Empty;
            ErrorText.Visibility = hasError ? Visibility.Visible : Visibility.Collapsed;

            var work = _viewModel.Work;
            // A short number stays with the next word, so "2 Cold 2 Stormy" wraps as the web draws it: "2 Cold" / "2 Stormy".
            TitleLayout.Build(TitleLines, System.Text.RegularExpressions.Regex.Replace(_viewModel.Title, @"(?<=^|\s)(\d{1,2}) (?=\S)", "$1\u00a0"), _titleTemplate);
            _header.Title.Text = work?.Kind switch
            {
                WorkKind.Movie => Lang.T("shell.nav.movies"),
                WorkKind.Series => Lang.T("shell.nav.series"),
                WorkKind.Artist => Lang.T("shell.nav.music"),
                _ => string.Empty,
            };
            _header.Subtitle.Text = _viewModel.Title;
            Windows.UI.Xaml.Automation.AutomationProperties.SetName(_header.Back, Lang.T("pages.workDetail.backTo", "destination", _header.Title.Text));
            Windows.UI.Xaml.Automation.AutomationProperties.SetName(PlaybackButton, Lang.T("pages.workDetail.playbackSettingsFor", "title", _viewModel.Title));
            // The web header: the title beside the subtitle after a divider (not pink), as every other page.
            Ui.LayoutHeader(_header.Titles, _header.Title, _header.Subtitle);
            EyebrowText.Text = work != null && work.Genres.Count > 0 ? work.Genres[0].ToUpperInvariant() : string.Empty;
            WebFont.Apply(EyebrowText, 820);
            // Web meta row: kind, year, then genres, spaced (runtime and release date need fields this client lacks).
            var meta = new System.Collections.Generic.List<string>();
            if (work != null)
            {
                meta.Add(WorkLabels.KindLabel(work.Kind));
                if (_viewModel.RuntimeMs is { } runtime && runtime > 0)
                {
                    var totalMinutes = Math.Max(1, (int)Math.Round(runtime / 60000.0)); // web formatRuntime rounds
                    meta.Add(totalMinutes >= 60 ? (totalMinutes % 60 > 0 ? $"{totalMinutes / 60}h {totalMinutes % 60}m" : $"{totalMinutes / 60}h") : $"{totalMinutes} min");
                }

                if (WorkLabels.YearRange(work) is { } years)
                {
                    meta.Add(years);
                }

                if (work.Kind != WorkKind.Series && DateTimeOffset.TryParse(work.ReleaseDate, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal, out var released))
                {
                    meta.Add("Released " + Ui.GbDate(released));
                }

                meta.AddRange(work.Genres);
            }

            SetMeta(meta);
            OverviewText.Text = _viewModel.Overview;
            OverviewText.Height = _viewModel.IsSeries ? 17.5 : 60.93; // the web reserves the synopsis lines before the actions

            if (work != null && !ReferenceEquals(_backdropWork, work))
            {
                _backdropWork = work;
                ShellChrome.Instance?.MarkDetailKind(work.Kind);
                BackdropLayer.Opacity = Theme.KeyArtGroupOpacity;
                Artwork.Load(BackdropImage, work, 999, new[] { ImageKind.Backdrop }, requestWidth: 780, applyKeyArtFilter: true);
            }

            RenderActions();
            PlayButton.IsEnabled = _viewModel.CanPlay;
            // In the row only for a film (a collapsed child would still add its spacing).
            var showPlayback = work?.Kind == WorkKind.Movie && _viewModel.CanPlay;
            if (showPlayback != PrimaryRow.Children.Contains(PlaybackButton))
            {
                if (showPlayback)
                {
                    // After Download, which the web keeps first.
                    PrimaryRow.Children.Insert(_downloadPill != null && PrimaryRow.Children.Contains(_downloadPill) ? 1 : 0, PlaybackButton);
                }
                else
                {
                    PrimaryRow.Children.Remove(PlaybackButton);
                }
            }

            PrimaryRow.Margin = new Thickness(0, _viewModel.IsSeries ? 13.81 : 16.49, 0, 0);
            if (_viewModel.IsSeries && !ReferenceEquals(ActionRow.Parent, PrimaryRow))
            {
                // The web's series page keeps Start, Add to watchlist and Add to Playlist on one row.
                ((Panel)ActionRow.Parent).Children.Remove(ActionRow);
                ActionRow.Margin = new Thickness(0);
                PrimaryRow.Children.Add(ActionRow);
            }
            PlayLabel.Text = _viewModel.ResumePositionMs is { } resumeMs
                ? Lang.T("pages.workDetail.resumeFrom", "position", TimeSpan.FromMilliseconds(resumeMs).ToString(resumeMs >= 3600000 ? @"h\:mm\:ss" : @"m\:ss"))
                : _viewModel.IsSeries ? PlanLabel() : Lang.T("pages.workDetail.play");
            NamePlay();

            var isMovie = work?.Kind == WorkKind.Movie && _viewModel.PlayableMediaFileId.HasValue;
            SeriesPanel.Visibility = _viewModel.IsSeries || isMovie ? Visibility.Visible : Visibility.Collapsed;
            if (isMovie)
            {
                _ = RenderChaptersAsync();
            }

            EpisodeTitleText.Visibility = Visibility.Collapsed;
            if (_viewModel.IsSeries)
            {
                RenderSeasonRails();
                ShowEpisode(_viewModel.SelectedEpisode);
            }

            if (work != null && !_viewModel.IsLoading)
            {
                EnsureCast(work);
                EnsureSimilar(work);
                if (_viewModel.IsSeries)
                {
                    EnsurePlan(work);
                }
            }

            if (_focusPrimary && !_viewModel.IsLoading && work != null)
            {
                _focusPrimary = false;
                // The web puts focus on the primary action: Play for a title, the next-up episode for a series.
                FocusClaim.Start(this, () => _viewModel.IsSeries ? NextUpEpisodeContainer() : (PlayButton.IsEnabled ? PlayButton : null));
            }
        }

        /// <summary>The primary action's accessible name and role as the web names them: a film's "Play <title>" is a link, a series' "Start <title>" a button.</summary>
        private void NamePlay()
        {
            PlayButton.IsLink = !_viewModel.IsSeries;
            Windows.UI.Xaml.Automation.AutomationProperties.SetName(PlayButton, PlayLabel.Text + " " + _viewModel.Title);
        }

        private bool _focusPrimary = true;
        private ResumePlan? _plan;
        private Guid? _planFor;
        private Guid? _castFor;
        private StackPanel? _castSection;

        /// <summary>The web's series button wording follows the server's resume plan: Start, Resume or Watch again.</summary>
        private string PlanLabel() => _plan?.Action switch
        {
            null or "" or "start" => Lang.T("pages.workDetail.startSeries"),
            "restart" => Lang.T("pages.workDetail.watchAgain"),
            _ => Lang.T("pages.workDetail.resumeSeries"),
        };

        private async void EnsurePlan(Work work)
        {
            if (_planFor == work.Id)
            {
                return;
            }

            _planFor = work.Id;
            try
            {
                _plan = await App.Environment.ApiClient.GetResumePlanAsync(work.Id);
                PlayLabel.Text = PlanLabel();
                NamePlay();
                _actionsInWatchlist = null;
                RenderActions();
            }
            catch (Exception)
            {
                // An older server has no plan: the button keeps its Start label and plays the next-up episode.
            }
        }

        /// <summary>Start / Resume plays the plan's episode, or opens the chooser when the plan needs a choice; an episode card has already chosen its own.</summary>
        private void PrimaryPlay_Click(object sender, RoutedEventArgs e)
        {
            if (_viewModel.IsSeries && _plan is { NeedsChoice: true, Options: { Count: > 1 } })
            {
                OpenResumeChooser(_plan);
                return;
            }

            PlayOption(_plan?.Target, sender, e);
        }

        private void PlayOption(ResumeOption? option, object sender, RoutedEventArgs e)
        {
            if (_viewModel.IsSeries && option?.MediaFileId is { } file
                && _viewModel.Seasons.SelectMany(season => season.Episodes).FirstOrDefault(ep => ep.MediaFileId == file) is { } target)
            {
                _viewModel.SelectEpisode(target);
            }

            PlayButton_Click(sender, e);
        }

        /// <summary>The web's resume chooser: where to pick up an ambiguous series, each option with why it is offered.</summary>
        private void OpenResumeChooser(ResumePlan plan)
        {
            var body = new StackPanel();
            foreach (var option in plan.Options)
            {
                var picked = option;
                var caption = picked.Kind switch
                {
                    "unfinished" => Lang.T("components.resumeChooser.unfinished"),
                    "missed_episode" => Lang.T("components.resumeChooser.missedEpisode"),
                    "continue_from_last_watched" => Lang.T("components.resumeChooser.continueFromLast"),
                    "next_in_series" => Lang.T("components.resumeChooser.nextInSeries"),
                    _ => Lang.T("components.resumeChooser.startOver"),
                };
                var text = new StackPanel();
                text.Children.Add(Ui.Text(caption.ToUpperInvariant(), 9, FontWeights.Bold, "PlayarrInkSoft", new Thickness(0, 0, 0, 4)));
                text.Children.Add(Ui.Text(string.IsNullOrEmpty(picked.Title) ? picked.Label : picked.Label + " \u00b7 " + picked.Title, 14, FontWeights.SemiBold, "PlayarrInk"));
                if (DateTimeOffset.TryParse(picked.LastWatchedAt, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal, out var watched))
                {
                    text.Children.Add(Ui.Text("Last watched " + Ui.GbDate(watched), 10, FontWeights.Normal, "PlayarrInkSoft", new Thickness(0, 4, 0, 0)));
                }

                if (picked.Kind == "unfinished")
                {
                    text.Children.Add(Ui.Text($"{picked.ProgressPercent}% watched", 10, FontWeights.Normal, "PlayarrInkSoft", new Thickness(0, 4, 0, 0)));
                }

                var button = new Button
                {
                    Margin = new Thickness(0, 0, 0, 10),
                    Padding = new Thickness(22, 14, 16, 14),
                    HorizontalAlignment = HorizontalAlignment.Stretch,
                    HorizontalContentAlignment = HorizontalAlignment.Left,
                    CornerRadius = new CornerRadius(6),
                    Background = Ui.Res("PlayarrSurface"),
                    BorderBrush = Ui.Res("PlayarrLine"),
                    BorderThickness = new Thickness(1),
                    Content = text,
                    FocusVisualPrimaryBrush = Theme.FocusRing,
                    FocusVisualPrimaryThickness = new Thickness(3),
                    FocusVisualSecondaryThickness = new Thickness(0),
                };
                button.Click += async (s, e) =>
                {
                    Drawer.TryCloseCurrent();
                    try
                    {
                        await App.Environment.ApiClient.RecordResumeChoiceAsync(_viewModel.WorkId, picked);
                    }
                    catch (Exception)
                    {
                        // Recording is best effort; the pick still plays.
                    }

                    PlayOption(picked, s, e);
                };
                body.Children.Add(button);
            }

            Drawer.Open((Panel)Content, Lang.T("components.resumeChooser.subtitle"), Lang.T("components.resumeChooser.title", "title", _viewModel.Title), body);
        }

        /// <summary>The web's "Ask again" pill: forgets the recorded answers and reads the plan again.</summary>
        private async void AskAgain()
        {
            try
            {
                await App.Environment.ApiClient.ClearResumeChoicesAsync(_viewModel.WorkId);
                _plan = await App.Environment.ApiClient.GetResumePlanAsync(_viewModel.WorkId);
                PlayLabel.Text = PlanLabel();
                _actionsInWatchlist = null;
                RenderActions();
            }
            catch (Exception)
            {
                // Left as it was.
            }
        }

        /// <summary>The web's Cast rail: a headshot circle (or initials) and the name under it, from the work's credits.</summary>
        private async void EnsureCast(Work work)
        {
            if (_castFor == work.Id)
            {
                return;
            }

            _castFor = work.Id;
            try
            {
                var credits = await App.Environment.ApiClient.GetWorkCreditsAsync(work.Id);
                if (credits.Cast.Count == 0)
                {
                    return;
                }

                var list = new LinkListView
                {
                    SelectionMode = ListViewSelectionMode.None,
                    Height = 190,
                    ItemContainerStyle = CatalogTileFactory.CardContainerStyle,
                };
                CardFocus.ReserveFocusRoom(list);
                ScrollViewer.SetHorizontalScrollBarVisibility(list, ScrollBarVisibility.Hidden);
                ScrollViewer.SetHorizontalScrollMode(list, ScrollMode.Enabled);
                ScrollViewer.SetVerticalScrollMode(list, ScrollMode.Disabled);
                list.ItemsPanel = (ItemsPanelTemplate)Windows.UI.Xaml.Markup.XamlReader.Load(
                    "<ItemsPanelTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                    "<ItemsStackPanel Orientation='Horizontal' /></ItemsPanelTemplate>");
                foreach (var credit in credits.Cast.Take(12))
                {
                    list.Items.Add(CastCard(credit));
                }

                CardFocus.Attach(list);
                var section = new StackPanel { Margin = new Thickness(0, _viewModel.IsSeries ? 44 : 60, 0, 0) };
                section.Children.Add(DetailRailTitle(Lang.T("pages.workDetail.cast")));
                section.Children.Add(new TextBlock
                {
                    Text = credits.Cast.Count == 1 ? Lang.T("pages.workDetail.peopleCountOne", "count", "1") : Lang.T("pages.workDetail.peopleCountOther", "count", credits.Cast.Count.ToString()),
                    FontSize = 9.98,
                    FontWeight = FontWeights.Normal,
                    Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"],
                    Margin = new Thickness(0, 4.6, 0, 37.4),
                });
                section.Children.Add(list);
                _castSection = section;
                AppendCast();
            }
            catch (Exception)
            {
                // No Cast rail when the credits cannot be read.
            }
        }

        /// <summary>Re-adds the Cast rail after a rail rebuild cleared the panel.</summary>
        private void AppendCast()
        {
            if (_castSection != null && !SeriesPanel.Children.Contains(_castSection))
            {
                SeriesPanel.Visibility = Visibility.Visible;
                SeriesPanel.Children.Add(_castSection);
            }

            if (_similarSection != null)
            {
                // Always last, whichever of Cast and Similar Titles arrived first.
                SeriesPanel.Visibility = Visibility.Visible;
                SeriesPanel.Children.Remove(_similarSection);
                SeriesPanel.Children.Add(_similarSection);
            }
        }

        private Guid? _similarFor;
        private StackPanel? _similarSection;

        private static int ReleaseYear(Work work) =>
            work.ReleaseDate is { Length: >= 4 } d && int.TryParse(d.Substring(0, 4), out var y) ? y : int.MinValue;

        /// <summary>The web's relatedWorkScore: shared genres 100 each, same kind 10, up to 5 for a close year.</summary>
        private static double RelatedScore(Work target, Work candidate)
        {
            var genres = new System.Collections.Generic.HashSet<string>(target.Genres.Select(g => g.Trim().ToLowerInvariant()));
            var shared = candidate.Genres.Count(g => genres.Contains(g.Trim().ToLowerInvariant()));
            var ty = ReleaseYear(target);
            var cy = ReleaseYear(candidate);
            var proximity = ty != int.MinValue && cy != int.MinValue ? Math.Max(0, 5 - Math.Abs(ty - cy) / 5.0) : 0;
            return shared * 100 + (target.Kind == candidate.Kind ? 10 : 0) + proximity;
        }

        /// <summary>
        /// The web's Similar Titles rail: the server's similar works, else (as the web does when that list is empty) library
        /// titles ranked by shared genres, at most 20.
        /// </summary>
        private async void EnsureSimilar(Work work)
        {
            if (_similarFor == work.Id)
            {
                return;
            }

            _similarFor = work.Id;
            try
            {
                var api = App.Environment.ApiClient;
                bool Visible(Work w) => w.Id != work.Id && (w.Kind == WorkKind.Movie || w.Kind == WorkKind.Series);
                var works = new System.Collections.Generic.List<Work>();
                try
                {
                    works = (await api.GetSimilarWorksAsync(work.Id, 20)).Where(Visible).ToList();
                }
                catch (Exception)
                {
                    // A catalogue without embeddings answers 404; the genre ranking below covers it.
                }

                if (works.Count == 0)
                {
                    var genres = work.Genres.Take(3).ToList();
                    var pages = genres.Count > 0
                        ? await System.Threading.Tasks.Task.WhenAll(genres.Select(g => api.BrowseCatalogAsync(genre: g, limit: 100, availableOnly: true)))
                        : new[] { await api.BrowseCatalogAsync(kind: work.Kind, sort: "date_added", order: "desc", limit: 100, availableOnly: true) };
                    works = pages.SelectMany(p => p.Items).Where(Visible).GroupBy(w => w.Id).Select(g => g.First())
                        .OrderByDescending(w => RelatedScore(work, w)).ThenBy(w => w.SortTitle, StringComparer.CurrentCultureIgnoreCase).Take(20).ToList();
                }

                if (works.Count == 0 || _similarFor != work.Id)
                {
                    return;
                }

                var list = new LinkListView
                {
                    SelectionMode = ListViewSelectionMode.None,
                    IsItemClickEnabled = true,
                    Height = 250,
                    ItemContainerStyle = CatalogTileFactory.HomeCardContainerStyle,
                };
                CardFocus.ReserveFocusRoom(list);
                ScrollViewer.SetHorizontalScrollBarVisibility(list, ScrollBarVisibility.Hidden);
                ScrollViewer.SetHorizontalScrollMode(list, ScrollMode.Enabled);
                ScrollViewer.SetVerticalScrollMode(list, ScrollMode.Disabled);
                list.ItemsPanel = (ItemsPanelTemplate)Windows.UI.Xaml.Markup.XamlReader.Load(
                    "<ItemsPanelTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                    "<ItemsStackPanel Orientation='Horizontal' /></ItemsPanelTemplate>");
                foreach (var similar in works)
                {
                    list.Items.Add(CatalogTileFactory.CreateLandscapeCard(similar, caption: false));
                }

                list.ItemClick += (s, e) =>
                {
                    if (e.ClickedItem is FrameworkElement { Tag: Guid id })
                    {
                        App.Navigation.Navigate(typeof(WorkDetailPage), id);
                    }
                };
                CardFocus.Attach(list);
                var section = new StackPanel { Margin = new Thickness(0, _viewModel.IsSeries ? 48 : 60, 0, 0) };
                section.Children.Add(DetailRailTitle(Lang.T("pages.workDetail.similarTitlesHeading")));
                section.Children.Add(new TextBlock
                {
                    Text = works.Count == 1 ? Lang.T("pages.workDetail.titlesCountOne", "count", "1") : Lang.T("pages.workDetail.titlesCountOther", "count", works.Count.ToString()),
                    FontSize = 9.98,
                    FontWeight = FontWeights.Normal,
                    Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"],
                    Margin = new Thickness(0, 4.6, 0, 37.4),
                });
                section.Children.Add(list);
                _similarSection = section;
                AppendCast();
            }
            catch (Exception)
            {
                // No Similar Titles rail when the library cannot be read.
            }
        }

        private static FrameworkElement CastCard(Credit credit)
        {
            var circle = new Grid { Width = 104, Height = 104, HorizontalAlignment = HorizontalAlignment.Center };
            circle.Children.Add(new Windows.UI.Xaml.Shapes.Ellipse { Fill = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrSurfaceSoft"] });
            var initials = string.Concat(credit.Person.Name.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Take(2).Select(w => w.Substring(0, 1))).ToUpperInvariant();
            circle.Children.Add(new TextBlock { Text = initials, FontSize = 34, FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkSoft"] });
            if (!string.IsNullOrEmpty(credit.Person.HeadshotUrl))
            {
                var photo = new Windows.UI.Xaml.Shapes.Ellipse();
                circle.Children.Add(photo);
                _ = LoadHeadshotAsync(photo, credit.Person.Id);
            }

            var root = new StackPanel { Width = 152, Tag = credit };
            root.Children.Add(circle);
            root.Children.Add(new TextBlock { Text = credit.Person.Name, FontSize = 12, FontWeight = FontWeights.SemiBold, TextAlignment = TextAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 12, 0, 0) });
            if (!string.IsNullOrEmpty(credit.Character))
            {
                root.Children.Add(new TextBlock { Text = credit.Character, FontSize = 10, TextAlignment = TextAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis, Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkSoft"] });
            }

            return root;
        }

        private static async System.Threading.Tasks.Task LoadHeadshotAsync(Windows.UI.Xaml.Shapes.Ellipse photo, Guid personId)
        {
            try
            {
                var bytes = await App.Environment.ApiClient.GetPersonArtworkAsync(personId, 240);
                using (var stream = new Windows.Storage.Streams.InMemoryRandomAccessStream())
                {
                    await stream.WriteAsync(System.Runtime.InteropServices.WindowsRuntime.WindowsRuntimeBufferExtensions.AsBuffer(bytes));
                    stream.Seek(0);
                    var bitmap = new BitmapImage { DecodePixelWidth = 208 };
                    await bitmap.SetSourceAsync(stream);
                    photo.Fill = new Windows.UI.Xaml.Media.ImageBrush { ImageSource = bitmap, Stretch = Windows.UI.Xaml.Media.Stretch.UniformToFill };
                }
            }
            catch (Exception)
            {
                // The initials stay.
            }
        }
        private Guid? _chaptersFor;

        /// <summary>
        /// A film's Chapters rail (web <c>MovieChapterTrack</c>): the file's own chapters, else a marker every 5 to 30 minutes
        /// so about ten cover the runtime; each card shows a frame at its start and plays from there.
        /// </summary>
        private async System.Threading.Tasks.Task RenderChaptersAsync()
        {
            if (_viewModel.PlayableMediaFileId is not { } file || _chaptersFor == file)
            {
                return;
            }

            _chaptersFor = file;
            System.Collections.Generic.List<MediaChapter> chapters;
            try
            {
                chapters = (await App.Environment.ApiClient.GetMediaChaptersAsync(file)).ToList();
            }
            catch (Exception)
            {
                chapters = new System.Collections.Generic.List<MediaChapter>();
            }

            var real = chapters.Count > 0;
            if (!real && _viewModel.RuntimeMs is { } runtimeMs && runtimeMs > 0)
            {
                var interval = new[] { 5, 10, 15, 20, 30 }.Select(m => m * 60000L).FirstOrDefault(c => c >= runtimeMs / 10.0);
                interval = interval == 0 ? 30 * 60000L : interval;
                var count = (int)Math.Max(1, (runtimeMs + interval - 1) / interval);
                chapters = Enumerable.Range(0, count).Select(i => new MediaChapter { Index = i, StartMs = i * interval, Title = $"Chapter {i + 1}" }).ToList();
            }

            if (chapters.Count == 0 || _chaptersFor != file)
            {
                return;
            }

            SeriesPanel.Children.Clear();
            var list = new LinkListView
            {
                SelectionMode = ListViewSelectionMode.None,
                IsItemClickEnabled = true,
                Height = 210,
                ItemContainerStyle = CatalogTileFactory.CardContainerStyle,
            };
            CardFocus.ReserveFocusRoom(list);
            ScrollViewer.SetHorizontalScrollBarVisibility(list, ScrollBarVisibility.Hidden);
            ScrollViewer.SetHorizontalScrollMode(list, ScrollMode.Enabled);
            ScrollViewer.SetVerticalScrollMode(list, ScrollMode.Disabled);
            list.ItemsPanel = (ItemsPanelTemplate)Windows.UI.Xaml.Markup.XamlReader.Load(
                "<ItemsPanelTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                "<ItemsStackPanel Orientation='Horizontal' /></ItemsPanelTemplate>");
            foreach (var chapter in chapters)
            {
                list.Items.Add(ChapterCard(file, chapter, _viewModel.Title));
            }

            list.ItemClick += (s, e) =>
            {
                if (e.ClickedItem is FrameworkElement { Tag: MediaChapter chapter })
                {
                    App.Navigation.Navigate(typeof(PlayerPage), new PlayerNavigationParameter(file, resumePositionMs: chapter.StartMs, title: _viewModel.Title, workId: _viewModel.WorkId));
                }
            };
            CardFocus.Attach(list);
            var section = new StackPanel { Margin = new Thickness(0, 196.1, 0, 0) };
            section.Children.Add(DetailRailTitle(Lang.T("pages.workDetail.chaptersHeading")));
            section.Children.Add(new TextBlock
            {
                Text = real ? $"{chapters.Count} chapters" : $"{chapters.Count} scene markers",
                FontSize = 9.98,
                FontWeight = FontWeights.Normal,
                Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"],
                Margin = new Thickness(0, 3.4, 0, 36),
            });
            section.Children.Add(list);
            SeriesPanel.Children.Add(section);
            AppendCast();
        }

        private static FrameworkElement ChapterCard(Guid file, MediaChapter chapter, string title)
        {
            var art = new Grid
            {
                Width = 268,
                Height = 150.75,
                CornerRadius = new CornerRadius(13.44),
                Background = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrSurfaceSoft"],
            };
            var frame = new Image { Stretch = Windows.UI.Xaml.Media.Stretch.UniformToFill };
            art.Children.Add(frame);
            _ = LoadFrameAsync(frame, file, chapter.StartMs);
            // The web still is dimmed (black 30 % at the top to 39 % at the foot) with a 4.7 % white lift (measured on the ref).
            art.Children.Add(new Windows.UI.Xaml.Shapes.Rectangle
            {
                IsHitTestVisible = false,
                Fill = new Windows.UI.Xaml.Media.LinearGradientBrush
                {
                    StartPoint = new Windows.Foundation.Point(0, 0),
                    EndPoint = new Windows.Foundation.Point(0, 1),
                    GradientStops =
                    {
                        new Windows.UI.Xaml.Media.GradientStop { Color = Windows.UI.Color.FromArgb(0x4D, 0, 0, 0), Offset = 0 },
                        new Windows.UI.Xaml.Media.GradientStop { Color = Windows.UI.Color.FromArgb(0x63, 0, 0, 0), Offset = 1 },
                    },
                },
            });
            art.Children.Add(new Windows.UI.Xaml.Shapes.Rectangle { IsHitTestVisible = false, Fill = new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Color.FromArgb(0x0C, 255, 255, 255)) });
            art.Children.Add(new TextBlock
            {
                Text = (chapter.Index + 1).ToString("00", System.Globalization.CultureInfo.InvariantCulture),
                FontSize = 19.2,
                FontFamily = WebFont.Face(560), 
                FontWeight = WebFont.Weight(560),
                Foreground = new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Colors.White), // over the still, in both themes, as the web
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 12, 8),
            });
            var clock = TimeSpan.FromMilliseconds(chapter.StartMs);
            var caption = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8.8, Margin = new Thickness(0, 12.9, 0, 0) };
            var clockText = clock.TotalHours >= 1 ? $"{(int)clock.TotalHours}:{clock.Minutes:00}:{clock.Seconds:00}" : $"{clock.Minutes}:{clock.Seconds:00}";
            caption.Children.Add(new TextBlock { Text = clockText, FontSize = 8.83, FontWeight = FontWeights.Bold, Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"], VerticalAlignment = VerticalAlignment.Center });
            caption.Children.Add(new TextBlock { Text = chapter.Title ?? $"Chapter {chapter.Index + 1}", FontSize = 11.52, FontFamily = WebFont.Face(610), FontWeight = WebFont.Weight(610), MaxWidth = 200, TextTrimming = TextTrimming.CharacterEllipsis });
            var root = new StackPanel { Width = 268, Tag = chapter };
            root.Children.Add(art);
            root.Children.Add(caption);
            LayoutExport.Named(root, $"Play {title} from {chapter.Title ?? $"Chapter {chapter.Index + 1}"}");
            return root;
        }

        private static async System.Threading.Tasks.Task LoadFrameAsync(Image image, Guid file, long positionMs)
        {
            try
            {
                var bytes = await App.Environment.ApiClient.GetMediaThumbnailAsync(file, positionMs);
                if (bytes.Length == 0)
                {
                    return;
                }

                using (var stream = new Windows.Storage.Streams.InMemoryRandomAccessStream())
                {
                    await stream.WriteAsync(System.Runtime.InteropServices.WindowsRuntime.WindowsRuntimeBufferExtensions.AsBuffer(bytes));
                    stream.Seek(0);
                    var bitmap = new Windows.UI.Xaml.Media.Imaging.BitmapImage();
                    await bitmap.SetSourceAsync(stream);
                    image.Source = bitmap;
                }
            }
            catch (Exception)
            {
                // A card without its frame still plays from its chapter.
            }
        }
        private static readonly TextBlock _titleTemplate = new TextBlock { FontSize = 69.12, FontFamily = WebFont.Face(560), FontWeight = WebFont.Weight(560), CharacterSpacing = -72, TextWrapping = TextWrapping.NoWrap };
        private bool? _actionsInWatchlist;
        private Button? _downloadPill;
        private Button PlaybackButton { get; }

        /// <summary>The web's Playback settings drawer: the viewer's remembered quality, audio and subtitle choices for this file.</summary>
        private async void OpenPlaybackDrawer()
        {
            if (_viewModel.PlayableMediaFileId is not { } file)
            {
                return;
            }

            try
            {
                var options = await App.Environment.ApiClient.GetMediaPlaybackOptionsAsync(file);
                ShowPlaybackDrawer(file, options, options.Preferences);
            }
            catch (Exception)
            {
                // No drawer when the options cannot be read: the pill stays, as the web's does.
            }
        }

        private void ShowPlaybackDrawer(Guid file, MediaPlaybackOptions options, MediaPlaybackPreferences chosen)
        {
            // A pick re-opens the drawer so the filled segment follows it. Index 0 of Audio and Subtitles is "Automatic" / "Off" (a null id).
            void Pick(Action change) { change(); Drawer.TryCloseCurrent(); ShowPlaybackDrawer(file, options, chosen); }
            int Find(System.Collections.Generic.IList<PlaybackChoice> list, string? id) => id == null ? 0 : 1 + Math.Max(0, list.ToList().FindIndex(o => o.Id == id));
            var body = new StackPanel();
            body.Children.Add(Drawer.Choice(Lang.T("pages.workDetail.qualityHeading"), options.QualityOptions.Select(o => o.Label).ToArray(),
                Math.Max(0, options.QualityOptions.ToList().FindIndex(o => o.Id == chosen.QualityId)), i => Pick(() => chosen.QualityId = options.QualityOptions[i].Id)));
            body.Children.Add(Drawer.Choice(Lang.T("pages.workDetail.audioHeading"), new[] { Lang.T("pages.workDetail.automatic") }.Concat(options.AudioTracks.Select(o => o.Label)).ToArray(),
                Find(options.AudioTracks, chosen.AudioTrackId), i => Pick(() => chosen.AudioTrackId = i == 0 ? null : options.AudioTracks[i - 1].Id)));
            body.Children.Add(Drawer.Choice(Lang.T("pages.workDetail.subtitlesHeading"), new[] { Lang.T("pages.workDetail.subtitlesOff") }.Concat(options.SubtitleTracks.Select(o => o.Label)).ToArray(),
                Find(options.SubtitleTracks, chosen.SubtitleTrackId), i => Pick(() => chosen.SubtitleTrackId = i == 0 ? null : options.SubtitleTracks[i - 1].Id)));
            body.Children.Add(Drawer.Action("\uE74E", Lang.T("pages.workDetail.save"), async () =>
            {
                try
                {
                    await App.Environment.ApiClient.SaveMediaPlaybackPreferencesAsync(file, chosen);
                }
                catch (Exception)
                {
                    // Left as it was.
                }

                Drawer.TryCloseCurrent();
            }));
            Drawer.Open((Panel)Content, Lang.T("pages.workDetail.kindMovie"), Lang.T("pages.workDetail.playbackSettingsTitle"), body);
        }

        /// <summary>The web's secondary pills under the primary action: watchlist toggle and Add to Playlist.</summary>
        private void RenderActions()
        {
            if (_viewModel.Work == null || _viewModel.IsLoading)
            {
                return;
            }

            var inWatchlist = _viewModel.WatchlistKey != null;
            if (_actionsInWatchlist == inWatchlist)
            {
                return;
            }

            _actionsInWatchlist = inWatchlist;
            ActionRow.Children.Clear();
            ActionRow.Visibility = Visibility.Visible;
            if (_viewModel.IsSeries && _plan is { Action: not ("start" or "") } && !string.IsNullOrEmpty(_plan.Action))
            {
                var ask = Ui.Filled(Ui.Pill("\u21ba  Ask again", AskAgain));
                ask.Height = 64;
                ask.MinWidth = 142;
                ActionRow.Children.Add(ask);
            }

            var download = Ui.WithIcon(Ui.Filled(Ui.Pill("Download", null)), "\u21e9", "PlayarrBrandInk", "Download " + _viewModel.Title);
            download.Click += async (s, e) =>
            {
                var template = _viewModel.DownloadTemplate();
                if (template == null)
                {
                    return;
                }

                var service = Services.DownloadService.Instance;
                await service.LoadAsync();
                if (service.ForMediaFile(template.MediaFileId) is { } existing)
                {
                    Ui.SetPillText(download, existing.State == Playarr.Core.Models.DownloadState.Ready ? "Downloaded" : "Downloading\u2026");
                    return;
                }

                try
                {
                    Ui.SetPillText(download, "Downloading\u2026");
                    await service.StartAsync(template);
                }
                catch (Exception)
                {
                    Ui.SetPillText(download, "Download failed");
                }
            };
            // The web puts Download first in the film's primary row; a series has none there.
            if (_downloadPill != null)
            {
                PrimaryRow.Children.Remove(_downloadPill);
            }

            _downloadPill = null;
            if (_viewModel.Work?.Kind == WorkKind.Movie)
            {
                download.Height = 64;
                download.MinWidth = 142;
                _downloadPill = download;
                PrimaryRow.Children.Insert(0, download);
            }
            var watch = Ui.WithIcon(Ui.Filled(Ui.Pill(inWatchlist ? "Remove from watchlist" : "Add to watchlist", null)), inWatchlist ? "\u2713" : "+", "PlayarrBrandInk", (inWatchlist ? "\u2713 Remove from watchlist" : "+ Add to watchlist"));
            watch.Click += async (s, e) =>
            {
                try
                {
                    await _viewModel.ToggleWatchlistAsync();
                }
                catch (Exception)
                {
                    // Left as it was: the pill still shows the real state.
                }

                RenderActions();
            };
            watch.Height = 64;
            watch.MinWidth = 142;
            ActionRow.Children.Add(watch);
            var playlist = Ui.WithIcon(Ui.Filled(Ui.Pill("Add to Playlist", OpenPlaylistDrawer)), "+", "PlayarrBrandInk", "+ Add to Playlist");
            playlist.Height = 64;
            playlist.MinWidth = 142;
            ActionRow.Children.Add(playlist);
        }

        private async void OpenPlaylistDrawer()
        {
            if (_viewModel.Work is not { } work)
            {
                return;
            }

            try
            {
                var playlists = await App.Environment.ApiClient.ListPlaylistsAsync();
                var body = new StackPanel();
                foreach (var info in playlists.Where(p => !p.IsSystem))
                {
                    var id = info.Id;
                    body.Children.Add(Drawer.Action("\uE710", info.Name, async () =>
                    {
                        try
                        {
                            await App.Environment.ApiClient.AddToPlaylistAsync(id, work.Id);
                        }
                        catch (Exception)
                        {
                        }

                        Drawer.TryCloseCurrent();
                    }));
                }

                Drawer.Open((Panel)Content, "Add to Playlist", work.Title, body);
            }
            catch (Exception)
            {
            }
        }

        private Control? NextUpEpisodeContainer()
        {
            var target = _viewModel.SelectedEpisode;
            foreach (var section in SeriesPanel.Children)
            {
                if (section is StackPanel { Children: { Count: > 0 } kids } && kids[kids.Count - 1] is ListView list)
                {
                    foreach (var item in list.Items)
                    {
                        if (item is FrameworkElement { Tag: EpisodeDetail episode } && ReferenceEquals(episode, target) && list.ContainerFromItem(item) is Control container)
                        {
                            return container;
                        }
                    }
                }
            }

            return null;
        }

        /// <summary>Web series page: one rail per season of 268x151 episode thumbnails with the number overlaid.</summary>
        private void RenderSeasonRails()
        {
            SeriesPanel.Children.Clear();
            foreach (var season in _viewModel.Seasons)
            {
                var list = new LinkListView
                {
                    SelectionMode = ListViewSelectionMode.None,
                    IsItemClickEnabled = true,
                    Height = 210,
                    ItemContainerStyle = CatalogTileFactory.CardContainerStyle,
                };
                CardFocus.ReserveFocusRoom(list);
                ScrollViewer.SetHorizontalScrollBarVisibility(list, ScrollBarVisibility.Hidden);
                ScrollViewer.SetHorizontalScrollMode(list, ScrollMode.Enabled);
                ScrollViewer.SetVerticalScrollMode(list, ScrollMode.Disabled);
                list.ItemsPanel = (ItemsPanelTemplate)Windows.UI.Xaml.Markup.XamlReader.Load(
                    "<ItemsPanelTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                    "<ItemsStackPanel Orientation='Horizontal' /></ItemsPanelTemplate>");
                foreach (var episode in season.Episodes)
                {
                    list.Items.Add(EpisodeCard(_viewModel.Work, season.Season.SeasonNumber, episode, _viewModel.EpisodeWatch(episode)));
                }

                list.ItemClick += (s, e) =>
                {
                    if (e.ClickedItem is FrameworkElement { Tag: EpisodeDetail episode })
                    {
                        _viewModel.SelectEpisode(episode);
                        PlayButton_Click(this, new RoutedEventArgs());
                    }
                };
                // The web's episode ring sits 2.5 px outside the art (measured 280 x 160 on a 268 x 151 card).
                CardFocus.Attach(list, true, 2.5, CardFocus.Lift, 1.0);
                list.GotFocus += (s, e) =>
                {
                    if (e.OriginalSource is ListViewItem { Content: FrameworkElement { Tag: EpisodeDetail episode } })
                    {
                        ShowEpisode(episode);
                    }
                };

                // The first rail starts at the same page-top line as a film's Chapters (web title at y 553); later seasons follow it.
                var section = new StackPanel { Margin = new Thickness(0, SeriesPanel.Children.Count == 0 ? 195 : 13, 0, 11) };
                section.Children.Add(DetailRailTitle(SeasonLabel(season)));
                section.Children.Add(new TextBlock
                {
                    Text = $"{season.Episodes.Count} episodes",
                    FontSize = 9.98,
                    FontWeight = FontWeights.Normal,
                    Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"],
                    Margin = new Thickness(0, 3, 0, 37.5),
                });
                section.Children.Add(list);
                SeriesPanel.Children.Add(section);
            }

            AppendCast();
        }

        /// <summary>The detail page's rail title: the web draws it at 16.5 px (Home's rail titles are 19), in the same 26 px line.</summary>
        private static TextBlock DetailRailTitle(string text) => LayoutExport.Heading(new TextBlock
        {
            Text = text,
            Style = (Style)Application.Current.Resources["PlayarrRailTitle"],
            FontSize = 17.66,
            FontFamily = WebFont.Face(610), FontWeight = WebFont.Weight(610),
            Margin = new Thickness(0, 1.1, 0, 0.9),
            CharacterSpacing = -31,
            LineHeight = 24,
            LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
        });

        private static FrameworkElement EpisodeCard(Work? series, int seasonNumber, EpisodeDetail detail, (double? Percent, bool Unwatched) watch)
        {
            var episode = detail.Episode;
            var art = new Grid
            {
                Width = 268,
                Height = 150.75,
                CornerRadius = new CornerRadius(13.44),
                Background = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrSurfaceSoft"],
            };
            if (series != null)
            {
                var diagnosticCard = EpisodeArtworkDiagnostics.NewCard();
                var still = new Image { Width = 268, Height = 151, Stretch = Windows.UI.Xaml.Media.Stretch.UniformToFill };
                var requested = false;
                var watchingViewport = false;
                Windows.Foundation.TypedEventHandler<FrameworkElement, EffectiveViewportChangedEventArgs> viewportChanged = null!;
                Action startWatchingViewport = null!;
                Action stopWatchingViewport = null!;
                viewportChanged = (_, args) =>
                {
                    var viewport = args.EffectiveViewport;
                    var intersects = EpisodeArtworkResolver.IntersectsCard(
                        viewport.X,
                        viewport.Y,
                        viewport.Width,
                        viewport.Height,
                        still.ActualWidth,
                        still.ActualHeight);
                    EpisodeArtworkDiagnostics.Viewport(
                        diagnosticCard,
                        viewport.X,
                        viewport.Y,
                        viewport.Width,
                        viewport.Height,
                        still.ActualWidth,
                        still.ActualHeight,
                        art.ActualWidth,
                        art.ActualHeight,
                        intersects,
                        requested);
                    if (requested || !intersects)
                    {
                        return;
                    }

                    EpisodeArtworkDiagnostics.RequestTransition(diagnosticCard, requested, true);
                    requested = true;
                    stopWatchingViewport();
                    Artwork.LoadEpisodeCard(still, series, episode, detail.MediaFileId, 268, diagnosticCard);
                };
                startWatchingViewport = () =>
                {
                    if (!requested && !watchingViewport)
                    {
                        still.EffectiveViewportChanged += viewportChanged;
                        watchingViewport = true;
                    }
                };
                stopWatchingViewport = () =>
                {
                    if (watchingViewport)
                    {
                        still.EffectiveViewportChanged -= viewportChanged;
                        watchingViewport = false;
                    }
                };
                still.Loaded += (_, __) =>
                {
                    EpisodeArtworkDiagnostics.ImageLoaded(diagnosticCard, still.ActualWidth, still.ActualHeight, art.ActualWidth, art.ActualHeight);
                    startWatchingViewport();
                };
                still.Unloaded += (_, __) => stopWatchingViewport();
                startWatchingViewport();
                art.Children.Add(still);
            }

            if (watch.Percent is { } percent)
            {
                // .tv-watch-progress: a 3 px brand line along the bottom edge on a 20 % white track.
                var track = new Grid { Height = 3, VerticalAlignment = VerticalAlignment.Bottom, Background = new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Color.FromArgb(51, 255, 255, 255)), IsHitTestVisible = false };
                track.Children.Add(new Border { Width = Math.Max(3, 268 * percent / 100), HorizontalAlignment = HorizontalAlignment.Left, Background = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrBrand"] });
                art.Children.Add(track);
            }
            else if (watch.Unwatched)
            {
                // .tv-watch-unseen: a brand dot with a white ring in the top right corner.
                art.Children.Add(new Ellipse
                {
                    Width = 13,
                    Height = 13,
                    Margin = new Thickness(0, 10, 10, 0),
                    HorizontalAlignment = HorizontalAlignment.Right,
                    VerticalAlignment = VerticalAlignment.Top,
                    Fill = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrBrand"],
                    Stroke = new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Color.FromArgb(240, 255, 255, 255)),
                    StrokeThickness = 2,
                    IsHitTestVisible = false,
                });
            }

            art.Children.Add(new TextBlock
            {
                Text = episode.EpisodeNumber.ToString("00", System.Globalization.CultureInfo.InvariantCulture),
                FontSize = 19.2,
                FontFamily = WebFont.Face(560),
                FontWeight = WebFont.Weight(560),
                Foreground = new Windows.UI.Xaml.Media.SolidColorBrush(Windows.UI.Colors.White), // over the still, in both themes, as the web
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 12, 8),
            });

            var caption = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8.8, Margin = new Thickness(0, 12.6, 0, 0) };
            caption.Children.Add(new TextBlock { Text = EpisodeCode(seasonNumber, episode.EpisodeNumber), FontSize = 8.83, FontWeight = FontWeights.Bold, Foreground = (Windows.UI.Xaml.Media.Brush)Application.Current.Resources["PlayarrInkMuted"], VerticalAlignment = VerticalAlignment.Center });
            caption.Children.Add(new TextBlock { Text = episode.Title ?? string.Empty, FontSize = 11.52, FontFamily = WebFont.Face(610), FontWeight = WebFont.Weight(610), MaxWidth = 200, TextTrimming = TextTrimming.CharacterEllipsis });

            var root = new StackPanel { Width = 268, Tag = detail };
            root.Children.Add(art);
            root.Children.Add(caption);
            LayoutExport.Named(root, $"{episode.EpisodeNumber:00} {EpisodeCode(seasonNumber, episode.EpisodeNumber)} {episode.Title}");
            return root;
        }

        /// <summary>The web series header follows the focused (or next) episode: "S01 · E01" eyebrow, episode title, meta.</summary>
        private void ShowEpisode(EpisodeDetail? detail)
        {
            var work = _viewModel.Work;
            if (detail == null || work == null)
            {
                return;
            }

            var seasonNumber = 0;
            foreach (var season in _viewModel.Seasons)
            {
                if (season.Episodes.Contains(detail))
                {
                    seasonNumber = season.Season.SeasonNumber;
                }
            }

            var episode = detail.Episode;
            EyebrowText.Text = EpisodeCode(seasonNumber, episode.EpisodeNumber);
            EpisodeTitleText.Text = episode.Title ?? string.Empty;
            EpisodeTitleText.Visibility = string.IsNullOrEmpty(episode.Title) ? Visibility.Collapsed : Visibility.Visible;
            MetaRow.Margin = new Thickness(0, string.IsNullOrEmpty(episode.Title) ? 11.2 : 24.1, 0, 0);
            var meta = new System.Collections.Generic.List<string> { $"Season {seasonNumber}", EpisodeCode(seasonNumber, episode.EpisodeNumber) };
            if (episode.RuntimeMinutes is { } minutes)
            {
                meta.Add($"{minutes} min");
            }

            if (WorkLabels.YearRange(work) is { } years)
            {
                meta.Add(years);
            }

            if (DateTimeOffset.TryParse(episode.AirDate, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal, out var aired))
            {
                meta.Add("Aired " + Ui.GbDate(aired));
            }

            meta.AddRange(work.Genres);
            SetMeta(meta);
            if (!string.IsNullOrEmpty(episode.Overview))
            {
                OverviewText.Text = episode.Overview;
            }
        }

        /// <summary>The web's meta row: one run per part 13.6 px apart; the lead part (kind or season) is bolder and lighter ink, the rest muted.</summary>
        private void SetMeta(System.Collections.Generic.IList<string> parts)
        {
            MetaRow.Children.Clear();
            for (var i = 0; i < parts.Count; i++)
            {
                var block = Ui.Text(parts[i], 10.56, new FontWeight { Weight = (ushort)(i == 0 ? 680 : 400) }, i == 0 ? "PlayarrInkSoft" : "PlayarrInkMuted");
                MetaRow.Children.Add(block);
            }
        }

        private static string EpisodeCode(int season, int episode) =>
            $"S{season.ToString("00", System.Globalization.CultureInfo.InvariantCulture)} \u00b7 E{episode.ToString("00", System.Globalization.CultureInfo.InvariantCulture)}";

        private static string SeasonLabel(SeasonDetail season) =>
            string.IsNullOrEmpty(season.Season.Title)
                ? Lang.T("pages.workDetail.seasonNumber", "number", season.Season.SeasonNumber.ToString())
                : season.Season.Title!;


        private void PlayButton_Click(object sender, RoutedEventArgs e)
        {
            var mediaFileId = _viewModel.PlayableMediaFileId;
            if (mediaFileId.HasValue)
            {
                // PlayerNavigationParameter (not a bare Guid) is the real
                // contract PlayerPage.xaml.cs already established -- see
                // that type's own remarks. ResumePositionMs is left null
                // (start from the beginning): this screen doesn't fetch
                // IPlayarrApiClient.ListWatchProgressAsync, which is out
                // of this screen's scope as requested.
                var parameter = new PlayerNavigationParameter(
                    mediaFileId.Value,
                    resumePositionMs: _viewModel.ResumePositionMs,
                    title: _viewModel.Title,
                    workId: _viewModel.WorkId,
                    upNext: _viewModel.UpNextQueue);
                App.Navigation.Navigate(typeof(PlayerPage), parameter);
            }
        }
    }
}
