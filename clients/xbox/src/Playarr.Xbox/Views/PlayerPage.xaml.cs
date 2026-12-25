using System;
using System.Linq;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.ComponentModel;
using Windows.UI.Core;
using Windows.UI.Xaml;
using Windows.System.Display;
using Windows.UI.Xaml.Automation;
using Windows.UI.Xaml.Controls;
using Windows.UI.Xaml.Navigation;
using Playarr.Core.Localization;
using Playarr.Core.Models;
using Playarr.Core.Playback;
using Playarr.Xbox;
using Playarr.Xbox.ViewModels;

namespace Playarr.Xbox.Views
{
    /// <summary>
    /// The playback screen -- the whole reason this client is a native UWP
    /// app rather than a packaged web app. See <c>PlayerViewModel</c>'s
    /// type-level remarks for the playback-negotiation and track-selection
    /// details; this file only follows the page/Render() shape every other
    /// screen in this app uses (see <c>Views/LoginPage.xaml.cs</c>'s own
    /// remarks for that pattern in full).
    /// </summary>
    /// <remarks>
    /// <strong>One necessary deviation from the documented pattern:</strong>
    /// every other page's constructor builds its ViewModel from
    /// <c>App.Environment</c> alone. This page's ViewModel additionally needs
    /// the media-file id (and optional resume position / title) carried on
    /// <c>Frame.Navigate</c>'s parameter, which UWP only exposes via
    /// <c>e.Parameter</c> inside <see cref="OnNavigatedTo"/> -- never in a
    /// page's constructor. So <see cref="_viewModel"/> is built in
    /// <see cref="OnNavigatedTo"/> instead, guarded against a missing/wrong-typed
    /// parameter (falls back to going back rather than crashing on a null
    /// media file id -- this should only ever happen from a caller bug once
    /// the Screens phase wires a real "Play" entry point, since nothing else
    /// navigates here today).
    /// </remarks>
    public sealed partial class PlayerPage : Page
    {
        private PlayerViewModel? _viewModel;
        private PlayerNavigationParameter? _parameter;
        private EndOfPlaybackPhase _lastEndPhase = EndOfPlaybackPhase.Playing;
        private IList<Work>? _renderedSuggestions;
        private DisplayRequest? _displayRequest;
        private DispatcherTimer? _idleTimer;

        private readonly DispatcherTimer _chromeTicker = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
        private readonly DispatcherTimer _chromeHide = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
        private bool _updatingScrubber;

        public PlayerPage()
        {
            InitializeComponent();
            // Roles the layout export reports (the web's names for these parts): the video, the slider, and each control's drawn icon.
            foreach (var control in new[] { CloseButton, PrevButton, PlayPauseButton, NextButton, MuteButton, AudioButton, SubtitlesButton, QueueButton, InfoButton, DeviceButton, FullscreenButton })
            {
                if (control.Content is Grid icon)
                {
                }
            }

            _chromeTicker.Tick += (s, e) => UpdateChrome();
            _chromeHide.Tick += (s, e) => HideChrome();
            // Any key except Back (which the app handles first) or pointer movement keeps the controls up.
            AddHandler(KeyDownEvent, new Windows.UI.Xaml.Input.KeyEventHandler((s, e) =>
            {
                if (e.Key != Windows.System.VirtualKey.Escape && e.Key != Windows.System.VirtualKey.GoBack && e.Key != Windows.System.VirtualKey.GamepadB)
                {
                    ShowChrome();
                }
            }), true);
            PreviewKeyDown += Page_PreviewKeyDown;
            PointerMoved += (s, e) => ShowChrome();
        }

        // Whether the controls are up (set the moment they are asked to show or hide, ahead of the 240 ms slide).
        private bool _chromeShown = true;

        private void ShowChrome()
        {
            if (!_chromeShown)
            {
                _chromeShown = true;
                ChromePanel.Visibility = Visibility.Visible;
                ChromePanel.UpdateLayout(); // focus needs the controls laid out
                AnimateScrim(Scrim.Height, 0, null);
            }

            _chromeHide.Stop();
            _chromeHide.Start();
        }

        // Parity capture holds the controls open so the delayed screenshot still shows them (web captures the paused, controlled frame).
        private bool _chromePinnedForTest;

        private void HideChrome(bool force = false)
        {
            _chromeHide.Stop();
            if (_chromePinnedForTest && !force)
            {
                return;
            }

            if (_openPanel == null && _chromeShown)
            {
                _chromeShown = false;
                // Focus returns to the video surface as the controls leave (web: the video takes focus when the controls hide).
                if (Windows.UI.Xaml.Input.FocusManager.GetFocusedElement() is DependencyObject focused && IsInChrome(focused))
                {
                    VideoSurface.Focus(FocusState.Programmatic);
                }

                AnimateScrim(0, Scrim.Height, () => { if (!_chromeShown) ChromePanel.Visibility = Visibility.Collapsed; });
            }
        }

