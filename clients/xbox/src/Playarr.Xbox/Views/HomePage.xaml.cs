using System;
using System.Collections.Generic;
using System.Linq;
using System.ComponentModel;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Navigation;
using Playarr.Core.Localization;
using Playarr.Core.Models;
using Playarr.Xbox.ViewModels;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// The real home/catalog screen, replacing the Screens-phase placeholder
    /// the foundation agent left here. Reached from <see cref="ProfilesPage"/>'s
    /// tile click and from <see cref="LibraryPage"/>'s "Home" nav button.
    /// </summary>
    /// <remarks>
    /// Follows <c>Views/LoginPage.xaml.cs</c>'s six-point pattern. The one
    /// addition: <see cref="RailItem_Click"/> reads the
    /// <see cref="Guid"/> that <see cref="CatalogTileFactory"/> stashed on
    /// each tile's <c>Tag</c> and navigates to <see cref="WorkDetailPage"/>
    /// directly -- a synchronous, one-shot user action with no ViewModel
    /// state to relay through <c>Render()</c>, the same judgment call
    /// <see cref="ProfilesPage"/>'s tile click makes (see its own remarks).
    /// </remarks>
    public sealed partial class HomePage : Page
    {
        private readonly HomeViewModel _viewModel;
        private bool _focusFirst;
        private Guid? _restoreId;
        private IReadOnlyList<HomeRail>? _renderedRails;

        public HomePage()
        {
            InitializeComponent();
            Theme.ApplyStage(this); // flat surface ground; the page wash is a separate layer, as on the web
            _viewModel = new HomeViewModel(App.Environment);
            // The rails' scroller would swallow Up/Down to scroll; D-pad Up/Down must move focus to the card above or below.
            RailsScroll.PreviewKeyDown += RailsScroll_PreviewKeyDown;
            // The rails scroller fades toward its top and bottom where more follows (the detail text on the left does not scroll).
            EdgeFade.AttachVertical(Root, RailsScroll, 730);
            RailsScroll.SizeChanged += (s, e) => UpdateRailPadding();
        }

        private void RailsScroll_PreviewKeyDown(object sender, Windows.UI.Xaml.Input.KeyRoutedEventArgs e)
        {
            // Right on a rail's last card stays put, as on the web (XAML would jump to a card in the next rail).
            if ((e.Key == Windows.System.VirtualKey.Right || e.Key == Windows.System.VirtualKey.GamepadDPadRight)
                && Windows.UI.Xaml.Input.FocusManager.GetFocusedElement() is ListViewItem { } item
                && ItemsControl.ItemsControlFromItemContainer(item) is ListView rail
                && rail.IndexFromContainer(item) == rail.Items.Count - 1)
            {
                e.Handled = true;
                return;
            }

            var direction = e.Key switch
            {
                Windows.System.VirtualKey.Down or Windows.System.VirtualKey.GamepadDPadDown => Windows.UI.Xaml.Input.FocusNavigationDirection.Down,
                Windows.System.VirtualKey.Up or Windows.System.VirtualKey.GamepadDPadUp => Windows.UI.Xaml.Input.FocusNavigationDirection.Up,
                _ => Windows.UI.Xaml.Input.FocusNavigationDirection.None,
            };
            if (direction != Windows.UI.Xaml.Input.FocusNavigationDirection.None)
            {
                Windows.UI.Xaml.Input.FocusManager.TryMoveFocus(direction);
                e.Handled = true;
            }
        }

        protected override void OnNavigatedTo(NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _viewModel.PropertyChanged += ViewModel_PropertyChanged;
            _focusFirst = true;
            // Back from a title lands on the card that was focused, as the web does.
            _restoreId = e.NavigationMode == NavigationMode.Back ? FocusClaim.Recall("home") : null;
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
        /// elements. See <c>Views/LoginPage.xaml.cs</c>'s type-level remarks
        /// for why this is one unconditional method rather than a
        /// per-property handler.
        /// </summary>
        private void Render()
        {
            LoadingRing.IsActive = _viewModel.IsLoading;
            LoadingRing.Visibility = _viewModel.IsLoading ? Visibility.Visible : Visibility.Collapsed;

            var hasError = !string.IsNullOrEmpty(_viewModel.ErrorMessage);
            ErrorPanel.Visibility = hasError ? Visibility.Visible : Visibility.Collapsed;
            ErrorText.Text = _viewModel.ErrorMessage ?? string.Empty;

            RailsScroll.Visibility = _viewModel.IsLoading || hasError ? Visibility.Collapsed : Visibility.Visible;

            // Rebuild only for a new result: a rebuild drops focus back to the nav rail.
            if (!ReferenceEquals(_renderedRails, _viewModel.Rails))
            {
                // A late On deck replaces the rails under the viewer: if focus was on a card, claim the first one again.
                if (_renderedRails != null && Windows.UI.Xaml.Input.FocusManager.GetFocusedElement() is DependencyObject focused && IsInRails(focused))
                {
                    _focusFirst = true;
                }

                _renderedRails = _viewModel.Rails;
                RailsPanel.Children.Clear();
                foreach (var rail in _viewModel.Rails)
                {
                    RailsPanel.Children.Add(BuildRail(rail));
                }

                var shown = _viewModel.Rails.Count > 0 && _viewModel.Rails[0].Items.Count > 0 ? _viewModel.Rails[0].Items[0] : null;
                Detail.Show(shown, withKind: true);
            }

            var first = _viewModel.Rails.Count > 0 && _viewModel.Rails[0].Items.Count > 0 ? _viewModel.Rails[0].Items[0] : null;
            if (_focusFirst && !_viewModel.IsLoading && !hasError && first != null && RailsPanel.Children.Count > 0)
            {
                // Render rebuilds the rails on every notification: keep asking until a card really holds focus.
                var firstList = (ListView)((StackPanel)RailsPanel.Children[0]).Children[1];
                _focusFirst = false;
                FocusClaim.Start(RailsPanel, () => RestoreOrFirst(firstList));
            }
        }

        /// <summary>
        /// Web Home centres the complete track in the scroll stack. The first track naturally remains at scroll offset zero
        /// because its top padding is less than half a viewport.
        /// </summary>
        private void CentreRail(FrameworkElement item)
        {
            if (RailsScroll.ActualHeight <= 0)
            {
                return;
            }

            FrameworkElement? track = item;
            while (track != null && !ReferenceEquals(track.Parent, RailsPanel))
            {
                track = Windows.UI.Xaml.Media.VisualTreeHelper.GetParent(track) as FrameworkElement;
            }

            if (track == null)
            {
                return;
            }

            var top = track.TransformToVisual(RailsScroll).TransformPoint(new Windows.Foundation.Point(0, 0)).Y;
            var delta = top + track.ActualHeight / 2 - RailsScroll.ActualHeight / 2;
            if (System.Math.Abs(delta) > 2)
            {
                RailsScroll.ChangeView(null, System.Math.Max(0, System.Math.Min(RailsScroll.ScrollableHeight, RailsScroll.VerticalOffset + delta)), null, false);
            }
        }

        private void UpdateRailPadding()
        {
            var viewport = RailsScroll.ActualHeight;
            if (viewport <= 0)
            {
                return;
            }

            var top = System.Math.Max(128, System.Math.Min(174, viewport * 0.15));
            RailsPanel.Margin = new Thickness(729.6, top, 0, viewport / 2);
        }

        private Control? RestoreOrFirst(ListView firstList)
        {
            if (_restoreId is { } id)
            {
                foreach (var section in RailsPanel.Children)
                {
                    if (section is StackPanel { Children: { Count: > 1 } kids } && kids[1] is ListView list)
                    {
                        foreach (var item in list.Items)
                        {
                            if (item is FrameworkElement { Tag: Guid tag } && tag == id)
                            {
                                list.ScrollIntoView(item);
                                return list.ContainerFromItem(item) as Control;
                            }
                        }
                    }
                }
            }

            return firstList.ContainerFromIndex(0) as Control;
        }

        private bool IsInRails(DependencyObject node)
        {
            for (var current = node; current != null; current = Windows.UI.Xaml.Media.VisualTreeHelper.GetParent(current))
            {
                if (ReferenceEquals(current, RailsPanel))
                {
                    return true;
                }
            }

            return false;
        }

        private UIElement BuildRail(HomeRail rail)
        {
            var list = new LinkListView
            {
                SelectionMode = ListViewSelectionMode.None,
                IsItemClickEnabled = true,
                Height = 262,
                Padding = new Thickness(0),
            };
            CardFocus.ReserveFocusRoom(list);
            ScrollViewer.SetHorizontalScrollBarVisibility(list, ScrollBarVisibility.Hidden);
            ScrollViewer.SetHorizontalScrollMode(list, ScrollMode.Enabled);
            ScrollViewer.SetVerticalScrollMode(list, ScrollMode.Disabled);
            list.ItemsPanel = (ItemsPanelTemplate)Windows.UI.Xaml.Markup.XamlReader.Load(
                "<ItemsPanelTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'>" +
                "<ItemsStackPanel Orientation='Horizontal' /></ItemsPanelTemplate>");
            list.ItemContainerStyle = CatalogTileFactory.HomeCardContainerStyle;
            list.ItemClick += RailItem_Click;
            CardFocus.Attach(list, true, 2.5, -6, 1.0); // the web Home card only lifts 6 px; its art alone scales
            CardActions.Attach(list, id => rail.Items.FirstOrDefault(w => w.Id == id));
            list.GotFocus += (s, e) =>
            {
                if (e.OriginalSource is ListViewItem { Content: FrameworkElement { Tag: Guid id } } focusedItem)
                {
                    CentreRail(focusedItem);
                    FocusClaim.Remember("home", id);
                    Detail.Show(rail.Items.FirstOrDefault(w => w.Id == id), withKind: true);
                }
            };
            foreach (var work in rail.Items)
            {
                list.Items.Add(CatalogTileFactory.CreateLandscapeCard(work, cover: Appearance.HomeCover));
            }

            var section = new StackPanel { Spacing = 34.65, Margin = new Thickness(53.76, 0, 0, RailsPanel.Children.Count == 0 ? -0.15 : 0) };
            section.Children.Add(LayoutExport.Heading(new TextBlock { Text = rail.Title, Style = (Style)Application.Current.Resources["PlayarrRailTitle"], FontSize = 17.66, FontFamily = WebFont.Face(610), FontWeight = WebFont.Weight(610), CharacterSpacing = -31, LineHeight = 24, Margin = new Thickness(0, 0, 0, 2), LineStackingStrategy = Windows.UI.Xaml.LineStackingStrategy.BlockLineHeight }));
            if (RailsPanel.Children.Count == 0)
            {
                list.Margin = new Thickness(list.Margin.Left, list.Margin.Top + 1.15, list.Margin.Right, list.Margin.Bottom); // the first rail's cards sit 1.15 px lower on the web
            }

            section.Children.Add(list);
            return section;
        }

        private void RailItem_Click(object sender, ItemClickEventArgs e)
        {
            if (e.ClickedItem is FrameworkElement tile && tile.Tag is Guid workId)
            {
                var stacked = FindStackedWork(workId);
                if (stacked?.StackedResumePlan is { IsStacked: true } plan)
                {
                    OpenResumeChooser(stacked, plan);
                    return;
                }

                App.Navigation.Navigate(typeof(WorkDetailPage), workId);
            }
        }

        private Work? FindStackedWork(Guid workId)
        {
            foreach (var rail in _viewModel.Rails)
            {
                foreach (var work in rail.Items)
                {
                    if (work.Id == workId && work.StackedResumePlan is { IsStacked: true })
                    {
                        return work;
                    }
                }
            }

            return null;
        }

        private void OpenResumeChooser(Work work, ResumePlan plan)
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
                text.Children.Add(Ui.Text(caption.ToUpperInvariant(), 9, Windows.UI.Text.FontWeights.Bold, "PlayarrInkSoft", new Thickness(0, 0, 0, 4)));
                text.Children.Add(Ui.Text(string.IsNullOrEmpty(picked.Title) ? picked.Label : picked.Label + " \u00b7 " + picked.Title, 14, Windows.UI.Text.FontWeights.SemiBold, "PlayarrInk"));
                if (picked.Kind == "unfinished")
                {
                    text.Children.Add(Ui.Text($"{picked.ProgressPercent}% watched", 10, Windows.UI.Text.FontWeights.Normal, "PlayarrInkSoft", new Thickness(0, 4, 0, 0)));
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
                        await App.Environment.ApiClient.RecordResumeChoiceAsync(work.Id, picked);
                    }
                    catch (Exception)
                    {
                        // Recording is best effort; the pick still plays.
                    }

                    if (picked.MediaFileId is not { } mediaFileId)
                    {
                        return;
                    }

                    long? resumeMs = picked.PositionMs > 0 ? picked.PositionMs : null;
                    var title = string.IsNullOrEmpty(picked.Label) ? work.Title : $"{work.Title} \u00b7 {picked.Label}";
                    App.Navigation.Navigate(typeof(PlayerPage), new PlayerNavigationParameter(mediaFileId, resumePositionMs: resumeMs, title: title, workId: work.Id));
                };
                body.Children.Add(button);
            }

            Drawer.Open((Panel)Content, Lang.T("components.resumeChooser.subtitle"), Lang.T("components.resumeChooser.title", "title", work.Title), body);
        }

        private void RetryButton_Click(object sender, RoutedEventArgs e) => _viewModel.Retry();
    }
}
