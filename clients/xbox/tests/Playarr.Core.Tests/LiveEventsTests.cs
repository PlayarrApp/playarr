using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Playarr.Core.Events;
using Xunit;

namespace Playarr.Core.Tests
{
    public sealed class LiveEventsTests
    {
        [Fact]
        public void SseParser_HandlesSplitChunksAndLineEndings()
        {
            var parser = new SseParser();
            Assert.Empty(parser.Feed("id: 4"));
            Assert.Empty(parser.Feed("2\r"));
            Assert.Empty(parser.Feed("\nevent: change\r\ndata: {\"seq\":42,\"type\":\"watch\","));
            var frames = parser.Feed("\"entity\":\"work\",\"id\":\"w-1\",\"changed\":[\"progress\"]}\r\r");
            Assert.Single(frames);
            Assert.Equal("42", frames[0].Id);
            Assert.Equal("change", frames[0].Event);
            Assert.Contains("\"work\"", frames[0].Data);
        }

        [Fact]
        public void SseParser_JoinsMultiLineDataAndIgnoresCommentsAndNulIds()
        {
            var parser = new SseParser();
            var frames = parser.Feed(": heartbeat\n\nid: bad\0id\nevent: notice\ndata: one\ndata: two\n\n");
            Assert.Single(frames);
            Assert.Null(frames[0].Id);
            Assert.Equal("notice", frames[0].Event);
            Assert.Equal("one\ntwo", frames[0].Data);
        }

        [Fact]
        public void Decoder_HandlesReadyChangeResyncAndUnknown()
        {
            var ready = LiveEventDecoder.Decode(new SseFrame(
                "12",
                "ready",
                "{\"seq\":10,\"retention_ms\":600000,\"heartbeat_ms\":15000,\"max_age_ms\":300000,\"server_time_ms\":999}")) as LiveReadyEvent;
            Assert.NotNull(ready);
            Assert.Equal(12, ready!.Seq);
            Assert.Equal(600_000, ready.RetentionMs);

            var change = LiveEventDecoder.Decode(new SseFrame(
                "13",
                "change",
                "{\"seq\":13,\"type\":\"library\",\"entity\":\"work\",\"id\":\"work-1\",\"changed\":[\"files\"],\"at\":500}")) as LiveChangeEvent;
            Assert.NotNull(change);
            Assert.Equal("library", change!.Type);
            Assert.Equal("work-1", change.Id);

            var resync = LiveEventDecoder.Decode(new SseFrame(
                "14",
                "resync",
                "{\"reason\":\"expired\",\"seq\":14}")) as LiveResyncEvent;
            Assert.NotNull(resync);
            Assert.Equal("expired", resync!.Reason);

            Assert.Null(LiveEventDecoder.Decode(new SseFrame("15", "future", "{}")));
            Assert.Null(LiveEventDecoder.Decode(new SseFrame("16", "change", "not-json")));
        }

        [Fact]
        public void Mapper_MapsScopedBulkAndAccountEvents()
        {
            var watch = LiveEventsMapper.MapChangeToInvalidations(
                new LiveChangeEvent(1, "watch", "work", "w-1", new[] { "progress" }, 0));
            Assert.Single(watch);
            Assert.Equal(LiveArea.Progress, watch[0].Area);
            Assert.Equal("w-1", watch[0].Key);

            var bulk = LiveEventsMapper.MapChangeToInvalidations(
                new LiveChangeEvent(2, "library", "*", null, new[] { "bulk" }, 0));
            Assert.Single(bulk);
            Assert.Equal(LiveArea.Catalog, bulk[0].Area);
            Assert.Null(bulk[0].Key);

            var group = LiveEventsMapper.MapChangeToInvalidations(
                new LiveChangeEvent(3, "account", "server_group", "self", new[] { "members" }, 0));
            Assert.Single(group);
            Assert.Equal(LiveArea.ServerGroup, group[0].Area);
            Assert.Null(group[0].Key);
        }