        // A click on the video only reveals the controls (web: a hidden player ignores the first press).
        private void MuteButton_Click(object sender, RoutedEventArgs e)
        {
            if (_viewModel != null)
            {
                _viewModel.Player.IsMuted = !_viewModel.Player.IsMuted;
                MuteIcon.Glyph = _viewModel.Player.IsMuted ? "\uE74F" : "\uE767";
                AutomationProperties.SetName(MuteButton, _viewModel.Player.IsMuted ? Lang.T("components.player.controls.unmute") : Lang.T("components.player.controls.mute"));
            }
        }

        private void VolumeSlider_ValueChanged(object sender, Windows.UI.Xaml.Controls.Primitives.RangeBaseValueChangedEventArgs e)
        {
            if (_viewModel != null)
            {
                _viewModel.Player.Volume = e.NewValue / 100;
            }
        }

        private void FullscreenButton_Click(object sender, RoutedEventArgs e)
        {
            var view = Windows.UI.ViewManagement.ApplicationView.GetForCurrentView();
            if (view.IsFullScreenMode)
            {
                view.ExitFullScreenMode();
            }
            else
            {
                view.TryEnterFullScreenMode();
            }

            AutomationProperties.SetName(FullscreenButton, view.IsFullScreenMode ? Lang.T("components.player.controls.exitFullscreen") : Lang.T("components.player.controls.enterFullscreen"));
        }

        private void VideoSurface_Click(object sender, RoutedEventArgs e) => ShowChrome();

        private bool IsInChrome(DependencyObject node)
        {
            for (var n = node; n != null; n = Windows.UI.Xaml.Media.VisualTreeHelper.GetParent(n))
            {
                if (ReferenceEquals(n, ChromePanel))
                {
                    return true;
                }
            }

            return false;
        }

        // Control row in D-pad order (audio tracks are chosen in the audio and subtitles panel, so the audio icon is no stop): disabled controls are skipped, as on web (where the mute and fullscreen buttons are not D-pad stops on a TV).
        private Button[] Row() => new[] { PrevButton, PlayPauseButton, NextButton, SubtitlesButton, QueueButton, QualityButton, InfoButton, DeviceButton }
            .Where(b => b.IsEnabled && b.Visibility == Visibility.Visible).ToArray();

        private static char DirectionOf(Windows.System.VirtualKey key) => key switch
        {
            Windows.System.VirtualKey.Left or Windows.System.VirtualKey.GamepadDPadLeft or Windows.System.VirtualKey.GamepadLeftThumbstickLeft => 'L',
            Windows.System.VirtualKey.Right or Windows.System.VirtualKey.GamepadDPadRight or Windows.System.VirtualKey.GamepadLeftThumbstickRight => 'R',
            Windows.System.VirtualKey.Up or Windows.System.VirtualKey.GamepadDPadUp or Windows.System.VirtualKey.GamepadLeftThumbstickUp => 'U',
            Windows.System.VirtualKey.Down or Windows.System.VirtualKey.GamepadDPadDown or Windows.System.VirtualKey.GamepadLeftThumbstickDown => 'D',
            _ => '\0',
        };

        /// <summary>
        /// The web player's D-pad: focus starts on the video; the first arrow reveals the controls on play/pause and moves from
        /// there; left and right walk the row and stop at its ends; up leaves the row for the scrubber (or opens the track,
        /// queue and info panels); down from the scrubber returns to play/pause; OK on the video only reveals the controls.
        /// </summary>
        private void Page_PreviewKeyDown(object sender, Windows.UI.Xaml.Input.KeyRoutedEventArgs e)
        {
            if (_openPanel != null || EndPanel.Visibility == Visibility.Visible || ErrorPanel.Visibility == Visibility.Visible)
            {
                return;
            }

            var direction = DirectionOf(e.Key);
            var select = e.Key == Windows.System.VirtualKey.Enter || e.Key == Windows.System.VirtualKey.GamepadA;
            if (direction == '\0' && !select)
            {
                return;
            }

            var focused = Windows.UI.Xaml.Input.FocusManager.GetFocusedElement();
            if (ReferenceEquals(focused, VideoSurface) || !_chromeShown)
            {
                var wasShown = _chromeShown;
                ShowChrome();
                PlayPauseButton.Focus(FocusState.Keyboard);
                if (!wasShown)
                {
                    // First input while controls are hidden only reveals them; it never pauses or moves focus away.
                    e.Handled = true;
                    return;
                }

                if (direction != '\0')
                {
                    MoveFrom(PlayPauseButton, direction);
                }
                else if (PlayerStagePolicy.SurfaceSelectTogglesPlayback(wasShown))
                {
                    // OK on the video when controls are already visible toggles play/pause.
                    PlayPauseButton_Click(PlayPauseButton, new RoutedEventArgs());
                }

                e.Handled = true;
                return;
            }

            if (ReferenceEquals(focused, Scrubber))
            {
                if (direction == 'U')
                {
                    CloseButton.Focus(FocusState.Keyboard);
                    e.Handled = true;
                }
                else if (direction == 'D')
                {
                    PlayPauseButton.Focus(FocusState.Keyboard);
                    e.Handled = true;
                }
                else if (select)
                {
                    PlayPauseButton_Click(PlayPauseButton, new RoutedEventArgs());
                    e.Handled = true;
                }

                return;
            }

            if (ReferenceEquals(focused, CloseButton))
            {
                if (direction == 'D')
                {
                    Scrubber.Focus(FocusState.Keyboard);
                }

                e.Handled = direction != '\0';
                return;
            }

            if (focused is Button button && Row().Contains(button) && direction != '\0')
            {
                MoveFrom(button, direction);
                e.Handled = true;
            }
        }

