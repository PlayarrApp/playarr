using System;
using System.Linq;
using Windows.UI;
using Windows.UI.Text;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Media;
using Windows.UI.Xaml.Media.Imaging;
using Playarr.Core.Models;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// Builds one catalog tile's visual tree for a <see cref="Work"/> --
    /// shared by <see cref="HomePage"/>'s recently-added row and
    /// <see cref="LibraryPage"/>'s browse grid so both screens render tiles
    /// identically instead of each re-deriving the same layout.
    /// </summary>
    /// <remarks>
    /// <para>
    /// Returns a plain <see cref="FrameworkElement"/> (a <see cref="StackPanel"/>
    /// containing a poster <see cref="Image"/> and a title <see cref="TextBlock"/>)
    /// with <see cref="FrameworkElement.Tag"/> set to the work's
    /// <see cref="Work.Id"/>. Deliberately not itself a <see cref="Button"/>:
    /// both callers add these directly into a <see cref="ListView"/>/
    /// <see cref="GridView"/>'s <c>Items</c> collection (never
    /// <c>ItemsSource</c> plus a bound <c>ItemTemplate</c> -- this project
    /// uses neither <c>{x:Bind}</c> nor <c>{Binding}</c> anywhere, see
    /// <c>Views/LoginPage.xaml.cs</c>'s type-level remarks), and UWP
    /// automatically wraps every non-container item added that way in a real
    /// focusable, clickable item container (a <see cref="ListViewItem"/> or
    /// <see cref="GridViewItem"/>) that its own built-in gamepad XY focus
    /// navigation can already reach -- exactly the "must be a real focusable
    /// control, not a bare Image/TextBlock" requirement, satisfied by the
    /// generated container rather than by this method wrapping its own
    /// return value in a second, redundant focusable control.
    /// </para>
    /// <para>
    /// The caller wires one <c>ItemClick</c> handler for the whole list/grid
    /// (with <c>IsItemClickEnabled="True"</c> and <c>SelectionMode="None"</c>
    /// in XAML) and reads the clicked tile's <see cref="FrameworkElement.Tag"/>
    /// back out of <c>ItemClickEventArgs.ClickedItem</c> -- see
    /// <c>HomePage.xaml.cs</c>'s and <c>LibraryPage.xaml.cs</c>'s own
    /// <c>*_ItemClick</c> handlers.
    /// </para>
    /// </remarks>
    internal static class CatalogTileFactory
    {
        private const double TileWidth = 180;
        private const double TileHeight = 270;

        /// <summary>The landscape card size follows Settings > Appearance > Artwork size (328 x 184 at the default).</summary>
        internal static double CardWidth => Appearance.CardWidth;

        internal static double CardHeight => Appearance.CardHeight;

        private static Style? _cardContainerStyle;

        /// <summary>
        /// Rail item container: no padding, the web's 25 px card gap, and a brand-pink focus ring in place of the
        /// stock focus rectangle (web card focus: lift, shadow and a pink glow ring).
        /// </summary>
        public static Style CardContainerStyle
        {
            get
            {
                if (_cardContainerStyle == null)
                {
                    var style = new Style(typeof(ListViewItem));
                    style.Setters.Add(new Setter(Control.PaddingProperty, new Thickness(0)));
                    style.Setters.Add(new Setter(FrameworkElement.MarginProperty, new Thickness(0, 0, 25, 0)));
                    style.Setters.Add(new Setter(FrameworkElement.MinWidthProperty, 0d));
                    style.Setters.Add(new Setter(FrameworkElement.MinHeightProperty, 0d));
                    style.Setters.Add(new Setter(Control.VerticalContentAlignmentProperty, VerticalAlignment.Top));
                    // CardFocus draws the web focus (lift and glow ring) instead of the system focus rectangle.
                    style.Setters.Add(new Setter(Control.UseSystemFocusVisualsProperty, false));
                    _cardContainerStyle = style;
                }

                return _cardContainerStyle;
            }
        }

        private static Style? _homeCardContainerStyle;

        /// <summary>Home rail container: the web Home rail gap, 24 px at 1920 (measured 352 px card pitch on the 328 px card).</summary>
        public static Style HomeCardContainerStyle
        {
            get
            {
                if (_homeCardContainerStyle == null)
                {
                    var style = new Style(typeof(ListViewItem));
                    foreach (var setter in CardContainerStyle.Setters)
                    {
                        if (setter is Setter { Property: var property } plain && property != FrameworkElement.MarginProperty)
                        {
                            style.Setters.Add(new Setter(property, plain.Value));
                        }
                    }

                    style.Setters.Add(new Setter(FrameworkElement.MarginProperty, new Thickness(0, 0, 24.95, 0)));
                    _homeCardContainerStyle = style;
                }

                return _homeCardContainerStyle;
            }
        }

        private static Style? _gridCardContainerStyle;

        /// <summary>Library grid container: the web grid's 25 px column gap and 56 px row gap, same focus ring as rails.</summary>
        public static Style GridCardContainerStyle
        {
            get
            {
                if (_gridCardContainerStyle == null)
                {
                    var style = new Style(typeof(GridViewItem));
                    foreach (var setter in CardContainerStyle.Setters)
                    {
                        if (setter is Setter { Property: var property } plain && property != FrameworkElement.MarginProperty)
                        {
                            style.Setters.Add(new Setter(property, plain.Value));
                        }
                    }

                    style.Setters.Add(new Setter(FrameworkElement.MarginProperty, new Thickness(0, 0, 25.91, 26.99)));
                    _gridCardContainerStyle = style;
                }

                return _gridCardContainerStyle;
            }
        }

        private static Style? _listCardContainerStyle;

        /// <summary>Library List view container: the web's 0.45 rem (7 px) row gap.</summary>
        public static Style ListCardContainerStyle
        {
            get
            {
                if (_listCardContainerStyle == null)
                {
                    var style = new Style(typeof(GridViewItem));
                    foreach (var setter in CardContainerStyle.Setters)
                    {
                        if (setter is Setter { Property: var property } plain && property != FrameworkElement.MarginProperty)
                        {
                            style.Setters.Add(new Setter(property, plain.Value));
                        }
                    }

                    style.Setters.Add(new Setter(FrameworkElement.MarginProperty, new Thickness(0, 0, 0, 7)));
                    _listCardContainerStyle = style;
                }

                return _listCardContainerStyle;
            }
        }

        /// <summary>
        /// Web Library List row (<c>.is-list .tv-title-card</c>): a 173 x 97 thumbnail, then the title and a
        /// "Genre · Genre • year" line, 31 px apart on a 9 px padded row.
        /// </summary>
        public static FrameworkElement CreateListRow(Work work, double width)
        {
            var art = new Grid
            {
                Width = 173,
                Height = 97,
                CornerRadius = new CornerRadius(8),
                Background = (Brush)Application.Current.Resources["PlayarrSurfaceSoft"],
            };
            var image = new Image { Stretch = Stretch.UniformToFill };
            art.Children.Add(image);
            Artwork.Load(image, work, 173, new[] { ImageKind.Thumb, ImageKind.Backdrop });
            var meta = string.Join(" \u00b7 ", work.Genres.Take(2));
            if (meta.Length == 0)
            {
                meta = WorkLabels.KindLabel(work.Kind);
            }

            if (WorkLabels.YearRange(work) is { } years)
            {
                meta += "  \u2022  " + years;
            }

            var copy = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Spacing = 4 };
            copy.Children.Add(new TextBlock { Text = work.Title, FontSize = 11.5, FontWeight = FontWeights.SemiBold, TextTrimming = TextTrimming.CharacterEllipsis, MaxWidth = width - 173 - 31 - 18 });
            copy.Children.Add(new TextBlock { Text = meta, FontSize = 9.5, Foreground = (Brush)Application.Current.Resources["PlayarrInkMuted"] });
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 31, Padding = new Thickness(9), Width = width, Tag = work.Id };
            row.Children.Add(art);
            row.Children.Add(copy);
            return row;
        }

        private static Style? _coverGridCardContainerStyle;

        /// <summary>Library Cover view container: web's 19.2 px column gap and 32.4 px row gap (clamp(26px, 3 vu, 42px)).</summary>
        public static Style CoverGridCardContainerStyle
        {
            get
            {
                if (_coverGridCardContainerStyle == null)
                {
                    var style = new Style(typeof(GridViewItem));
                    foreach (var setter in CardContainerStyle.Setters)
                    {
                        if (setter is Setter { Property: var property } plain && property != FrameworkElement.MarginProperty)
                        {
                            style.Setters.Add(new Setter(property, plain.Value));
                        }
                    }

                    style.Setters.Add(new Setter(FrameworkElement.MarginProperty, new Thickness(0, 0, 19.2, 32.4)));
                    _coverGridCardContainerStyle = style;
                }

                return _coverGridCardContainerStyle;
            }
        }

        /// <summary>
        /// Web TV Home card: 328x184 landscape art (thumb, else backdrop; a titled placeholder without art),
        /// then the title and the "Kind · year" caption.
        /// </summary>
        public static FrameworkElement CreateLandscapeCard(Work work, bool caption = true, bool cover = false)
        {
            var width = cover ? Appearance.CoverWidth : CardWidth;
            var height = cover ? Appearance.CoverHeight : CardHeight;
            var art = new Grid
            {
                Width = width,
                Height = height,
                CornerRadius = new CornerRadius(12.48),
                Background = (Brush)Application.Current.Resources["PlayarrSurfaceSoft"],
            };
            PaintSnap.Attach(art); // the web paints the art on whole device pixels while its layout box stays fractional
            var episode = work.OnDeckEpisode;
            if (episode == null && work.Image(cover ? ImageKind.Poster : ImageKind.Thumb) == null && work.Image(ImageKind.Backdrop) == null && work.Image(ImageKind.Thumb) == null)
            {
                art.Children.Add(new TextBlock
                {
                    Text = work.Title,
                    FontSize = 10.5,
                    Foreground = (Brush)Application.Current.Resources["PlayarrInkMuted"],
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center,
                });
            }
            else
            {
                var image = new Image { Stretch = Stretch.UniformToFill };
                art.Children.Add(image);
                if (episode != null)
                {
                    Artwork.LoadEpisode(image, work, episode, (int)width);
                }
                else
                {
                    Artwork.Load(image, work, (int)width, cover ? new[] { ImageKind.Poster, ImageKind.Thumb } : new[] { ImageKind.Thumb, ImageKind.Backdrop });
                }
            }

            var stackedPlan = work.StackedResumePlan;
            var isStacked = stackedPlan != null && stackedPlan.IsStacked;
            if (work.WatchPercent is { } percent)
            {
                // .tv-watch-progress: a 3 px line along the bottom edge in the brand colour on a 20 % white track.
                var track = new Grid { Height = 3, VerticalAlignment = VerticalAlignment.Bottom, Background = new SolidColorBrush(Windows.UI.Color.FromArgb(51, 255, 255, 255)), IsHitTestVisible = false };
                track.Children.Add(new Border { Width = System.Math.Max(3, width * percent / 100), HorizontalAlignment = HorizontalAlignment.Left, Background = (Brush)Application.Current.Resources["PlayarrBrand"] });
                art.Children.Add(track);
            }
            else if (work.ShowUnwatched && !isStacked)
            {
                // .tv-watch-unseen: a brand dot with a white ring in the top right corner.
                var dot = new Border
                {
                    Width = 13,
                    Height = 13,
                    CornerRadius = new CornerRadius(6.5),
                    Margin = new Thickness(0, 10.55, 10.54, 0),
                    HorizontalAlignment = HorizontalAlignment.Right,
                    VerticalAlignment = VerticalAlignment.Top,
                    Background = (Brush)Application.Current.Resources["PlayarrBrand"],
                    BorderBrush = new SolidColorBrush(Windows.UI.Color.FromArgb(240, 255, 255, 255)),
                    BorderThickness = new Thickness(2),
                    IsHitTestVisible = false,
                };
                Windows.UI.Xaml.Automation.AutomationProperties.SetLocalizedControlType(dot, "img");
                Windows.UI.Xaml.Automation.AutomationProperties.SetName(dot, "Unwatched"); // the web dot is role="img" with this label
                art.Children.Add(dot);
            }

            if (isStacked && stackedPlan != null)
            {
                var badge = new Border
                {
                    Margin = new Thickness(8, 8, 0, 0),
                    Padding = new Thickness(9, 3, 9, 3),
                    CornerRadius = new CornerRadius(999),
                    HorizontalAlignment = HorizontalAlignment.Left,
                    VerticalAlignment = VerticalAlignment.Top,
                    Background = new SolidColorBrush(Windows.UI.Color.FromArgb(184, 8, 8, 10)),
                    IsHitTestVisible = false,
                    Child = new TextBlock
                    {
                        Text = Playarr.Core.Localization.Lang.T("pages.home.resumeOptions", "count", stackedPlan.Options.Count.ToString()),
                        FontSize = 9,
                        FontWeight = FontWeights.SemiBold,
                        Foreground = new SolidColorBrush(Windows.UI.Colors.White),
                    },
                };
                art.Children.Add(badge);
            }

            var root = new StackPanel { Width = width, Spacing = 0, Tag = work.Id };
            if (!caption)
            {
                // The web's library card is one link ("Open <title>"): the art plus its caption, 213 px tall.
                LayoutExport.Named(root, "Open " + work.Title);
                root.Height = height + 29.41;
            }
            else
            {
                root.Height = height + 29.14; // the web's Home link: the art, the title line and the caption line
            }

            root.MinHeight = root.MaxHeight = root.Height;

            root.Children.Add(RestingShadow(width, height));
            if (isStacked)
            {
                root.Children.Add(StackLayers(width, height));
            }

            root.Children.Add(art);
            root.Children.Add(new TextBlock
            {
                Text = episode != null ? (string.IsNullOrEmpty(episode.Title) ? work.Title : episode.Title) : work.Title,
                // Grid title: the web's 11.9 px (--card-title-size) sits 2 px higher than Home's; rows keep the same pitch.
                FontSize = 11.9,
                FontFamily = WebFont.Face(610),
                FontWeight = WebFont.Weight(610),
                CharacterSpacing = -15,
                Margin = new Thickness(1.91, caption ? 11.16 : 11.52, 0, 0), // --card-copy-inset 0.12rem and --card-copy-gap 0.72rem on the Library grid (LayoutUnit 1/64)
                TextTrimming = TextTrimming.CharacterEllipsis,
                // Library grid rows repeat every 240.5 px, as the web: 184 px art, 12 px gap, 19 px title and a 25.5 px row gap (25 here: layout rounding lifts each 240.5 px row to 241).
                LineHeight = 16,
                LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
            });
            if (!caption)
            {
                return root;
            }

            LayoutExport.Named(root, work.Title + " " + (episode != null ? WorkLabels.OnDeckCaption(work) : WorkLabels.KindWithYear(work)));

            root.Children.Add(new TextBlock
            {
                Text = episode != null ? WorkLabels.OnDeckCaption(work) : WorkLabels.KindWithYear(work),
                FontSize = 8.83,
                FontWeight = FontWeights.Normal,
                LineHeight = 12,
                LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
                Foreground = (Brush)Application.Current.Resources["PlayarrInkMuted"],
                Margin = new Thickness(2, 4.4, 0, -14.43), // the web draws the caption below its link box
            });
            return root;
        }

        // (y offset, edge growth, alpha/255) layers fitted to the two Gaussian shadows of --card-shadow-rest: the edge of a
        // blurred box falls off as A * (1 - Phi(x / sigma)), so each layer adds the alpha that keeps the stack on that curve.
        // 0 10px 20px at 14 % (sigma 10) and 0 3px 8px at 10 % (sigma 4); layers hidden behind the card are left out.
        private static readonly (int Offset, int Grow, byte Alpha)[] RestingShadowLayers =
        {
            (10, 21, 1), (10, 18, 1), (10, 15, 1), (10, 12, 2), (10, 9, 3), (10, 6, 4), (10, 3, 4), (10, 0, 5), (10, -3, 4), (10, -6, 4), (10, -9, 3),
            (3, 8, 1), (3, 6, 2), (3, 4, 3), (3, 2, 4), (3, 0, 6), (3, -2, 4),
        };

        /// <summary>
        /// Web's resting card shadow (<c>--card-shadow-rest</c>: 0 10px 20px at 14 %, 0 3px 8px at 10 %) as stacked
        /// rounded layers on a zero-size canvas before the art, so it paints beneath the card and moves nothing.
        /// </summary>
        private static Canvas StackLayers(double width, double height)
        {
            var canvas = new Canvas { Width = 0, Height = 0, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false };
            var far = new Border
            {
                Width = System.Math.Max(0, width - 32),
                Height = height,
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Windows.UI.Color.FromArgb(34, 56, 38, 33)),
            };
            Canvas.SetLeft(far, 16);
            Canvas.SetTop(far, -6);
            canvas.Children.Add(far);
            var near = new Border
            {
                Width = System.Math.Max(0, width - 16),
                Height = height,
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Windows.UI.Color.FromArgb(62, 56, 38, 33)),
            };
            Canvas.SetLeft(near, 8);
            Canvas.SetTop(near, -3);
            canvas.Children.Add(near);
            return canvas;
        }

        private static Canvas RestingShadow(double width, double height)
        {
            var canvas = new Canvas { Width = 0, Height = 0, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false };
            foreach (var (offset, grow, alpha) in RestingShadowLayers)
            {
                var layer = new Border
                {
                    Width = width + 2 * grow,
                    Height = height + 2 * grow,
                    CornerRadius = new CornerRadius(System.Math.Max(0, 12 + grow)),
                    Background = new SolidColorBrush(Windows.UI.Color.FromArgb(alpha, 56, 38, 33)),
                };
                Canvas.SetLeft(layer, -grow);
                Canvas.SetTop(layer, offset - grow);
                canvas.Children.Add(layer);
            }

            return canvas;
        }

        public static FrameworkElement CreateTile(Work work, Uri? posterUri)
        {
            var posterHost = new Border
            {
                Width = TileWidth,
                Height = TileHeight,
                Background = (Brush)Application.Current.Resources["PlayarrSurfaceSoft"],
                CornerRadius = new CornerRadius(4),
            };

            if (posterUri != null)
            {
                posterHost.Child = new Image
                {
                    Source = new BitmapImage(posterUri),
                    Stretch = Stretch.UniformToFill,
                };
            }

            var title = new TextBlock
            {
                Text = work.Title,
                Width = TileWidth,
                Margin = new Thickness(0, 8, 0, 0),
                TextWrapping = TextWrapping.NoWrap,
                TextTrimming = TextTrimming.CharacterEllipsis,
            };

            var root = new StackPanel
            {
                Width = TileWidth,
                Margin = new Thickness(0, 0, 20, 20),
                Tag = work.Id,
            };
            root.Children.Add(posterHost);
            root.Children.Add(title);

            return root;
        }
    }
}