        [Fact]
        public void BackoffClassifierAndRequestBuilder_MatchContract()
        {
            Assert.Equal(750, LiveBackoff.DelayMs(1, 0.0));
            Assert.Equal(1_000, LiveBackoff.DelayMs(1, 1.0));
            Assert.Equal(2_000, LiveBackoff.DelayMs(2, 1.0));
            Assert.Equal(30_000, LiveBackoff.DelayMs(10, 1.0));

            Assert.True(LiveEventsClassifier.IsEventStreamResponse(200, "text/event-stream; charset=utf-8"));
            Assert.False(LiveEventsClassifier.IsEventStreamResponse(200, "text/html"));
            Assert.False(LiveEventsClassifier.IsEventStreamResponse(404, "text/event-stream"));
            Assert.True(LiveEventsClassifier.IsTransientStatus(401));
            Assert.True(LiveEventsClassifier.IsTransientStatus(503));
            Assert.False(LiveEventsClassifier.IsTransientStatus(404));

            var req = LiveEventsClassifier.BuildRequest(new Uri("https://example.com/"), "tok-test", 77);
            Assert.Equal("/api/v1/events", req.RequestUri!.AbsolutePath);
            Assert.Equal("Bearer", req.Headers.Authorization!.Scheme);
            Assert.Equal("tok-test", req.Headers.Authorization.Parameter);
            Assert.Contains("77", req.Headers.GetValues("Last-Event-ID"));
        }

        [Fact]
        public async Task Coordinator_DispatchesInvalidationsAndMarksUnsupported()
        {
            var payload =
                "id: 5\nevent: ready\ndata: {\"seq\":5,\"retention_ms\":600000}\n\n" +
                "id: 6\nevent: change\ndata: {\"seq\":6,\"type\":\"watchlist\",\"entity\":\"watchlist\",\"id\":\"title-1\",\"changed\":[\"added\"]}\n\n";

            var transport = new FakeLiveEventsTransport(new[]
            {
                new LiveEventsStreamResponse(200, "text/event-stream", new MemoryStream(Encoding.UTF8.GetBytes(payload))),
                new LiveEventsStreamResponse(200, "text/html", null),
            });

            var unsupported = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            var invalidations = new List<LiveInvalidation>();
            using var coordinator = new LiveEventsCoordinator(
                transport,
                pollIntervalMs: 60_000,
                clockMs: () => 1_000,
                random: () => 0.0,
                delayMs: (ms, ct) => Task.CompletedTask);

            coordinator.Invalidated += items => invalidations.AddRange(items);
            coordinator.StateChanged += state =>
            {
                if (state == LiveConnectionState.Unsupported)
                {
                    unsupported.TrySetResult(true);
                }
            };

            coordinator.SetActive(true);
            await Task.WhenAny(unsupported.Task, Task.Delay(TimeSpan.FromSeconds(5)));

            Assert.Equal(LiveConnectionState.Unsupported, coordinator.State);
            Assert.Equal(6, coordinator.LastEventId);
            Assert.Single(invalidations);
            Assert.Equal(LiveArea.Watchlist, invalidations[0].Area);
            Assert.Equal("title-1", invalidations[0].Key);
            Assert.Equal(new long?[] { null, 6 }, transport.OpenedCursors);
        }

        [Fact]
        public async Task Coordinator_ReconnectsWhenTheStreamMissesThreeHeartbeats()
        {
            var stream = new StallingStream("id: 5\nevent: ready\ndata: {\"seq\":5,\"heartbeat_ms\":20000}\n\n");
            var transport = new FakeLiveEventsTransport(new[]
            {
                new LiveEventsStreamResponse(200, "text/event-stream", stream),
                new LiveEventsStreamResponse(200, "text/html", null),
            });
            var idleLimits = new List<long>();
            var states = new List<LiveConnectionState>();
            var unsupported = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            using var coordinator = new LiveEventsCoordinator(
                transport,
                clockMs: () => 1_000,
                random: () => 0.0,
                delayMs: (ms, ct) => ms == LiveBackoff.TvPollIntervalMs ? Task.Delay(Timeout.Infinite, ct) : Task.CompletedTask,
                idleDelayMs: (ms, ct) =>
                {
                    idleLimits.Add(ms);
                    return Task.CompletedTask;
                });
            coordinator.StateChanged += state =>
            {
                states.Add(state);
                if (state == LiveConnectionState.Unsupported)
                {
                    unsupported.TrySetResult(true);
                }
            };

            coordinator.SetActive(true);
            await Task.WhenAny(unsupported.Task, Task.Delay(TimeSpan.FromSeconds(5)));

            // The default heartbeat applies until the server's ready event gives its own.
            Assert.Equal(new long[] { 45_000, 60_000 }, idleLimits);
            Assert.Equal(
                new[]
                {
                    LiveConnectionState.Connecting, LiveConnectionState.Connected, LiveConnectionState.Reconnecting,
                    LiveConnectionState.Connecting, LiveConnectionState.Unsupported,
                },
                states);
            Assert.True(stream.Disposed.IsCompleted);
            Assert.Equal(new long?[] { null, 5 }, transport.OpenedCursors);
        }