        private void MoveFrom(Button button, char direction)
        {
            var row = Row();
            var at = Array.IndexOf(row, button);
            switch (direction)
            {
                case 'L':
                    row[Math.Max(0, at - 1)].Focus(FocusState.Keyboard);
                    break;
                case 'R':
                    row[Math.Min(row.Length - 1, at + 1)].Focus(FocusState.Keyboard);
                    break;
                case 'U':
                    if (ReferenceEquals(button, SubtitlesButton) || ReferenceEquals(button, AudioButton))
                    {
                        TogglePanel(TracksPanel, button);
                    }
                    else if (ReferenceEquals(button, QueueButton))
                    {
                        QueueButton_Click(button, new RoutedEventArgs());
                    }
                    else if (ReferenceEquals(button, QualityButton))
                    {
                        InfoButton_Click(button, new RoutedEventArgs());
                    }
                    else
                    {
                        Scrubber.Focus(FocusState.Keyboard);
                    }

                    break;
            }
        }

        /// <summary>240 ms ease, as the web's .player-scrim transition.</summary>
        private void AnimateScrim(double from, double to, Action? done)
        {
            var animation = new Windows.UI.Xaml.Media.Animation.DoubleAnimation
            {
                From = from,
                To = to,
                Duration = TimeSpan.FromMilliseconds(240),
                EasingFunction = new Windows.UI.Xaml.Media.Animation.QuadraticEase(),
            };
            Windows.UI.Xaml.Media.Animation.Storyboard.SetTarget(animation, ScrimMove);
            Windows.UI.Xaml.Media.Animation.Storyboard.SetTargetProperty(animation, "Y");
            var story = new Windows.UI.Xaml.Media.Animation.Storyboard();
            story.Children.Add(animation);
            if (done != null)
            {
                story.Completed += (s, e) => done();
            }

            story.Begin();
        }

        private void UpdateChrome()
        {
            var session = _viewModel?.Player.PlaybackSession;
            if (session == null)
            {
                return;
            }

            // The source's duration and offset, as progress reporting uses: NaturalDuration is unknown (MaxValue) for
            // streamed media and covers only the returned stream after a seek-ahead transcode.
            var info = _viewModel!.PlaybackInfo;
            var offset = TimeSpan.FromMilliseconds(info?.SourceOffsetMs ?? 0);
            var duration = info != null && info.DurationMs > 0 ? TimeSpan.FromMilliseconds(info.DurationMs) : TimeSpan.Zero;
            var position = session.Position + offset;
            _updatingScrubber = true;
            Scrubber.Maximum = Math.Max(1, duration.TotalSeconds);
            Scrubber.Value = Math.Min(Scrubber.Maximum, position.TotalSeconds);
            _updatingScrubber = false;
            TimeText.Text = $"{Clock(position)} / {Clock(duration)}";
            QualityText.Text = QualityLabel();
            AutomationProperties.SetName(QualityButton, Lang.T("components.player.controls.qualityButtonLabel", "label", QualityLabel()));
            var hasNext = _parameter != null && _parameter.UpNext.Count > 0;
            NextButton.IsEnabled = hasNext;
            NextButton.Opacity = hasNext ? 1 : 0.28;
            var hasPrevious = _parameter != null && _parameter.Previous.Count > 0;
            PrevButton.IsEnabled = hasPrevious;
            PrevButton.Opacity = hasPrevious ? 1 : 0.28;
            var playing = session.PlaybackState == Windows.Media.Playback.MediaPlaybackState.Playing;
            PlayPauseIcon.Glyph = playing ? "\uE769" : "\uE768";
            AutomationProperties.SetName(PlayPauseButton, playing ? Lang.T("components.player.controls.pause") : Lang.T("components.player.controls.play"));
            var items = (_parameter?.Previous.Count ?? 0) + 1 + (_parameter?.UpNext.Count ?? 0);
            AutomationProperties.SetName(QueueButton, items == 1 ? Lang.T("components.player.controls.playlistLabelSingular", "count", "1") : Lang.T("components.player.controls.playlistLabelPlural", "count", items.ToString()));
            var audioCount = info?.AudioTracks.Count ?? 0;
            AudioButton.IsEnabled = audioCount > 1;
            AudioButton.Opacity = audioCount > 1 ? 1 : 0.28;
            var audioName = info?.AudioTracks.FirstOrDefault(t => t.Id == _viewModel!.SelectedAudioTrackId);
            AutomationProperties.SetName(AudioButton, audioCount > 1 ? Lang.T("components.player.controls.audioButtonLabel", "label", audioName != null ? TrackLabels.AudioTrackLabel(audioName) : Lang.T("pages.workDetail.automatic")) : Lang.T("components.player.controls.audioButtonLabel", "label", Lang.T("components.player.controls.unavailable")));
            var subtitle = info?.SubtitleTracks.FirstOrDefault(t => t.Id == _viewModel!.SelectedSubtitleTrackId);
            AutomationProperties.SetName(SubtitlesButton, Lang.T("components.player.controls.subtitlesButtonLabel", "label", subtitle == null ? Lang.T("components.player.controls.off") : subtitle.Label ?? subtitle.Language ?? subtitle.Id));
        }

