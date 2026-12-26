using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Playarr.Core.Auth;

namespace Playarr.Core.Events
{
    /// <summary>One dispatched server-sent-events frame.</summary>
    public sealed class SseFrame
    {
        public string? Id { get; }
        public string Event { get; }
        public string Data { get; }

        public SseFrame(string? id, string eventName, string data)
        {
            Id = id;
            Event = eventName;
            Data = data;
        }
    }

    /// <summary>
    /// Incremental parser for the <c>text/event-stream</c> wire format.
    /// Feed arbitrary chunks (lines or CR/LF pairs may split across chunks);
    /// comments and unknown fields are ignored, multi-line <c>data:</c> lines
    /// are joined with <c>\n</c>, and frames without data are not dispatched.
    /// </summary>
    public sealed class SseParser
    {
        private readonly StringBuilder _line = new StringBuilder();
        private readonly List<string> _dataLines = new List<string>();
        private bool _skipLeadingLf;
        private string _currentEvent = "message";
        private string? _currentId;

        public IList<SseFrame> Feed(string chunk)
        {
            var frames = new List<SseFrame>();
            if (string.IsNullOrEmpty(chunk))
            {
                return frames;
            }

            for (int i = 0; i < chunk.Length; i++)
            {
                char ch = chunk[i];
                if (_skipLeadingLf)
                {
                    _skipLeadingLf = false;
                    if (ch == '\n')
                    {
                        continue;
                    }
                }

                if (ch == '\n' || ch == '\r')
                {
                    if (ch == '\r')
                    {
                        _skipLeadingLf = true;
                    }

                    var frame = EndOfLine();
                    if (frame != null)
                    {
                        frames.Add(frame);
                    }
                }
                else
                {
                    _line.Append(ch);
                }
            }

            return frames;
        }

        public void Reset()
        {
            _line.Clear();
            _dataLines.Clear();
            _skipLeadingLf = false;
            _currentEvent = "message";
            _currentId = null;
        }

        private SseFrame? EndOfLine()
        {
            var text = _line.ToString();
            _line.Clear();

            if (text.Length == 0)
            {
                SseFrame? frame = null;
                if (_dataLines.Count > 0)
                {
                    var eventName = string.IsNullOrEmpty(_currentEvent) ? "message" : _currentEvent;
                    frame = new SseFrame(_currentId, eventName, string.Join("\n", _dataLines));
                }

                _currentEvent = "message";
                _currentId = null;
                _dataLines.Clear();
                return frame;
            }

            if (text[0] == ':')
            {
                return null;
            }

            int colon = text.IndexOf(':');
            string field = colon < 0 ? text : text.Substring(0, colon);
            string value = colon < 0 ? string.Empty : text.Substring(colon + 1);
            if (value.Length > 0 && value[0] == ' ')
            {
                value = value.Substring(1);
            }

            if (field == "event")
            {
                _currentEvent = value;
            }
            else if (field == "id")
            {
                if (value.IndexOf('\0') < 0)
                {
                    _currentId = value;
                }
            }
            else if (field == "data")
            {
                _dataLines.Add(value);
            }

            return null;
        }
    }

    public enum LiveConnectionState
    {
        Idle,
        Connecting,
        Connected,
        Reconnecting,
        Unsupported,
    }

    public enum LiveArea
    {
        Progress,
        Catalog,
        Calendar,
        Playlists,
        Watchlist,
        Downloads,
        Household,
        Account,
        ServerGroup,
        Admin,
    }

    public sealed class LiveInvalidation
    {
        public LiveArea Area { get; }
        public string? Key { get; }

        public LiveInvalidation(LiveArea area, string? key = null)
        {
            Area = area;
            Key = key;
        }
    }

    public abstract class LiveEvent
    {
        public long Seq { get; protected set; }
    }

    public sealed class LiveReadyEvent : LiveEvent
    {
        public long RetentionMs { get; }
        public long HeartbeatMs { get; }
        public long MaxAgeMs { get; }
        public long ServerTimeMs { get; }

        public LiveReadyEvent(long seq, long retentionMs, long heartbeatMs, long maxAgeMs, long serverTimeMs)
        {
            Seq = seq;
            RetentionMs = retentionMs;
            HeartbeatMs = heartbeatMs;
            MaxAgeMs = maxAgeMs;
            ServerTimeMs = serverTimeMs;
        }
    }