        [Fact]
        public async Task Coordinator_ClosesAStalledStreamWhenItStops()
        {
            var stream = new StallingStream(string.Empty);
            var transport = new FakeLiveEventsTransport(new[]
            {
                new LiveEventsStreamResponse(200, "text/event-stream", stream),
            });
            using var coordinator = new LiveEventsCoordinator(
                transport,
                delayMs: (ms, ct) => Task.Delay(Timeout.Infinite, ct),
                idleDelayMs: (ms, ct) => Task.Delay(Timeout.Infinite, ct));

            coordinator.SetActive(true);
            Assert.Same(stream.Stalled, await Task.WhenAny(stream.Stalled, Task.Delay(TimeSpan.FromSeconds(5))));
            coordinator.SetActive(false);

            Assert.Same(stream.Disposed, await Task.WhenAny(stream.Disposed, Task.Delay(TimeSpan.FromSeconds(5))));
            Assert.Equal(LiveConnectionState.Idle, coordinator.State);
            Assert.Single(transport.OpenedCursors);
        }

        /// <summary>Gives its text once, then never completes a read until it is disposed: a dead network path.</summary>
        private sealed class StallingStream : MemoryStream
        {
            private readonly TaskCompletionSource<int> _pending =
                new TaskCompletionSource<int>(TaskCreationOptions.RunContinuationsAsynchronously);
            private readonly TaskCompletionSource<bool> _stalled =
                new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            private readonly TaskCompletionSource<bool> _disposed =
                new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);

            public StallingStream(string text)
                : base(Encoding.UTF8.GetBytes(text))
            {
            }

            public Task Stalled => _stalled.Task;

            public Task Disposed => _disposed.Task;

            public override Task<int> ReadAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken)
            {
                if (Position < Length)
                {
                    return Task.FromResult(Read(buffer, offset, count));
                }

                _stalled.TrySetResult(true);
                return _pending.Task;
            }

            public override async ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default)
            {
                var bytes = new byte[buffer.Length];
                var read = await ReadAsync(bytes, 0, bytes.Length, cancellationToken);
                bytes.AsMemory(0, read).CopyTo(buffer);
                return read;
            }

            protected override void Dispose(bool disposing)
            {
                _pending.TrySetException(new ObjectDisposedException(nameof(StallingStream)));
                _disposed.TrySetResult(true);
                base.Dispose(disposing);
            }
        }

        private sealed class FakeLiveEventsTransport : ILiveEventsTransport
        {
            private readonly Queue<LiveEventsStreamResponse> _responses;
            public List<long?> OpenedCursors { get; } = new List<long?>();

            public FakeLiveEventsTransport(IEnumerable<LiveEventsStreamResponse> responses)
            {
                _responses = new Queue<LiveEventsStreamResponse>(responses);
            }

            public Task<LiveEventsStreamResponse> OpenAsync(long? lastEventId, CancellationToken cancellationToken)
            {
                OpenedCursors.Add(lastEventId);
                if (_responses.Count == 0)
                {
                    return Task.FromResult(new LiveEventsStreamResponse(404, "text/plain", null));
                }

                return Task.FromResult(_responses.Dequeue());
            }
        }
    }
}