        private static string Clock(TimeSpan time) =>
            time.TotalHours >= 1 ? $"{(int)time.TotalHours}:{time.Minutes:00}:{time.Seconds:00}" : $"{time.Minutes}:{time.Seconds:00}";

        // Seeking keeps focus on the scrubber (owner rule).
        private void Scrubber_ValueChanged(object sender, Windows.UI.Xaml.Controls.Primitives.RangeBaseValueChangedEventArgs e)
        {
            if (!_updatingScrubber && _viewModel != null)
            {
                var offset = TimeSpan.FromMilliseconds(_viewModel.PlaybackInfo?.SourceOffsetMs ?? 0);
                var target = TimeSpan.FromSeconds(e.NewValue) - offset;
                _viewModel.Player.PlaybackSession.Position = target < TimeSpan.Zero ? TimeSpan.Zero : target;
            }
        }

        private void PlayPauseButton_Click(object sender, RoutedEventArgs e)
        {
            var player = _viewModel?.Player;
            if (player == null)
            {
                return;
            }

            if (player.PlaybackSession.PlaybackState == Windows.Media.Playback.MediaPlaybackState.Playing)
            {
                player.Pause();
            }
            else
            {
                player.Play();
            }

            UpdateChrome();
        }

        protected override void OnNavigatedTo(NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);

            if (e.Parameter is not PlayerNavigationParameter parameter)
            {
                if (App.Navigation.CanGoBack)
                {
                    App.Navigation.GoBack();
                }

                return;
            }

            StartSession(parameter);
        }

        /// <summary>
        /// Builds a ViewModel for one queue item. Called for the initial item,
        /// for each up-next advance, and for a replay that needs a fresh
        /// negotiation; the page itself (and its back-stack entry) stays put.
        /// </summary>
        private void StartSession(PlayerNavigationParameter parameter)
        {
            TearDownSession();
            _parameter = parameter;
            _lastEndPhase = EndOfPlaybackPhase.Playing;
            _renderedSuggestions = null;

            _viewModel = new PlayerViewModel(
                App.Environment,
                parameter.MediaFileId,
                parameter.ResumePositionMs,
                parameter.Title,
                parameter.WorkId,
                parameter.UpNext.Count > 0 ? parameter.UpNext[0] : null,
                parameter.PreferLocal,
                parameter.RequireDirectPlay);

            PlayerElement.SetMediaPlayer(_viewModel.Player);
            Window.Current.VisibilityChanged += Window_VisibilityChanged;
            _viewModel.PropertyChanged += ViewModel_PropertyChanged;
            _viewModel.NextRequested += ViewModel_NextRequested;
            _viewModel.PreviousRequested += ViewModel_PreviousRequested;
            _viewModel.ExitRequested += ViewModel_ExitRequested;
            _viewModel.RestartRequested += ViewModel_RestartRequested;
            Render();
            _chromeTicker.Start();
            ShowChrome();
            VideoSurface.Focus(FocusState.Programmatic);
        }

        private void TearDownSession()
        {
            _chromeTicker.Stop();
            _chromeHide.Stop();
            if (_viewModel is null)
            {
                return;
            }

            Window.Current.VisibilityChanged -= Window_VisibilityChanged;
            ReleaseKeepAwake();
            _viewModel.PropertyChanged -= ViewModel_PropertyChanged;
            _viewModel.NextRequested -= ViewModel_NextRequested;
            _viewModel.PreviousRequested -= ViewModel_PreviousRequested;
            _viewModel.ExitRequested -= ViewModel_ExitRequested;
            _viewModel.RestartRequested -= ViewModel_RestartRequested;

            // Pause before tearing anything else down -- the same
            // "pause before navigating away" judgment call this task
            // asked for, mirroring App.xaml.cs's own remarks on Back
            // handling.
            _viewModel.PauseForNavigatingAway();

            PlayerElement.SetMediaPlayer(null);
            _viewModel.Dispose();
            _viewModel = null;
        }

