using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Playarr.Core.Models;
using Playarr.Core.Networking;
using Xunit;

namespace Playarr.Core.Tests
{
    public class LanguageFiltersTests
    {
        private sealed class MockHandler : HttpMessageHandler
        {
            private readonly Queue<string> _bodies;

            public MockHandler(params string[] bodies) => _bodies = new Queue<string>(bodies);

            public List<string> Requests { get; } = new List<string>();

            protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
            {
                Requests.Add(request.Method.Method + " " + request.RequestUri!.PathAndQuery);
                return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(_bodies.Dequeue()),
                });
            }
        }

        [Fact]
        public async Task CatalogLanguagesBuildsQueryAndDecodesFacets()
        {
            var handler = new MockHandler(
                "{\"audio\":[{\"code\":\"en\",\"name\":\"English\",\"count\":12},{\"code\":\"ja\",\"name\":\"Japanese\",\"count\":4}]," +
                "\"subtitle\":[{\"code\":\"en\",\"name\":\"English\",\"count\":15}]}");
            var client = new PlayarrApiClient(
                new ApiClientConfiguration(new Uri("https://server.invalid/"), Guid.Empty),
                httpClient: new HttpClient(handler));

            var facets = await client.GetCatalogLanguagesAsync(
                kind: WorkKind.Movie,
                availableOnly: true,
                audioLang: "en,ja",
                subtitleLang: "en");

            Assert.Equal(2, facets.Audio.Count);
            Assert.Equal("en", facets.Audio[0].Code);
            Assert.Equal("English", facets.Audio[0].Name);
            Assert.Equal(12, facets.Audio[0].Count);
            Assert.Equal("ja", facets.Audio[1].Code);
            Assert.Single(facets.Subtitle);
            Assert.Equal("en", facets.Subtitle[0].Code);
            Assert.Equal(15, facets.Subtitle[0].Count);

            Assert.Single(handler.Requests);
            var request = handler.Requests[0];
            Assert.StartsWith("GET /api/v1/catalog/languages?", request);
            Assert.Contains("available_only=true", request);
            Assert.Contains("kind=movie", request);
            Assert.Contains("audio_lang=en%2Cja", request);
            Assert.Contains("subtitle_lang=en", request);
        }

        [Fact]
        public async Task BrowseCatalogForwardsAudioAndSubtitleLanguageFilters()
        {
            var handler = new MockHandler("{\"items\":[],\"total\":0}");
            var client = new PlayarrApiClient(
                new ApiClientConfiguration(new Uri("https://server.invalid/"), Guid.Empty),
                httpClient: new HttpClient(handler));

            await client.BrowseCatalogAsync(
                kind: WorkKind.Series,
                availableOnly: true,
                audioLang: "ja",
                subtitleLang: "en,th");

            Assert.Single(handler.Requests);
            var request = handler.Requests[0];
            Assert.StartsWith("GET /api/v1/catalog?", request);
            Assert.Contains("audio_lang=ja", request);
            Assert.Contains("subtitle_lang=en%2Cth", request);
            Assert.Contains("available_only=true", request);
            Assert.Contains("kind=series", request);
        }
    }
}