    public sealed class LiveChangeEvent : LiveEvent
    {
        public string Type { get; }
        public string Entity { get; }
        public string? Id { get; }
        public IList<string> Changed { get; }
        public long At { get; }

        public LiveChangeEvent(long seq, string type, string entity, string? id, IList<string> changed, long at)
        {
            Seq = seq;
            Type = type;
            Entity = entity;
            Id = id;
            Changed = changed;
            At = at;
        }
    }

    public sealed class LiveResyncEvent : LiveEvent
    {
        public string? Reason { get; }

        public LiveResyncEvent(long seq, string? reason)
        {
            Seq = seq;
            Reason = reason;
        }
    }

    public static class LiveEventDecoder
    {
        public const long DefaultRetentionMs = 10L * 60L * 1000L;
        public const long DefaultHeartbeatMs = 15_000L;

        private sealed class ReadyDto
        {
            [JsonProperty("seq")] public long Seq { get; set; }
            [JsonProperty("retention_ms")] public long? RetentionMs { get; set; }
            [JsonProperty("heartbeat_ms")] public long? HeartbeatMs { get; set; }
            [JsonProperty("max_age_ms")] public long? MaxAgeMs { get; set; }
            [JsonProperty("server_time_ms")] public long? ServerTimeMs { get; set; }
        }

        private sealed class ChangeDto
        {
            [JsonProperty("seq")] public long Seq { get; set; }
            [JsonProperty("type")] public string? Type { get; set; }
            [JsonProperty("entity")] public string? Entity { get; set; }
            [JsonProperty("id")] public string? Id { get; set; }
            [JsonProperty("changed")] public List<string>? Changed { get; set; }
            [JsonProperty("at")] public long At { get; set; }
        }

        private sealed class ResyncDto
        {
            [JsonProperty("reason")] public string? Reason { get; set; }
            [JsonProperty("seq")] public long Seq { get; set; }
        }

        public static LiveEvent? Decode(SseFrame frame)
        {
            if (frame == null || string.IsNullOrEmpty(frame.Data))
            {
                return null;
            }

            long? idSeq = null;
            if (!string.IsNullOrWhiteSpace(frame.Id) && long.TryParse(frame.Id!.Trim(), out var parsed))
            {
                idSeq = parsed;
            }

            try
            {
                if (frame.Event == "ready")
                {
                    var dto = JsonConvert.DeserializeObject<ReadyDto>(frame.Data);
                    if (dto == null) return null;
                    return new LiveReadyEvent(
                        idSeq ?? dto.Seq,
                        dto.RetentionMs ?? DefaultRetentionMs,
                        dto.HeartbeatMs ?? DefaultHeartbeatMs,
                        dto.MaxAgeMs ?? 300_000L,
                        dto.ServerTimeMs ?? 0L);
                }

                if (frame.Event == "change")
                {
                    var dto = JsonConvert.DeserializeObject<ChangeDto>(frame.Data);
                    if (dto == null || string.IsNullOrEmpty(dto.Type) || string.IsNullOrEmpty(dto.Entity))
                    {
                        return null;
                    }

                    return new LiveChangeEvent(
                        idSeq ?? dto.Seq,
                        dto.Type!,
                        dto.Entity!,
                        dto.Id,
                        dto.Changed ?? new List<string>(),
                        dto.At);
                }

                if (frame.Event == "resync")
                {
                    var dto = JsonConvert.DeserializeObject<ResyncDto>(frame.Data);
                    if (dto == null) return null;
                    return new LiveResyncEvent(idSeq ?? dto.Seq, dto.Reason);
                }
            }
            catch (JsonException)
            {
                return null;
            }

            return null;
        }
    }

