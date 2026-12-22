using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Playarr.Core.Auth;
using Playarr.Core.Models;
using Playarr.Core.Networking;
using Xunit;

namespace Playarr.Core.Tests
{
    public class AccessTokenCoordinatorTests
    {
        private sealed class InMemoryTokenStore : ITokenStore
        {
            private StoredAuthSession? _session;

            public InMemoryTokenStore(StoredAuthSession? initial = null) => _session = initial;

            public Task<StoredAuthSession?> GetSessionAsync(CancellationToken cancellationToken = default) =>
                Task.FromResult(_session);

            public Task StoreSessionAsync(StoredAuthSession session, CancellationToken cancellationToken = default)
            {
                _session = session;
                return Task.CompletedTask;
            }

            public Task ClearSessionAsync(CancellationToken cancellationToken = default)
            {
                _session = null;
                return Task.CompletedTask;
            }
        }

        private sealed class StubHandler : HttpMessageHandler
        {
            private readonly Func<HttpRequestMessage, HttpResponseMessage> _responder;

            public StubHandler(Func<HttpRequestMessage, HttpResponseMessage> responder) => _responder = responder;

            public List<string> Paths { get; } = new List<string>();
            public List<string> Bodies { get; } = new List<string>();

            protected override async Task<HttpResponseMessage> SendAsync(
                HttpRequestMessage request,
                CancellationToken cancellationToken)
            {
                Paths.Add(request.RequestUri!.AbsolutePath);
                Bodies.Add(request.Content is null
                    ? string.Empty
                    : await request.Content.ReadAsStringAsync().ConfigureAwait(false));
                return _responder(request);
            }
        }

        [Fact]
        public async Task DefinitiveRefreshRejectionClearsSessionAndNeverFallsBackToCredentialLessLogin()
        {
            var store = new InMemoryTokenStore(new StoredAuthSession(
                "expired-access",
                "revoked-refresh",
                "Bearer",
                DateTimeOffset.UtcNow.AddMinutes(-10)));
            var handler = new StubHandler(req =>
            {
                if (req.RequestUri!.AbsolutePath == "/api/v1/auth/refresh")
                {
                    return new HttpResponseMessage(HttpStatusCode.Unauthorized)
                    {
                        Content = new StringContent(
                            "{\"error\":\"unauthorized\",\"message\":\"revoked\"}",
                            Encoding.UTF8,
                            "application/json"),
                    };
                }

                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(
                        "{\"access_token\":\"admin\",\"refresh_token\":\"admin-r\",\"token_type\":\"Bearer\",\"expires_in\":900,\"user_id\":\"00000000-0000-0000-0000-000000000001\"}",
                        Encoding.UTF8,
                        "application/json"),
                };
            });

            var client = new PlayarrApiClient(
                new ApiClientConfiguration(new Uri("https://server.invalid"), Guid.NewGuid()),
                tokenStore: store,
                httpClient: new HttpClient(handler));

            var ex = await Assert.ThrowsAsync<ApiException>(() => client.ListProfilesAsync());
            Assert.Equal(HttpStatusCode.Unauthorized, ex.StatusCode);
            Assert.Equal(new[] { "/api/v1/auth/refresh" }, handler.Paths);
            Assert.DoesNotContain("/api/v1/auth/login", handler.Paths);
            Assert.Null(await store.GetSessionAsync());
        }

        [Fact]
        public async Task PinRequiredRefreshPreservesSessionAndUnlockEndpointPostsPin()
        {
            var initial = new StoredAuthSession(
                "expired-access",
                "pin-locked-refresh",
                "Bearer",
                DateTimeOffset.UtcNow.AddMinutes(-10));
            var store = new InMemoryTokenStore(initial);
            var handler = new StubHandler(req =>
            {
                if (req.RequestUri!.AbsolutePath == "/api/v1/auth/refresh")
                {
                    return new HttpResponseMessage(HttpStatusCode.Forbidden)
                    {
                        Content = new StringContent(
                            "{\"error\":\"pin_required\",\"message\":\"PIN required\"}",
                            Encoding.UTF8,
                            "application/json"),
                    };
                }

                if (req.RequestUri.AbsolutePath == "/api/v1/auth/unlock")
                {
                    return new HttpResponseMessage(HttpStatusCode.OK)
                    {
                        Content = new StringContent(
                            "{\"access_token\":\"unlocked-access\",\"refresh_token\":\"unlocked-refresh\",\"token_type\":\"Bearer\",\"expires_in\":900,\"user_id\":\"00000000-0000-0000-0000-000000000001\"}",
                            Encoding.UTF8,
                            "application/json"),
                    };
                }

                return new HttpResponseMessage(HttpStatusCode.NotFound);
            });

            var deviceId = Guid.Parse("11111111-2222-3333-4444-555555555555");
            var client = new PlayarrApiClient(
                new ApiClientConfiguration(new Uri("https://server.invalid"), deviceId),
                tokenStore: store,
                httpClient: new HttpClient(handler));

            var ex = await Assert.ThrowsAsync<ApiException>(() => client.ListProfilesAsync());
            Assert.True(ex.IsPinRequired);
            Assert.Equal(initial, await store.GetSessionAsync());

            var unlocked = await client.UnlockAsync(new UnlockRequest
            {
                DeviceId = deviceId,
                RefreshToken = "pin-locked-refresh",
                Pin = "4821",
            });
            Assert.Equal("unlocked-access", unlocked.AccessToken);
            Assert.Contains("/api/v1/auth/unlock", handler.Paths);
            Assert.Contains("\"pin\":\"4821\"", handler.Bodies[handler.Bodies.Count - 1]);
        }
    }
}