        private void RunOnUi(Action action)
        {
            if (Dispatcher.HasThreadAccess)
            {
                action();
            }
            else
            {
                _ = Dispatcher.RunAsync(CoreDispatcherPriority.Normal, () => action());
            }
        }

        private void ViewModel_PreviousRequested(object sender, EventArgs e) => PlayPrevious();

        private void ViewModel_NextRequested(object sender, PlaybackQueueItem next) => RunOnUi(() =>
        {
            if (_parameter is null)
            {
                return;
            }

            var remaining = new List<PlaybackQueueItem>(_parameter.UpNext);
            if (remaining.Count > 0)
            {
                remaining.RemoveAt(0);
            }

            StartSession(new PlayerNavigationParameter(
                next.MediaFileId,
                title: next.Title,
                workId: next.WorkId ?? _parameter.WorkId,
                upNext: remaining,
                previous: new List<PlaybackQueueItem>(_parameter.Previous) { AsQueueItem(_parameter) }));
        });

        private void ViewModel_ExitRequested(object sender, EventArgs e) => RunOnUi(() =>
        {
            if (App.Navigation.CanGoBack)
            {
                App.Navigation.GoBack();
            }
        });

        private void ViewModel_RestartRequested(object sender, EventArgs e) => RunOnUi(() =>
        {
            if (_parameter is { } current)
            {
                StartSession(new PlayerNavigationParameter(
                    current.MediaFileId, title: current.Title, workId: current.WorkId, upNext: current.UpNext, previous: current.Previous));
            }
        });

        protected override void OnNavigatedFrom(NavigationEventArgs e)
        {
            TearDownSession();
            base.OnNavigatedFrom(e);
        }

        /// <summary>Whether one of the audio, subtitle, queue or info panels is open (read by the parity trace).</summary>
        internal bool PanelOpen => _openPanel != null;

        /// <summary>Whether the audio and subtitle menu is open (the web's quality, audio and subtitle menus; the queue and info panels are not counted).</summary>
        internal bool MenuOpen => ReferenceEquals(_openPanel, TracksPanel);

        internal string PlaybackMode => _viewModel?.PlaybackInfo?.Mode.ToString().ToLowerInvariant() ?? string.Empty;

        private void ViewModel_PropertyChanged(object sender, PropertyChangedEventArgs e) => RunOnUi(Render);

        /// <summary>
        /// Pushes the ViewModel's current state onto this page's named
        /// elements. See <c>LoginPage.xaml.cs</c>'s type-level remarks for
        /// why this is one unconditional method rather than a per-property
        /// handler.
        /// </summary>
        /// <summary>Parity capture: pause on the current frame and show the controls, so a screenshot matches the web's.</summary>
        internal async System.Threading.Tasks.Task<bool> PauseForTestAsync(double? seekSeconds = null)
        {
            _chromePinnedForTest = true;
            _viewModel?.Player.Pause();
            if (_viewModel != null && seekSeconds is { } at)
            {
                var offset = TimeSpan.FromMilliseconds(_viewModel.PlaybackInfo?.SourceOffsetMs ?? 0);
                var target = TimeSpan.FromSeconds(at) - offset;
                if (target < TimeSpan.Zero)
                {
                    target = TimeSpan.Zero;
                }

                var session = _viewModel.Player.PlaybackSession;
                var seekCompleted = new System.Threading.Tasks.TaskCompletionSource<bool>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
                Windows.Foundation.TypedEventHandler<Windows.Media.Playback.MediaPlaybackSession, object> seekHandler = (_, __) => seekCompleted.TrySetResult(true);
                session.SeekCompleted += seekHandler;
                var settled = false;
                try
                {
                    session.Position = target;
                    var timeout = System.Threading.Tasks.Task.Delay(TimeSpan.FromSeconds(8));
                    settled = await System.Threading.Tasks.Task.WhenAny(seekCompleted.Task, timeout) == seekCompleted.Task
                        && Math.Abs((session.Position - target).TotalSeconds) <= 0.25;
                }
                finally
                {
                    session.SeekCompleted -= seekHandler;
                }

                _viewModel.Player.Pause();
                ShowChrome();
                VideoSurface.Focus(FocusState.Programmatic);
                return settled;
            }

            _viewModel?.Player.Pause();
            ShowChrome();
            VideoSurface.Focus(FocusState.Programmatic);
            return true;
        }

        /// <summary>D-pad checks: play on, controls up and unpinned, focus on play/pause (the state the web checks start from).</summary>
        internal void ResumeForTest()
        {
            _chromePinnedForTest = true; // the checks must not race the 5 s auto-hide
            _viewModel?.Player.Play();
            ShowChrome();
            PlayPauseButton.Focus(FocusState.Programmatic); // the checks start on play/pause, as the web's
            UpdateChrome();
        }