    public static class LiveEventsMapper
    {
        public static IList<LiveInvalidation> MapChangeToInvalidations(LiveChangeEvent change)
        {
            var results = new List<LiveInvalidation>();
            if (change == null)
            {
                return results;
            }

            bool isBulk = change.Changed != null && change.Changed.Contains("bulk");
            bool isWildcard = change.Entity == "*" || string.IsNullOrEmpty(change.Id) || isBulk;
            string? key = isWildcard ? null : change.Id;

            switch (change.Type)
            {
                case "watch":
                    results.Add(new LiveInvalidation(LiveArea.Progress, key));
                    break;
                case "library":
                    results.Add(new LiveInvalidation(LiveArea.Catalog, key));
                    break;
                case "calendar":
                    results.Add(new LiveInvalidation(LiveArea.Calendar, key));
                    break;
                case "playlist":
                    results.Add(new LiveInvalidation(LiveArea.Playlists, key));
                    break;
                case "watchlist":
                    results.Add(new LiveInvalidation(LiveArea.Watchlist, key));
                    break;
                case "download":
                    results.Add(new LiveInvalidation(LiveArea.Downloads, key));
                    break;
                case "household":
                    results.Add(new LiveInvalidation(LiveArea.Household, key));
                    break;
                case "account":
                    if (change.Entity == "server_group")
                    {
                        results.Add(new LiveInvalidation(LiveArea.ServerGroup));
                    }
                    else
                    {
                        results.Add(new LiveInvalidation(LiveArea.Account));
                        results.Add(new LiveInvalidation(LiveArea.Household));
                        results.Add(new LiveInvalidation(LiveArea.Catalog));
                    }
                    break;
                case "admin":
                    results.Add(new LiveInvalidation(LiveArea.Admin, key));
                    break;
            }

            return results;
        }
    }

    public static class LiveBackoff
    {
        public const long MinMs = 1_000L;
        public const long MaxMs = 30_000L;
        public const long StableMs = 60_000L;
        public const long PhonePollIntervalMs = 30_000L;
        public const long TvPollIntervalMs = 60_000L;

        /// <summary>A stream silent for this many heartbeats is dead (Android's read timeout uses the same three).</summary>
        public const int MissedHeartbeats = 3;

        public static long DelayMs(int attempt, double random)
        {
            int exp = attempt - 1;
            if (exp < 0) exp = 0;
            if (exp > 20) exp = 20;
            long shifted = MinMs << exp;
            long baseMs = shifted < MaxMs ? shifted : MaxMs;
            double clamped = random < 0.0 ? 0.0 : (random > 1.0 ? 1.0 : random);
            return (long)(baseMs * (0.75 + 0.25 * clamped));
        }
    }

    public static class LiveEventsClassifier
    {
        public static bool IsEventStreamResponse(int statusCode, string? contentType)
        {
            if (statusCode != 200 || string.IsNullOrWhiteSpace(contentType))
            {
                return false;
            }

            int semi = contentType!.IndexOf(';');
            string mime = (semi < 0 ? contentType : contentType.Substring(0, semi)).Trim();
            return string.Equals(mime, "text/event-stream", StringComparison.OrdinalIgnoreCase);
        }

        public static bool IsTransientStatus(int statusCode)
        {
            return statusCode == 401
                || statusCode == 403
                || statusCode == 408
                || statusCode == 425
                || statusCode == 429
                || statusCode >= 500;
        }

        public static HttpRequestMessage BuildRequest(Uri baseUrl, string? accessToken, long? lastEventId)
        {
            var builder = new UriBuilder(baseUrl);
            var path = builder.Path ?? string.Empty;
            if (path.EndsWith("/", StringComparison.Ordinal))
            {
                path = path.Substring(0, path.Length - 1);
            }

            builder.Path = path + "/api/v1/events";
            var request = new HttpRequestMessage(HttpMethod.Get, builder.Uri);
            request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("text/event-stream"));
            request.Headers.CacheControl = new CacheControlHeaderValue { NoCache = true };

            if (!string.IsNullOrEmpty(accessToken))
            {
                request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
            }

            if (lastEventId.HasValue && lastEventId.Value > 0)
            {
                request.Headers.TryAddWithoutValidation("Last-Event-ID", lastEventId.Value.ToString());
            }

