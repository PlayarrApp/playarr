using System;
using System.Linq;
using System.ComponentModel;
using Windows.System;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Input;
using Windows.UI.Xaml.Navigation;
using Playarr.Core.Localization;
using Playarr.Core.Models;
using Playarr.Xbox;
using Playarr.Xbox.ViewModels;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// Catalog search. Follows <see cref="LoginPage"/>'s established
    /// page/ViewModel/<c>Render()</c> pattern exactly (see that type's own
    /// remarks for the full six-point writeup). Result tiles are built via
    /// the shared <see cref="CatalogTileFactory"/> -- the same one
    /// <see cref="HomePage"/>'s recently-added row and
    /// <see cref="LibraryPage"/>'s browse grid already use -- rather than
    /// this page deriving its own tile layout, so a search result looks
    /// identical to the same work shown anywhere else in the app.
    /// </summary>
    public sealed partial class SearchPage : Page
    {
        private readonly SearchViewModel _viewModel;

        public SearchPage()
        {
            InitializeComponent();
            WebFont.Apply(EmptyStateText, 650);
            Root.Children.Add(Ui.ActionTile(Ui.FiltersIcon(), Lang.T("pages.search.filters"), 151.19, OpenFilters));
            LayoutExport.Named(QueryBox, Lang.T("pages.search.searchPlaceholder"));
            Theme.ApplyStage(this); // flat surface ground; the page wash is a separate layer, as on the web
            Ui.PageHeader(Root, Lang.T("pages.search.title"), null, () => App.Navigation.GoBack());
            ResultsGrid.ItemContainerStyle = CatalogTileFactory.GridCardContainerStyle;
            CardFocus.Attach(ResultsGrid);
            CardActions.Attach(ResultsGrid, id => _viewModel.Results.FirstOrDefault(w => w.Id == id));
            _viewModel = new SearchViewModel(App.Environment);
        }

        protected override void OnNavigatedTo(NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _viewModel.PropertyChanged += ViewModel_PropertyChanged;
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
            SearchingRing.IsActive = _viewModel.IsSearching;

            ErrorText.Text = _viewModel.ErrorMessage ?? string.Empty;
            ErrorText.Visibility = string.IsNullOrEmpty(_viewModel.ErrorMessage)
                ? Visibility.Collapsed
                : Visibility.Visible;

            var results = _viewModel.Results.Where(MatchesType).ToList();
            EmptyStatePanel.Visibility = results.Count == 0 && !_viewModel.IsSearching
                ? Visibility.Visible
                : Visibility.Collapsed;
            EmptyStateText.Text = string.IsNullOrWhiteSpace(QueryBox.Text) ? Lang.T("pages.search.idleTitle") : Lang.T("pages.search.zeroResults");

            // No per-property diffing -- rebuilt on every notification, the
            // same simplicity call as Views/LoginPage.xaml.cs's Render().
            ResultsGrid.Items.Clear();
            foreach (var work in results)
            {
                ResultsGrid.Items.Add(CatalogTileFactory.CreateLandscapeCard(work, caption: false));
            }
        }

        private int _type; // 0 all, 1 movies, 2 series, 3 music

        private bool MatchesType(Playarr.Core.Models.Work work) => _type switch
        {
            1 => work.Kind == Playarr.Core.Models.WorkKind.Movie,
            2 => work.Kind == Playarr.Core.Models.WorkKind.Series,
            3 => work.Kind == Playarr.Core.Models.WorkKind.Artist,
            _ => true,
        };

        /// <summary>The web's search filters: the type of title to show.</summary>
        private void OpenFilters()
        {
            var body = new StackPanel();
            body.Children.Add(Drawer.Segmented(Lang.T("pages.search.typeLabel"), new[] { Lang.T("pages.search.all"), Lang.T("pages.search.filterTypeMovies"), Lang.T("pages.search.filterTypeSeries"), Lang.T("pages.search.filterTypeMusic") }, _type, i =>
            {
                _type = i;
                Render();
                Drawer.TryCloseCurrent();
            }));
            Drawer.Open(Root, Lang.T("pages.library.libraryControls"), Lang.T("pages.search.filters"), body, focusClose: true);
        }

        private void ResultsGrid_ItemClick(object sender, ItemClickEventArgs e)
        {
            if (e.ClickedItem is FrameworkElement element && element.Tag is Guid workId)
            {
                App.Navigation.Navigate(typeof(WorkDetailPage), workId);
            }
        }


        // Web searches as you type.
        /// <summary>Design-report capture: types the query as the viewer would (the system keyboard is not on a hosted runner).</summary>
        internal void SetQueryForTest(string query) => QueryBox.Text = query;

        private void QueryBox_TextChanged(object sender, TextChangedEventArgs e)
        {
            QueryHint.Visibility = string.IsNullOrEmpty(QueryBox.Text) ? Visibility.Visible : Visibility.Collapsed;
            _viewModel.Query = QueryBox.Text;
            _viewModel.Search();
        }

        private void QueryBox_KeyUp(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == VirtualKey.Enter)
            {
                _viewModel.Query = QueryBox.Text;
                _viewModel.Search();
            }
        }
    }
}