        // The parity checks start on play/pause with the controls pinned, which is where the web reference rests (expected.web.json,
        // player-initial-focus: play-pause); the app never hands that focus to the video surface on its own.

        private DateTime _lastBack = DateTime.MinValue;

        /// <summary>Playback state and position for the parity trace: "error", "playing", "paused" or "loading".</summary>
        internal (string State, double Seconds) Probe()
        {
            if (_viewModel is null)
            {
                return ("loading", 0);
            }

            if (_viewModel.LoadState == PlayerLoadState.Failed)
            {
                return ("error", 0);
            }

            var session = _viewModel.Player.PlaybackSession;
            var state = session.PlaybackState switch
            {
                Windows.Media.Playback.MediaPlaybackState.Playing => "playing",
                Windows.Media.Playback.MediaPlaybackState.Paused => "paused",
                _ => "loading",
            };
            var offset = TimeSpan.FromMilliseconds(_viewModel.PlaybackInfo?.SourceOffsetMs ?? 0);
            return (state, (session.Position + offset).TotalSeconds);
        }

        private void Render()
        {
            if (_viewModel is null)
            {
                return;
            }

            var isLoading = _viewModel.LoadState == PlayerLoadState.Loading;
            var isFailed = _viewModel.LoadState == PlayerLoadState.Failed;

            LoadingPanel.Visibility = PlayerStagePolicy.SpinnerVisible(isLoading, isFailed) ? Visibility.Visible : Visibility.Collapsed;
            ErrorPanel.Visibility = isFailed ? Visibility.Visible : Visibility.Collapsed;
            PlayerElement.Visibility = PlayerStagePolicy.StageVisible(isFailed) ? Visibility.Visible : Visibility.Collapsed;
            SubtitlesButton.Visibility = AudioButton.Visibility = isLoading || isFailed ? Visibility.Collapsed : Visibility.Visible;

            ErrorText.Text = _viewModel.ErrorMessage ?? Lang.T("components.player.surface.errorGeneric");
            RetryButton.Visibility = _viewModel.CanRetry ? Visibility.Visible : Visibility.Collapsed;


            RenderTrackLists();
            RenderEndPanel(isLoading || isFailed);
        }

        /// <summary>
        /// Shows the end-of-playback panel for the state machine's phase and
        /// moves gamepad focus onto its primary action when it first appears.
        /// </summary>
        private void RenderEndPanel(bool hidden)
        {
            var machine = _viewModel!.EndOfPlayback;
            var phase = hidden ? EndOfPlaybackPhase.Playing : machine.Phase;
            var showing = phase != EndOfPlaybackPhase.Playing;

            EndPanel.Visibility = showing ? Visibility.Visible : Visibility.Collapsed;
            UpdateKeepAwake(phase);
            SubtitlesButton.Visibility = AudioButton.Visibility = showing || hidden ? Visibility.Collapsed : Visibility.Visible;
            TracksPanel.Visibility = showing ? Visibility.Collapsed : TracksPanel.Visibility;
            if (!showing)
            {
                _lastEndPhase = phase;
                return;
            }

            var next = machine.Next;
            var upNext = phase == EndOfPlaybackPhase.UpNext;
            EndHeadingText.Text = upNext
                ? Lang.T("components.player.endScreen.playingIn", "seconds", machine.SecondsRemaining.ToString())
                : (_viewModel.Title.Length > 0 ? $"{Lang.T("components.player.endScreen.finished")}: {_viewModel.Title}" : Lang.T("components.player.endScreen.finished"));
            EndDetailText.Text = next?.Title ?? string.Empty;
            AutomationProperties.SetName(
                EndPanel,
                upNext ? Lang.T("components.player.endScreen.upNextLabel", "title", next?.Title ?? string.Empty) : Lang.T("components.player.endScreen.finishedLabel", "title", _viewModel.Title));
            EndDetailText.Visibility = string.IsNullOrEmpty(next?.Title) ? Visibility.Collapsed : Visibility.Visible;

            PlayNextButton.Content = upNext ? Lang.T("components.player.endScreen.playNow") : Lang.T("components.player.endScreen.upNext");
            PlayNextButton.Visibility = next is null ? Visibility.Collapsed : Visibility.Visible;
            CancelCountdownButton.Visibility = upNext ? Visibility.Visible : Visibility.Collapsed;
            ReplayButton.Visibility = Visibility.Visible;

            RenderSuggestions();

            if (_lastEndPhase == EndOfPlaybackPhase.Playing)
            {
                (next is null ? ReplayButton : PlayNextButton).Focus(FocusState.Programmatic);
            }
            else if (_lastEndPhase == EndOfPlaybackPhase.UpNext && !upNext)
            {
                // Countdown cancelled: Cancel just disappeared, so keep focus on a live control.
                (next is null ? ReplayButton : PlayNextButton).Focus(FocusState.Programmatic);
            }

            _lastEndPhase = phase;
        }

