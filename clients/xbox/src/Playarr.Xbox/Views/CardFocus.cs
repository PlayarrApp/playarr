using System;
using System.Linq;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Controls.Primitives;
using Windows.UI.Xaml.Input;
using Windows.UI.Xaml.Media;
using Windows.UI.Xaml.Media.Animation;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// The web's media-card focus (docs/design/page-layout.md section 5, item 1a): the card lifts and its art gets the
    /// brand-pink glow ring that follows its corners; no fill. Cards are StackPanels whose first child is the art Grid
    /// (<see cref="CatalogTileFactory"/>, episode cards). One shared behaviour for every card list.
    /// </summary>
    internal static class CardFocus
    {
        public const double Lift = -7;
        public const double LibraryLift = -5; // measured: the web library card sits 2 px lower than Home cards when focused
        private static readonly TimeSpan Duration = TimeSpan.FromMilliseconds(260);

        /// <param name="halo">False for a rail whose container has no room for the soft glow and the art scale (reserve it with <see cref="ReserveFocusRoom"/> instead).</param>
        public static void Attach(ListViewBase list, bool halo = true, double ringOutset = 0, double lift = Lift, double cardScale = 1.015)
        {
            // No selection, hover, press or focus fill: the web card shows only the lift, the scale and the glow ring.
            list.ContainerContentChanging += (s, e) =>
            {
                if (e.ItemContainer is SelectorItem container)
                {
                    container.Loaded += (c, a) => ClearFill(container);
                    ClearFill(container);
                }
            };
            list.GotFocus += (s, e) => Apply(e.OriginalSource, true, halo, ringOutset, lift, cardScale);
            list.LostFocus += (s, e) => Apply(e.OriginalSource, false, halo, ringOutset, lift, cardScale);
        }

        /// <summary>
        /// Web's focus overflow (docs: 48 px each side for lift, ring and glow): grows the list's clip box by
        /// <paramref name="room"/> on every side and pads its items back, so cards, rails and pages keep their layout.
        /// </summary>
        public static void ReserveFocusRoom(Control list, double left = 48, double top = 48, double right = 48, double bottom = 48)
        {
            list.Margin = new Thickness(list.Margin.Left - left, list.Margin.Top - top, list.Margin.Right - right, list.Margin.Bottom - bottom);
            if (list is ScrollViewer { Content: FrameworkElement content })
            {
                // A ScrollViewer's own Padding sits outside its clip box (its template puts it on the presenter's Margin), so the
                // room must go on the content. A list pads its items inside the clip box.
                content.Margin = new Thickness(content.Margin.Left + left, content.Margin.Top + top, content.Margin.Right + right, content.Margin.Bottom + bottom);
            }
            else
            {
                list.Padding = new Thickness(list.Padding.Left + left, list.Padding.Top + top, list.Padding.Right + right, list.Padding.Bottom + bottom);
            }

            if (!double.IsNaN(list.Height))
            {
                list.Height += top + bottom;
            }

            if (!double.IsNaN(list.Width))
            {
                list.Width += left + right;
            }
        }

        /// <summary>
        /// Expands a rail's top clip area for the focused-card lift without moving its resting cards or changing the
        /// rail's contribution to its parent layout. This mirrors the web rails' top padding and compensating margin.
        /// </summary>
        public static void ReserveTopLiftRoom(ListView list, double pixels)
        {
            list.Height += pixels;
            list.Margin = new Thickness(list.Margin.Left, list.Margin.Top - pixels, list.Margin.Right, list.Margin.Bottom);
            list.Padding = new Thickness(list.Padding.Left, list.Padding.Top + pixels, list.Padding.Right, list.Padding.Bottom);
        }

        /// <summary>
        /// Web TV puts focus on a card when a page opens: the first one, or on Back the one that was focused when the
        /// viewer left. <paramref name="target"/> returns that card's container once it is realised (see
        /// <see cref="FocusClaim"/>, which keeps claiming it until focus sticks).
        /// </summary>
        public static void FocusWhenReady(ListViewBase list, Func<Control?> target) => FocusClaim.Start(list, target);

        public static void FocusWhenReady(ListViewBase list, Func<Control?> target, Func<bool> shouldCancel) =>
            FocusClaim.Start(list, target, shouldCancel);

        public static void FocusWhenReady(ListViewBase list, Func<Control?> target, Func<bool> shouldCancel, Func<bool> isComplete) =>
            FocusClaim.Start(list, target, shouldCancel, isComplete);

        public static void FocusWhenReady(ListViewBase list, Func<Control?> target, Action onStopped) =>
            FocusClaim.Start(list, target, () => false, null, onStopped);

        public static void FocusFirstWhenReady(ListViewBase list) =>
            FocusClaim.Start(list, () => list.ContainerFromIndex(0) as Control);

        private static void ClearFill(DependencyObject container)
        {
            var count = VisualTreeHelper.GetChildrenCount(container);
            for (var i = 0; i < count; i++)
            {
                var child = VisualTreeHelper.GetChild(container, i);
                if (child is ListViewItemPresenter presenter)
                {
                    var none = new SolidColorBrush(Windows.UI.Colors.Transparent);
                    presenter.SelectedBackground = presenter.SelectedPointerOverBackground = presenter.SelectedPressedBackground = none;
                    presenter.PointerOverBackground = presenter.PressedBackground = presenter.FocusBorderBrush = none;
                    presenter.FocusSecondaryBorderBrush = none;
                    presenter.PointerOverBackground = none;
                    return;
                }

                ClearFill(child);
            }
        }

        /// <summary>
        /// The glow's soft part, <c>0 0 20px 4px</c> at 45 % of the glow colour beyond the 3 px ring: stacked outward 2 px
        /// strokes fading with distance, on a zero-size canvas that is the card's last child (it never moves the art).
        /// </summary>
        private static void SetSoftGlow(Panel card, Grid art, bool focused, double ringOutset)
        {
            Canvas? canvas = null;
            foreach (var child in card.Children)
            {
                if (child is Canvas { Tag: "glow" } existing)
                {
                    canvas = existing;
                }
            }

            if (canvas == null)
            {
                if (!focused || art.ActualWidth <= 0)
                {
                    return;
                }

                canvas = new Canvas { Tag = "glow", Height = 0, Width = 0, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false, Visibility = Visibility.Collapsed };
                var radius = art.CornerRadius.TopLeft;
                // The canvas starts below the card's stacked children, so the art's top-left is that far up.
                var origin = new Windows.Foundation.Point(0, 0);
                foreach (var child in card.Children)
                {
                    origin.Y -= ((FrameworkElement)child).ActualHeight + ((FrameworkElement)child).Margin.Top + ((FrameworkElement)child).Margin.Bottom;
                }

                // --card-shadow-focus: 0 24px 48px at 30 % and 0 10px 20px at 20 %, as stacked layers fitted to each Gaussian
                // (a layer's alpha keeps the stack on A * (1 - Phi(edge / sigma))). It sits before the art, so it paints beneath it.
                var shadowCanvas = new Canvas { Tag = "focus-shadow", Height = 0, Width = 0, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false, Visibility = Visibility.Collapsed };
                // Dark theme: the web's shadow colour (56 38 33) is lighter than the dark page, and the measured web dark
                // ref shows the page colour again 12 px below a focused card, so only light theme gets the extra layers.
                if (Theme.IsLight)
                {
                    var shadowLayers = new System.Collections.Generic.List<GlowBitmap.Layer>();
                    foreach (var (offset, grow, alpha) in FocusShadowLayers)
                    {
                        shadowLayers.Add(new GlowBitmap.Layer(-grow, offset - grow, art.ActualWidth + 2 * grow, art.ActualHeight + 2 * grow, Math.Max(0, radius + grow), 0, alpha, 56, 38, 33));
                    }

                    // One pre-blended bitmap instead of 25 stacked translucent fills (see GlowBitmap).
                    const int shadowPad = 88;
                    var shadowKey = FormattableString.Invariant($"shadow|{art.ActualWidth:R}|{art.ActualHeight:R}|{radius:R}");
                    var shadowImage = GlowBitmap.Plate(GlowBitmap.Render(shadowKey, shadowLayers, (int)Math.Ceiling(art.ActualWidth) + 2 * shadowPad, (int)Math.Ceiling(art.ActualHeight) + 2 * shadowPad, shadowPad));
                    Canvas.SetLeft(shadowImage, -shadowPad);
                    Canvas.SetTop(shadowImage, -shadowPad);
                    shadowCanvas.Children.Add(shadowImage);
                }

                card.Children.Insert(0, shadowCanvas);

                var color = Theme.CardGlow;
                var glowLayers = new System.Collections.Generic.List<GlowBitmap.Layer>();
                for (var k = 0; k < 11; k++)
                {
                    // Distance from the art edge: the spread (to 7 px) is solid, the 20 px blur fades the rest.
                    var d = 1 + k * 2; // the 3 px ring sits inside the art edge, so the halo starts at the edge
                    var fade = k < 2 ? 1 : Math.Pow(1 - (k - 1) / 11.0, 2);
                    glowLayers.Add(new GlowBitmap.Layer(-d, -d, art.ActualWidth + 2 * d, art.ActualHeight + 2 * d, radius + d, 2, (byte)(255 * 0.45 * fade), color.R, color.G, color.B));
                }

                const int glowPad = 24;
                var glowKey = FormattableString.Invariant($"glow|{art.ActualWidth:R}|{art.ActualHeight:R}|{radius:R}|{color.R},{color.G},{color.B}");
                var glowImage = GlowBitmap.Plate(GlowBitmap.Render(glowKey, glowLayers, (int)Math.Ceiling(art.ActualWidth) + 2 * glowPad, (int)Math.Ceiling(art.ActualHeight) + 2 * glowPad, glowPad));
                Canvas.SetLeft(glowImage, origin.X - glowPad);
                Canvas.SetTop(glowImage, origin.Y - glowPad);
                canvas.Children.Add(glowImage);

                if (ringOutset > 0)
                {
                    // Web library cards: the 3 px ring sits outside the scaled art by the outline offset.
                    const double artScale = 1.025;
                    var width = art.ActualWidth * artScale + 2 * ringOutset;
                    var height = art.ActualHeight * artScale + 2 * ringOutset;
                    var outer = new Border
                    {
                        Width = width,
                        Height = height,
                        CornerRadius = new CornerRadius(radius * artScale + ringOutset),
                        BorderThickness = new Thickness(3),
                        BorderBrush = new SolidColorBrush(Theme.CardGlow),
                    };
                    Canvas.SetLeft(outer, origin.X + (art.ActualWidth - width) / 2);
                    Canvas.SetTop(outer, origin.Y + (art.ActualHeight - height) / 2);
                    canvas.Children.Add(outer);
                }

                card.Children.Add(canvas);

            }

            canvas.Visibility = focused ? Visibility.Visible : Visibility.Collapsed;
            foreach (var child in card.Children)
            {
                if (child is Canvas { Tag: "focus-shadow" } focusShadow)
                {
                    focusShadow.Visibility = canvas.Visibility;
                }
            }
        }

        private static readonly (int Offset, int Grow, byte Alpha)[] FocusShadowLayers =
        {
            (24, 60, 1), (24, 48, 1), (24, 42, 2), (24, 36, 3), (24, 30, 3), (24, 24, 5), (24, 18, 6), (24, 12, 7), (24, 6, 9), (24, 0, 8), (24, -6, 9), (24, -12, 9), (24, -18, 7), (24, -24, 6),
            (10, 24, 1), (10, 18, 2), (10, 15, 2), (10, 12, 3), (10, 9, 4), (10, 6, 5), (10, 3, 6), (10, 0, 7), (10, -3, 7), (10, -6, 5), (10, -9, 5),
        };

        /// <summary>The soft glow and the art scale (<c>--card-art-scale</c>, 1.025 about the centre; the caption stays put).</summary>
        private static void ApplyHalo(Panel card, Grid art, bool focused, double ringOutset)
        {
            SetSoftGlow(card, art, focused, ringOutset);
            PaintSnap.Attach(art);
            var scale = PaintSnap.FocusScale(art)!;

            var target = focused ? 1.025 : 1;
            if (ParityClock.IsPinned)
            {
                // A parity capture shows the settled state: the end value is set directly so the frame never depends on when an animated transform was last re-rasterised.
                scale.ScaleX = scale.ScaleY = target;
                PaintSnap.Update(art);
                return;
            }

            var grow = new Storyboard();
            foreach (var axis in new[] { "ScaleX", "ScaleY" })
            {
                var frames = new DoubleAnimationUsingKeyFrames();
                frames.KeyFrames.Add(new SplineDoubleKeyFrame { Value = target, KeyTime = KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(240)), KeySpline = new KeySpline { ControlPoint1 = new Windows.Foundation.Point(0.2, 0.8), ControlPoint2 = new Windows.Foundation.Point(0.2, 1) } });
                Storyboard.SetTarget(frames, scale);
                Storyboard.SetTargetProperty(frames, axis);
                grow.Children.Add(frames);
            }

            grow.Begin();

        }

        private sealed class InkHolder
        {
            public Brush? Brush;
        }

        private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<TextBlock, InkHolder> RestingInk = new System.Runtime.CompilerServices.ConditionalWeakTable<TextBlock, InkHolder>();

        private static void Apply(object source, bool focused, bool halo, double ringOutset, double lift, double cardScale)
        {
            if (!(source is SelectorItem { ContentTemplateRoot: Panel card }))
            {
                return;
            }

            // The web turns the caption lines to the pure focus ink (white in dark, black in light) while the card has focus.
            var captions = new System.Collections.Generic.List<TextBlock>();
            foreach (var child in card.Children)
            {
                if (child is TextBlock direct)
                {
                    captions.Add(direct);
                }
                else if (child is StackPanel { Orientation: Orientation.Horizontal } captionRow)
                {
                    captions.AddRange(captionRow.Children.OfType<TextBlock>());
                }
            }

            foreach (var caption in captions)
            {
                {
                    if (!RestingInk.TryGetValue(caption, out var resting))
                    {
                        resting = new InkHolder { Brush = caption.Foreground };
                        RestingInk.Add(caption, resting);
                    }

                    caption.Foreground = focused ? (Brush)Application.Current.Resources["PlayarrFocusInk"] : resting.Brush;
                }
            }

            // The art is the first Grid; a resting-shadow canvas may sit before it.
            Grid? art = null;
            foreach (var child in card.Children)
            {
                if (child is Grid grid)
                {
                    art = grid;
                    break;
                }
            }

            if (art == null)
            {
                return;
            }

            // Dark theme --card-glow-color is --brand-ink; the ring is 3 px (WCAG 2.4.13).
            // A rounded 3 px ring over the art's edge (the art grid clips its children to its corners, so it cannot sit outside).
            Border? ring = null;
            foreach (var child in art.Children)
            {
                if (child is Border { Tag: "ring" } existing)
                {
                    ring = existing;
                }
            }

            if (ring == null)
            {
                ring = new Border
                {
                    Tag = "ring",
                    BorderThickness = new Thickness(3),
                    BorderBrush = new SolidColorBrush(Theme.CardGlow),
                    CornerRadius = art.CornerRadius,
                    IsHitTestVisible = false,
                    Visibility = Visibility.Collapsed,
                };
                art.Children.Add(ring);
            }

            // A ring outset from the art is drawn by the glow canvas instead (the art clips its own children).
            ring.Visibility = focused && !(halo && ringOutset > 0) ? Visibility.Visible : Visibility.Collapsed;
            if (halo)
            {
                ApplyHalo(card, art, focused, ringOutset);
            }

            // The web lifts the whole link: 1.5 % up in size about its centre (the art adds its own 1.025) and --card-lift up.
            if (!(card.RenderTransform is CompositeTransform move))
            {
                move = new CompositeTransform();
                card.RenderTransform = move;
                card.RenderTransformOrigin = new Windows.Foundation.Point(0.5, 0.5);
            }

            if (ParityClock.IsPinned)
            {
                // Settled state set directly in a parity capture (see ApplyHalo).
                move.TranslateY = focused ? lift : 0;
                move.ScaleX = move.ScaleY = focused ? cardScale : 1;
                return;
            }

            // --card-lift-ease: cubic-bezier(0.2, 0.8, 0.2, 1) over --card-lift-duration.
            var story = new Storyboard();
            foreach (var (property, value) in new[] { ("TranslateY", focused ? lift : 0), ("ScaleX", focused ? cardScale : 1), ("ScaleY", focused ? cardScale : 1) })
            {
                var animation = new DoubleAnimationUsingKeyFrames();
                animation.KeyFrames.Add(new SplineDoubleKeyFrame
                {
                    Value = value,
                    KeyTime = KeyTime.FromTimeSpan(Duration),
                    KeySpline = new KeySpline { ControlPoint1 = new Windows.Foundation.Point(0.2, 0.8), ControlPoint2 = new Windows.Foundation.Point(0.2, 1) },
                });
                Storyboard.SetTarget(animation, move);
                Storyboard.SetTargetProperty(animation, property);
                story.Children.Add(animation);
            }

            story.Begin();
        }
    }
}