            return request;
        }
    }

    public sealed class LiveEventsStreamResponse : IDisposable
    {
        public int StatusCode { get; }
        public string? ContentType { get; }
        public Stream? Stream { get; }
        private readonly IDisposable? _owner;

        public LiveEventsStreamResponse(int statusCode, string? contentType, Stream? stream, IDisposable? owner = null)
        {
            StatusCode = statusCode;
            ContentType = contentType;
            Stream = stream;
            _owner = owner;
        }

        public void Dispose()
        {
            Stream?.Dispose();
            _owner?.Dispose();
        }
    }

    public interface ILiveEventsTransport
    {
        Task<LiveEventsStreamResponse> OpenAsync(long? lastEventId, CancellationToken cancellationToken);
    }

    /// <summary>Production <see cref="HttpClient"/> SSE transport backed by <see cref="ITokenStore"/>.</summary>
    public sealed class HttpLiveEventsTransport : ILiveEventsTransport
    {
        private static readonly HttpClient SharedClient = new HttpClient
        {
            Timeout = TimeSpan.FromMinutes(6),
        };

        private readonly Uri _baseUrl;
        private readonly ITokenStore _tokenStore;

        public HttpLiveEventsTransport(Uri baseUrl, ITokenStore tokenStore)
        {
            _baseUrl = baseUrl;
            _tokenStore = tokenStore;
        }

        public async Task<LiveEventsStreamResponse> OpenAsync(long? lastEventId, CancellationToken cancellationToken)
        {
            var session = await _tokenStore.GetSessionAsync(cancellationToken).ConfigureAwait(false);
            var token = session?.AccessToken.ExposeSecret();
            var request = LiveEventsClassifier.BuildRequest(_baseUrl, token, lastEventId);
            var response = await SharedClient
                .SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken)
                .ConfigureAwait(false);

            var statusCode = (int)response.StatusCode;
            var contentType = response.Content?.Headers?.ContentType?.ToString();
            if (!LiveEventsClassifier.IsEventStreamResponse(statusCode, contentType) || response.Content == null)
            {
                response.Dispose();
                return new LiveEventsStreamResponse(statusCode, contentType, null);
            }

            var stream = await response.Content.ReadAsStreamAsync().ConfigureAwait(false);
            return new LiveEventsStreamResponse(statusCode, contentType, stream, response);
        }
    }

    /// <summary>
    /// Foreground/sign-in-scoped subscription coordinator for <c>GET /api/v1/events</c>.
    /// Emits area invalidations and runs TV fallback polling (60 s default on Xbox) when
    /// the stream is down or unsupported.
    /// </summary>
    public sealed class LiveEventsCoordinator : IDisposable
    {
        private ILiveEventsTransport _transport;
        private readonly long _pollIntervalMs;
        private readonly Func<long> _clockMs;
        private readonly Func<double> _random;
        private readonly Func<long, CancellationToken, Task> _delayMs;
        private readonly Func<long, CancellationToken, Task> _idleDelayMs;
        private readonly object _gate = new object();

        private bool _active;
        private long _retentionMs = LiveEventDecoder.DefaultRetentionMs;
        private long? _hiddenAtMs;
        private CancellationTokenSource? _cts;
        private CancellationTokenSource? _pollCts;

        public LiveConnectionState State { get; private set; } = LiveConnectionState.Idle;
        public long? LastEventId { get; private set; }

        public event Action<LiveConnectionState>? StateChanged;
        public event Action<IList<LiveInvalidation>>? Invalidated;
        public event Action? ResyncRequested;

        public LiveEventsCoordinator(
            ILiveEventsTransport transport,
            long pollIntervalMs = LiveBackoff.TvPollIntervalMs,
            Func<long>? clockMs = null,
            Func<double>? random = null,
            Func<long, CancellationToken, Task>? delayMs = null,
            Func<long, CancellationToken, Task>? idleDelayMs = null)
        {
            _transport = transport;
            _pollIntervalMs = pollIntervalMs;
            _clockMs = clockMs ?? (() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());
            var rng = new Random();
            _random = random ?? (() => rng.NextDouble());
            Func<long, CancellationToken, Task> realDelay = (ms, ct) => Task.Delay(TimeSpan.FromMilliseconds(Math.Max(ms, 0)), ct);
            _delayMs = delayMs ?? realDelay;
            _idleDelayMs = idleDelayMs ?? realDelay;
        }

        public void UpdateTransport(ILiveEventsTransport transport, bool resetCursor = true)
        {
            bool shouldStart;
            lock (_gate)
            {
                _transport = transport;
                if (resetCursor)
                {
                    LastEventId = null;
                    _retentionMs = LiveEventDecoder.DefaultRetentionMs;
                    _hiddenAtMs = null;
                }
                StopLoopsLocked();
                shouldStart = _active;
            }

            if (shouldStart)
            {
                StartLoop();
            }
            else
            {
                SetState(LiveConnectionState.Idle);
            }
        }

        public void SetActive(bool next)
        {
            bool emitResync = false;
            bool shouldStart = false;
            lock (_gate)
            {
                if (_active == next)
                {
                    return;
                }

                _active = next;
                if (!next)
                {
                    StopLoopsLocked();
                    _hiddenAtMs = _clockMs();
                }
                else
                {
                    if (_hiddenAtMs.HasValue && _clockMs() - _hiddenAtMs.Value > _retentionMs)
                    {
                        LastEventId = null;
                        emitResync = true;
                    }

                    _hiddenAtMs = null;
                    shouldStart = true;
                }
            }

            if (!next)
            {
                SetState(LiveConnectionState.Idle);
                return;
            }

            if (emitResync)
            {
                ResyncRequested?.Invoke();
            }

            if (shouldStart)
            {
                StartLoop();
            }
        }

        public void Reset()
        {
            bool shouldStart;
            lock (_gate)
            {
                StopLoopsLocked();
                LastEventId = null;
                _retentionMs = LiveEventDecoder.DefaultRetentionMs;
                _hiddenAtMs = null;
                shouldStart = _active;
            }

            if (shouldStart)
            {
                StartLoop();
            }
            else
            {
                SetState(LiveConnectionState.Idle);
            }
        }

        public void Stop()
        {
            lock (_gate)
            {
                _active = false;
                StopLoopsLocked();
            }

            SetState(LiveConnectionState.Idle);
        }

        public void Dispose()
        {
            Stop();
        }

        private void StopLoopsLocked()
        {
            _cts?.Cancel();
            _cts?.Dispose();
            _cts = null;

            _pollCts?.Cancel();
            _pollCts?.Dispose();
            _pollCts = null;
        }

        private void SetState(LiveConnectionState next)
        {
            if (State == next)
            {
                return;
            }

            State = next;
            SyncPolling();
            StateChanged?.Invoke(next);
        }

        private void SyncPolling()
        {
            CancellationTokenSource? newPoll = null;
            lock (_gate)
            {
                bool shouldPoll = _active && State != LiveConnectionState.Connected;
                if (shouldPoll && _pollCts == null)
                {
                    newPoll = new CancellationTokenSource();
                    _pollCts = newPoll;
                }
                else if (!shouldPoll && _pollCts != null)
                {
                    _pollCts.Cancel();
                    _pollCts.Dispose();
                    _pollCts = null;
                }
            }

            if (newPoll != null)
            {
                var token = newPoll.Token;
                _ = Task.Run(async () =>
                {
                    while (!token.IsCancellationRequested)
                    {
                        try
                        {
                            await _delayMs(_pollIntervalMs, token).ConfigureAwait(false);
                        }
                        catch (OperationCanceledException)
                        {
                            return;
                        }

                        if (token.IsCancellationRequested || !_active || State == LiveConnectionState.Connected)
                        {
                            return;
                        }

                        ResyncRequested?.Invoke();
                    }
                }, token);
            }
        }

        private void StartLoop()
        {
            CancellationTokenSource cts;
            ILiveEventsTransport transport;
            lock (_gate)
            {
                StopLoopsLocked();
                cts = new CancellationTokenSource();
                _cts = cts;
                transport = _transport;
            }

            var token = cts.Token;
            _ = Task.Run(() => RunLoopAsync(transport, token), token);
        }

        private async Task RunLoopAsync(ILiveEventsTransport transport, CancellationToken ct)
        {
            int attempt = 0;
            bool needsResyncOnReconnect = false;

            while (!ct.IsCancellationRequested && _active)
            {
                SetState(LiveConnectionState.Connecting);
                LiveEventsStreamResponse? response = null;
                try
                {
                    response = await transport.OpenAsync(LastEventId, ct).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    return;
                }
                catch (Exception)
                {
                    attempt++;
                    needsResyncOnReconnect = true;
                    SetState(LiveConnectionState.Reconnecting);
                    if (!await SafeDelayAsync(LiveBackoff.DelayMs(attempt, _random()), ct).ConfigureAwait(false))
                    {
                        return;
                    }
                    continue;
                }

                using (response)
                {
                    if (ct.IsCancellationRequested || !_active)
                    {
                        return;
                    }

                    if (!LiveEventsClassifier.IsEventStreamResponse(response.StatusCode, response.ContentType) || response.Stream == null)
                    {
                        if (LiveEventsClassifier.IsTransientStatus(response.StatusCode))
                        {
                            attempt++;
                            needsResyncOnReconnect = true;
                            SetState(LiveConnectionState.Reconnecting);
                            if (!await SafeDelayAsync(LiveBackoff.DelayMs(attempt, _random()), ct).ConfigureAwait(false))
                            {
                                return;
                            }
                            continue;
                        }

                        SetState(LiveConnectionState.Unsupported);
                        return;
                    }

                    long startedAt = _clockMs();
                    bool failed = false;
                    long heartbeatMs = LiveEventDecoder.DefaultHeartbeatMs;
                    var parser = new SseParser();
                    var buffer = new byte[4096];
                    SetState(LiveConnectionState.Connected);

                    try
                    {
                        using (var reader = new StreamReader(response.Stream, Encoding.UTF8, false, 4096, true))
                        {
                            var charBuf = new char[4096];
                            while (!ct.IsCancellationRequested && _active)
                            {
                                int read = await ReadOrIdleAsync(
                                    reader.ReadAsync(charBuf, 0, charBuf.Length),
                                    heartbeatMs * LiveBackoff.MissedHeartbeats,
                                    ct).ConfigureAwait(false);
                                if (read <= 0)
                                {
                                    break;
                                }

                                var frames = parser.Feed(new string(charBuf, 0, read));
                                foreach (var frame in frames)
                                {
                                    var decoded = LiveEventDecoder.Decode(frame);
                                    if (decoded == null)
                                    {
                                        continue;
                                    }

                                    if (!LastEventId.HasValue || decoded.Seq > LastEventId.Value)
                                    {
                                        LastEventId = decoded.Seq;
                                    }

                                    if (decoded is LiveReadyEvent ready)
                                    {
                                        if (ready.RetentionMs > 0)
                                        {
                                            _retentionMs = ready.RetentionMs;
                                        }

                                        if (ready.HeartbeatMs > 0)
                                        {
                                            heartbeatMs = ready.HeartbeatMs;
                                        }

                                        if (needsResyncOnReconnect)
                                        {
                                            needsResyncOnReconnect = false;
                                            ResyncRequested?.Invoke();
                                        }
                                    }
                                    else if (decoded is LiveChangeEvent change)
                                    {
                                        var mapped = LiveEventsMapper.MapChangeToInvalidations(change);
                                        if (mapped.Count > 0)
                                        {
                                            Invalidated?.Invoke(mapped);
                                        }
                                    }
                                    else if (decoded is LiveResyncEvent)
                                    {
                                        ResyncRequested?.Invoke();
                                    }
                                }
                            }
                        }
                    }
                    catch (OperationCanceledException)
                    {
                        return;
                    }
                    catch (Exception)
                    {
                        failed = true;
                    }

                    if (ct.IsCancellationRequested || !_active)
                    {
                        return;
                    }

                    long upMs = _clockMs() - startedAt;
                    if (upMs >= LiveBackoff.StableMs)
                    {
                        attempt = 0;
                    }

                    if (!failed && upMs >= LiveBackoff.StableMs)
                    {
                        continue;
                    }

                    attempt++;
                    needsResyncOnReconnect = true;
                    SetState(LiveConnectionState.Reconnecting);
                    if (!await SafeDelayAsync(LiveBackoff.DelayMs(attempt, _random()), ct).ConfigureAwait(false))
                    {
                        return;
                    }
                }
            }
        }

        /// <summary>
        /// Waits for a stream read, which takes no token itself. Throws when <paramref name="ct"/> is cancelled or no
        /// byte arrives for <paramref name="idleMs"/>; the caller then disposes the response, which ends the read.
        /// </summary>
        private async Task<int> ReadOrIdleAsync(Task<int> read, long idleMs, CancellationToken ct)
        {
            using (var idle = CancellationTokenSource.CreateLinkedTokenSource(ct))
            {
                await Task.WhenAny(read, _idleDelayMs(idleMs, idle.Token)).ConfigureAwait(false);
                idle.Cancel();
            }

            if (read.IsCompleted && !ct.IsCancellationRequested)
            {
                return await read.ConfigureAwait(false);
            }

            // The abandoned read fails once the response is disposed; observe that failure.
            _ = read.ContinueWith(
                task => { _ = task.Exception; },
                CancellationToken.None,
                TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously,
                TaskScheduler.Default);
            ct.ThrowIfCancellationRequested();
            throw new TimeoutException("the event stream sent no heartbeat");
        }

        private async Task<bool> SafeDelayAsync(long ms, CancellationToken ct)
        {
            try
            {
                await _delayMs(ms, ct).ConfigureAwait(false);
                return !ct.IsCancellationRequested;
            }
            catch (OperationCanceledException)
            {
                return false;
            }
        }
    }
}