        /// <summary>
        /// Keeps the screen awake while the end card or countdown shows, and
        /// lets it idle after 60 s on a plain ended card (spec section 10).
        /// </summary>
        private void UpdateKeepAwake(EndOfPlaybackPhase phase)
        {
            if (phase == EndOfPlaybackPhase.Playing)
            {
                ReleaseKeepAwake();
                return;
            }

            _displayRequest ??= new DisplayRequest();
            if (!_keepAwakeHeld)
            {
                _displayRequest.RequestActive();
                _keepAwakeHeld = true;
            }

            if (phase == EndOfPlaybackPhase.EndCard && _idleTimer is null)
            {
                _idleTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(60) };
                _idleTimer.Tick += (s, e) => ReleaseKeepAwake();
                _idleTimer.Start();
            }
        }

        private bool _keepAwakeHeld;

        private void ReleaseKeepAwake()
        {
            _idleTimer?.Stop();
            _idleTimer = null;
            if (_keepAwakeHeld)
            {
                _displayRequest?.RequestRelease();
                _keepAwakeHeld = false;
            }
        }

        private void Window_VisibilityChanged(object sender, VisibilityChangedEventArgs e)
        {
            _viewModel?.SetCountdownPaused(!e.Visible);
            if (!e.Visible && _viewModel is not null)
            {
                // Minimised or backgrounded: pause and save the position now.
                _ = _viewModel.PauseAndFlushProgressAsync();
            }
        }

        /// <summary>Pauses and awaits a progress save; called from the app's suspend handler.</summary>
        public Task FlushProgressAsync() => _viewModel?.PauseAndFlushProgressAsync() ?? Task.CompletedTask;

        private void RenderSuggestions()
        {
            var suggestions = _viewModel!.Suggestions;
            if (ReferenceEquals(suggestions, _renderedSuggestions))
            {
                return;
            }

            _renderedSuggestions = suggestions;
            SuggestionsList.Items.Clear();
            foreach (var work in suggestions)
            {
                var posterUrl = work.Image(ImageKind.Poster)?.Url;
                var posterUri = string.IsNullOrEmpty(posterUrl)
                    ? null
                    : App.Environment.ApiClient.ResolveUrl(posterUrl!);
                SuggestionsList.Items.Add(CatalogTileFactory.CreateTile(work, posterUri));
            }

            var any = suggestions.Count > 0;
            SuggestionsHeading.Visibility = any ? Visibility.Visible : Visibility.Collapsed;
            SuggestionsList.Visibility = any ? Visibility.Visible : Visibility.Collapsed;
        }

        private void PlayNextButton_Click(object sender, RoutedEventArgs e) => _viewModel?.PlayNextNow();

        private void CancelCountdownButton_Click(object sender, RoutedEventArgs e) => _viewModel?.CancelCountdown();

        private void ReplayButton_Click(object sender, RoutedEventArgs e) => _viewModel?.Replay();

        private void ExitButton_Click(object sender, RoutedEventArgs e) => _viewModel?.Exit();

        private void SuggestionsList_ItemClick(object sender, ItemClickEventArgs e)
        {
            if (e.ClickedItem is FrameworkElement { Tag: Guid workId })
            {
                App.Navigation.NavigateReplacingCurrent(typeof(WorkDetailPage), workId);
            }
        }

        /// <summary>
        /// Repopulates the audio/subtitle pickers from
        /// <c>PlayerViewModel.PlaybackInfo</c>. Runs on every Render() call
        /// (like the rest of this page) rather than only once, so a picker
        /// stays correct if playback info is ever reloaded (e.g. after
        /// <c>Retry()</c>).
        /// </summary>
        private void RenderTrackLists()
        {
            var info = _viewModel?.PlaybackInfo;

            AudioTrackList.Items.Clear();
            SubtitleTrackList.Items.Clear();

            if (info is null)
            {
                return;
            }

            foreach (var track in info.AudioTracks)
            {
                AudioTrackList.Items.Add(new ListBoxItem
                {
                    Content = TrackLabels.AudioTrackLabel(track),
                    Tag = track.Id,
                    IsSelected = track.Id == _viewModel!.SelectedAudioTrackId,
                });
            }

            SubtitleTrackList.Items.Add(new ListBoxItem
            {
                Content = Lang.T("components.player.controls.off"),
                Tag = null,
                IsSelected = _viewModel!.SelectedSubtitleTrackId is null,
            });

            foreach (var track in info.SubtitleTracks)
            {
                SubtitleTrackList.Items.Add(new ListBoxItem
                {
                    Content = track.Label ?? track.Language ?? track.Id,
                    Tag = track.Id,
                    IsSelected = track.Id == _viewModel.SelectedSubtitleTrackId,
                });
            }
        }

        private void RetryButton_Click(object sender, RoutedEventArgs e) => _viewModel?.Retry();

        private void BackButton_Click(object sender, RoutedEventArgs e)
        {
            if (App.Navigation.CanGoBack)
            {
                App.Navigation.GoBack();
            }
        }

        private Grid? _openPanel;
        private Button? _panelOpener;

        private void TogglePanel(Grid panel, Button opener)
        {
            var wasOpen = ReferenceEquals(_openPanel, panel);
            CloseAllPanels();
            if (!wasOpen)
            {
                panel.Visibility = Visibility.Visible;
                _openPanel = panel;
                _panelOpener = opener;
                if (ReferenceEquals(panel, TracksPanel))
                {
                    SubtitleTrackList.Focus(FocusState.Keyboard);
                }
            }
        }

        private void CloseAllPanels()
        {
            TracksPanel.Visibility = InfoPanel.Visibility = QueuePanel.Visibility = Visibility.Collapsed;
            _openPanel = null;
        }

        private void TracksButton_Click(object sender, RoutedEventArgs e) => TogglePanel(TracksPanel, (Button)sender);

        private void QueueButton_Click(object sender, RoutedEventArgs e)
        {
            var queue = _parameter?.UpNext;
            QueueText.Text = queue == null || queue.Count == 0 ? "Nothing is queued after this." : string.Join("\n", queue.Select(q => q.Title));
            TogglePanel(QueuePanel, (Button)sender);
        }

        private void InfoButton_Click(object sender, RoutedEventArgs e)
        {
            var info = _viewModel?.PlaybackInfo;
            InfoText.Text = info == null
                ? string.Empty
                : $"Delivery: {info.Mode}\nQuality: {QualityLabel()}\nContainer: {info.MimeType}\nDuration: {Clock(TimeSpan.FromMilliseconds(info.DurationMs))}";
            TogglePanel(InfoPanel, (Button)sender);
        }

        private static PlaybackQueueItem AsQueueItem(PlayerNavigationParameter p) => new PlaybackQueueItem(p.MediaFileId, p.Title, p.WorkId);

        /// <summary>Previous plays the item before this one in the session, as the web's playlist control does; the current item goes back up next.</summary>
        private void PrevButton_Click(object sender, RoutedEventArgs e) => PlayPrevious();

        private void PlayPrevious() => RunOnUi(() =>
        {
            if (_parameter is not { } current || current.Previous.Count == 0)
            {
                return;
            }

            var history = new List<PlaybackQueueItem>(current.Previous);
            var previous = history[history.Count - 1];
            history.RemoveAt(history.Count - 1);
            var queue = new List<PlaybackQueueItem>(current.UpNext);
            queue.Insert(0, AsQueueItem(current));
            StartSession(new PlayerNavigationParameter(
                previous.MediaFileId, title: previous.Title, workId: previous.WorkId ?? current.WorkId, upNext: queue, previous: history));
        });

        private void NextButton_Click(object sender, RoutedEventArgs e) => _viewModel?.PlayNextNow();

        /// <summary>"Original · 12.6 Mbps", the chosen quality as the web's chip reads.</summary>
        private string QualityLabel()
        {
            var info = _viewModel?.PlaybackInfo;
            var option = info?.QualityOptions.FirstOrDefault(o => o.Id == info.SelectedQualityId);
            var name = string.IsNullOrEmpty(option?.Label) ? (info?.SelectedQualityId == "original" ? Lang.T("components.player.controls.original") : info?.SelectedQualityId ?? string.Empty) : option!.Label!;
            return PlayerStagePolicy.FormatQualityLabel(name, option?.BitrateBps);
        }

        /// <summary>
        /// BACK closes the open track panel first (focus returns to the
        /// button that opened it); returns false when nothing is open so the
        /// caller exits playback.
        /// </summary>
        public bool TryHandleBack()
        {
            // One press can arrive twice (key and system back request): the second must not exit what the first only hid.
            if ((DateTime.UtcNow - _lastBack).TotalMilliseconds < 400)
            {
                return true;
            }

            _lastBack = DateTime.UtcNow;
            var panelOpen = _openPanel != null;
            if (PlayerStagePolicy.BackAction(panelOpen) != PlayerBackAction.ClosePanel)
            {
                // Then the controls overlay; only with everything hidden does BACK exit (owner rule).
                if (_chromeShown && EndPanel.Visibility != Visibility.Visible && ErrorPanel.Visibility != Visibility.Visible)
                {
                    HideChrome(force: true);
                    return true;
                }

                return false;
            }

            var opener = _panelOpener;
            CloseAllPanels();
            opener?.Focus(FocusState.Programmatic);
            return true;
        }

        private void AudioTrackList_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (AudioTrackList.SelectedItem is ListBoxItem { Tag: string trackId })
            {
                _viewModel?.SelectAudioTrack(trackId);
            }
        }

        private void SubtitleTrackList_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (SubtitleTrackList.SelectedItem is ListBoxItem item)
            {
                _viewModel?.SelectSubtitleTrack(item.Tag as string);
            }
        }
    }
}
