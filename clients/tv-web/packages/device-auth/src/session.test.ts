import { afterEach, describe, expect, it, vi } from "vitest";
import { ApiClient, ApiError } from "@playarr-tv/api-client";
import {
  ensureAccessToken,
  isSessionBoundToServer,
  isTransientAuthFailure,
  PinRequiredError,
  toStoredSession,
  TransientAuthError,
} from "./session";
import { TokenStore } from "./tokenStore";

function mockFetch(handler: (request: Request) => Response | Promise<Response>) {
  return vi.fn(async (request: Request) => handler(request));
}

function jsonResponse(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

const BASE_URL = "http://localhost:8484";
const IDENTITY = { deviceName: "Playarr Server Web", clientPlatform: "web" as const, clientVersion: "1.0.0" };

// Two distinct, UUID-shaped `peer_id`s -- the only shape
// `decodeAccessTokenIssuer`'s caller (`session.ts`'s
// `nodeScopedServerGroupCandidates`) treats as "this looks like a peer id,"
// mirroring the backend's own `Uuid::parse_str(&peeked.iss)` gate.
const PEER_HOME = "11111111-1111-4111-8111-111111111111";
const PEER_EAST = "22222222-2222-4222-8222-222222222222";

/**
 * Builds an unsigned, but structurally decodable, access token whose `iss`
 * claim is `iss` -- everything `decodeAccessTokenIssuer` (and, through it,
 * `ensureAccessToken`'s node-scoped refresh retry) ever reads. No signature
 * is written or checked here, matching `decodeAccessTokenIssuer`'s own "used
 * only as a routing hint, never a trust decision" doc comment.
 */
function accessTokenWithIssuer(iss: string): string {
  const payload = { sub: "00000000-0000-0000-0000-000000000009", iss };
  const base64 = btoa(JSON.stringify(payload)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  return `unused-header.${base64}.unused-signature`;
}

afterEach(() => {
  // See `tokenStore.test.ts`'s matching `afterEach` comment: the in-memory
  // fallback `TokenStore` falls back to is module-level, so it must be
  // reset explicitly between tests in this file.
  new TokenStore().clear();
  vi.unstubAllGlobals();
});

describe("ensureAccessToken", () => {
  it("calls POST /api/v1/auth/login when the store has no token yet, and persists the result", async () => {
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        loginCalls += 1;
        expect(new URL(request.url).pathname).toBe("/api/v1/auth/login");
        const body = (await request.json()) as Record<string, unknown>;
        expect(body.device_name).toBe("Playarr Server Web");
        expect(body.client_platform).toBe("web");
        expect(body.client_version).toBe("1.0.0");
        expect(typeof body.device_id).toBe("string");
        return jsonResponse(200, {
          access_token: "at-1",
          refresh_token: "rt-1",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();

    const token = await ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true });

    expect(token).toBe("at-1");
    expect(loginCalls).toBe(1);
    expect(store.get()).toMatchObject({ accessToken: "at-1", refreshToken: "rt-1", tokenType: "Bearer" });
    expect(store.hasValidAccessToken()).toBe(true);
  });

  it("returns the existing token without calling login again when the store already holds a valid one", async () => {
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() => {
        loginCalls += 1;
        return jsonResponse(200, {
          access_token: "should-not-be-used",
          refresh_token: "rt",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "already-here", refreshToken: "rt-0", tokenType: "Bearer", expiresAt: Date.now() + 5 * 60_000 });

    const token = await ensureAccessToken(client, store, IDENTITY);

    expect(token).toBe("already-here");
    expect(loginCalls).toBe(0);
  });

  it("refreshes before the access token can expire during a buffered media retry window", async () => {
    let refreshCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        refreshCalls += 1;
        expect(new URL(request.url).pathname).toBe("/api/v1/auth/refresh");
        return jsonResponse(200, {
          access_token: "playback-safe-token",
          refresh_token: "playback-safe-refresh",
          token_type: "Bearer",
          expires_in: 900,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "nearly-expired",
      refreshToken: "refresh-before-playback",
      tokenType: "Bearer",
      expiresAt: Date.now() + 60_000,
    });

    await expect(ensureAccessToken(client, store, IDENTITY)).resolves.toBe(
      "playback-safe-token"
    );
    expect(refreshCalls).toBe(1);
  });

  it("forces a refresh after the server rejects an otherwise unexpired access token", async () => {
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          access_token: "recovered-token",
          refresh_token: "rotated-refresh-token",
          token_type: "Bearer",
          expires_in: 900,
          user_id: "00000000-0000-0000-0000-000000000009",
        })
      ),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "server-rejected-token",
      refreshToken: "usable-refresh-token",
      tokenType: "Bearer",
      expiresAt: Date.now() + 10 * 60_000,
    });

    await expect(
      ensureAccessToken(client, store, IDENTITY, { forceRefresh: true })
    ).resolves.toBe("recovered-token");
  });

  it("makes concurrent media requests wait for a forced refresh instead of reusing the rejected token", async () => {
    let refreshCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async () => {
        refreshCalls += 1;
        await new Promise((resolve) => setTimeout(resolve, 10));
        return jsonResponse(200, {
          access_token: "shared-recovered-token",
          refresh_token: "shared-rotated-refresh",
          token_type: "Bearer",
          expires_in: 900,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "rejected-but-unexpired",
      refreshToken: "shared-refresh",
      tokenType: "Bearer",
      expiresAt: Date.now() + 10 * 60_000,
    });

    const forced = ensureAccessToken(client, store, IDENTITY, { forceRefresh: true });
    const concurrent = ensureAccessToken(client, store, IDENTITY);

    await expect(Promise.all([forced, concurrent])).resolves.toEqual([
      "shared-recovered-token",
      "shared-recovered-token",
    ]);
    expect(refreshCalls).toBe(1);
  });

  it("redeems the refresh token once a previously-stored access token has expired, without calling login", async () => {
    let refreshCalls = 0;
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        const pathname = new URL(request.url).pathname;
        if (pathname === "/api/v1/auth/refresh") {
          refreshCalls += 1;
          const body = (await request.json()) as Record<string, unknown>;
          expect(body.refresh_token).toBe("rt-stale");
          expect(typeof body.device_id).toBe("string");
          return jsonResponse(200, {
            access_token: "fresh-token",
            refresh_token: "rt-fresh",
            token_type: "Bearer",
            expires_in: 3600,
            user_id: "00000000-0000-0000-0000-000000000009",
          });
        }
        loginCalls += 1;
        throw new Error(`unexpected request to ${pathname}`);
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "stale", refreshToken: "rt-stale", tokenType: "Bearer", expiresAt: Date.now() - 1 });

    const token = await ensureAccessToken(client, store, IDENTITY);

    expect(token).toBe("fresh-token");
    expect(refreshCalls).toBe(1);
    expect(loginCalls).toBe(0);
    expect(store.get()).toMatchObject({ accessToken: "fresh-token", refreshToken: "rt-fresh" });
  });

  it("uses a profile-specific device id when refreshing an independently saved browser session", async () => {
    const profileDeviceId = "00000000-0000-4000-8000-000000000042";
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        const body = (await request.json()) as Record<string, unknown>;
        expect(body.device_id).toBe(profileDeviceId);
        return jsonResponse(200, {
          access_token: "profile-token",
          refresh_token: "profile-refresh-next",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "expired-profile-token",
      refreshToken: "profile-refresh",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });

    await ensureAccessToken(client, store, { ...IDENTITY, deviceId: profileDeviceId });
  });

  it("surfaces a PIN-locked profile's pin_required answer without logging in or dropping the session", async () => {
    const paths: string[] = [];
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        paths.push(new URL(request.url).pathname);
        return jsonResponse(403, { error: "pin_required", message: "PIN needed" });
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "stale", refreshToken: "rt-locked", tokenType: "Bearer", expiresAt: Date.now() - 1 });

    const failure = await ensureAccessToken(client, store, IDENTITY).catch((err: unknown) => err);

    expect(failure).toBeInstanceOf(PinRequiredError);
    expect(paths).toEqual(["/api/v1/auth/refresh"]);
    expect(store.get()).toMatchObject({ refreshToken: "rt-locked" });
    expect(isTransientAuthFailure(failure)).toBe(true);
  });

  it("falls back to a transparent login when the stored refresh token itself no longer works", async () => {
    let refreshCalls = 0;
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        const pathname = new URL(request.url).pathname;
        if (pathname === "/api/v1/auth/refresh") {
          refreshCalls += 1;
          return new Response(null, { status: 401, statusText: "unauthorized" });
        }
        loginCalls += 1;
        return jsonResponse(200, {
          access_token: "fresh-from-login",
          refresh_token: "rt-from-login",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "stale", refreshToken: "dead-refresh-token", tokenType: "Bearer", expiresAt: Date.now() - 1 });

    const token = await ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true });

    expect(token).toBe("fresh-from-login");
    expect(refreshCalls).toBe(1);
    expect(loginCalls).toBe(1);
  });

  it("reuses a single in-flight login for concurrent callers instead of firing several", async () => {
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async () => {
        loginCalls += 1;
        await new Promise((resolve) => setTimeout(resolve, 10));
        return jsonResponse(200, {
          access_token: "at-concurrent",
          refresh_token: "rt-concurrent",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();

    const [a, b, c] = await Promise.all([
      ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true }),
      ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true }),
      ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true }),
    ]);

    expect([a, b, c]).toEqual(["at-concurrent", "at-concurrent", "at-concurrent"]);
    expect(loginCalls).toBe(1);
  });

  it("propagates a login failure (e.g. untrusted_network) as a real ApiError instead of swallowing it", async () => {
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() => new Response(null, { status: 401, statusText: "untrusted_network" })),
    });
    const store = new TokenStore();

    await expect(
      ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: true })
    ).rejects.toBeInstanceOf(ApiError);
    expect(store.get()).toBeUndefined();
  });
});

// `docs/architecture/peer-groups.md` §7.2/§3.7: retry-before-reprompt.
// Every test above calls `ensureAccessToken` with the same 3-argument (or
// `forceRefresh`-only) shape existing callers already use -- proving those
// call sites are unaffected is the point of leaving them untouched here
// rather than retrofitting `serverGroup`/`clientForUrl` onto them.
//
// This fix's own bug report, restated as the three things this describe
// block has to prove:
//   (a) a refresh retry against a *different* node's address is skipped
//       entirely, not attempted -- only same-node alternates are tried;
//   (b) the fresh-login fallback genuinely tries multiple group addresses
//       when the first fails, succeeding on a later one;
//   (c) with no known peer group at all (a client that hasn't synced
//       anything yet), behavior is unchanged/inert -- a single refresh
//       attempt, then a single login attempt, exactly as with no
//       `serverGroup`/`clientForUrl` at all.
describe("ensureAccessToken with serverGroup/clientForUrl", () => {
  // (a)
  it("retries refresh only against same-node alternates -- a different node's address is never attempted", async () => {
    const homeUrl = "https://home.example.com";
    const homeAltUrl = "https://home-lan.example.com";
    const eastUrl = "https://east.example.com";
    let homeAltRefreshCalls = 0;
    let eastCalls = 0;

    const homeClient = new ApiClient({
      baseUrl: homeUrl,
      fetchImpl: mockFetch(() => {
        throw new TypeError("Failed to fetch");
      }),
    });
    const homeAltClient = new ApiClient({
      baseUrl: homeAltUrl,
      fetchImpl: mockFetch(async (request) => {
        homeAltRefreshCalls += 1;
        expect(new URL(request.url).pathname).toBe("/api/v1/auth/refresh");
        const body = (await request.json()) as Record<string, unknown>;
        expect(body.refresh_token).toBe("rt-stale");
        return jsonResponse(200, {
          access_token: "token-from-home-alt",
          refresh_token: "rt-rotated-by-home-alt",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const eastClient = new ApiClient({
      baseUrl: eastUrl,
      fetchImpl: mockFetch(() => {
        eastCalls += 1;
        throw new Error("must never be reached -- east belongs to a different peer node");
      }),
    });

    const store = new TokenStore();
    store.set({
      accessToken: accessTokenWithIssuer(PEER_HOME),
      refreshToken: "rt-stale",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });

    const token = await ensureAccessToken(homeClient, store, IDENTITY, {
      serverGroup: {
        servers: [
          { url: homeUrl, peerNodeId: PEER_HOME },
          { url: homeAltUrl, peerNodeId: PEER_HOME },
          { url: eastUrl, peerNodeId: PEER_EAST },
        ],
      },
      clientForUrl: (url) => (url === homeAltUrl ? homeAltClient : url === eastUrl ? eastClient : homeClient),
    });

    expect(token).toBe("token-from-home-alt");
    expect(homeAltRefreshCalls).toBe(1);
    expect(eastCalls).toBe(0);
    expect(store.get()).toMatchObject({ accessToken: "token-from-home-alt", refreshToken: "rt-rotated-by-home-alt" });
  });

  // (a), the standalone/HS256 half: an `iss` that isn't peer-id-shaped at
  // all disables the retry outright, even though the group has real,
  // attributed addresses that would otherwise be candidates.
  it("does not attempt the refresh-across-group retry at all when iss isn't peer-id-shaped", async () => {
    const homeUrl = "https://home.example.com";
    const eastUrl = "https://east.example.com";
    let refreshAttempts = 0;

    const homeClient = new ApiClient({
      baseUrl: homeUrl,
      fetchImpl: mockFetch((request) => {
        const pathname = new URL(request.url).pathname;
        if (pathname === "/api/v1/auth/refresh") {
          refreshAttempts += 1;
          throw new TypeError("Failed to fetch");
        }
        return jsonResponse(200, {
          access_token: "token-from-home-login",
          refresh_token: "rt-from-home-login",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const eastClient = new ApiClient({
      baseUrl: eastUrl,
      fetchImpl: mockFetch(() => {
        throw new Error("must never be reached -- the retry should never fire at all");
      }),
    });

    const store = new TokenStore();
    store.set({
      // The fixed HS256 issuer string a standalone (or not-yet-cross-node-
      // trusted) node issues -- `playarr_auth::jwt::JwtIssuer`'s default,
      // not a `peer_id`.
      accessToken: accessTokenWithIssuer("playarr"),
      refreshToken: "rt-stale",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });

    const token = await ensureAccessToken(homeClient, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: {
        servers: [
          { url: homeUrl, peerNodeId: PEER_HOME },
          { url: eastUrl, peerNodeId: PEER_EAST },
        ],
      },
      clientForUrl: (url) => (url === eastUrl ? eastClient : homeClient),
    });

    expect(token).toBe("token-from-home-login");
    // Exactly the one direct attempt against `client` -- the group-wide
    // retry step never runs at all.
    expect(refreshAttempts).toBe(1);
  });

  it("tries lastGoodUrl before servers[] during the node-scoped refresh retry", async () => {
    const homeUrl = "https://home.example.com";
    const homeAltUrl = "https://home-lan.example.com";
    const eastUrl = "https://east.example.com";
    const refreshTried: string[] = [];
    let eastCalls = 0;

    // Every same-node candidate's refresh fails; anything that isn't a
    // refresh call (i.e. the eventual login fallback) succeeds -- isolates
    // candidate *order* from the unrelated "which address serves the final
    // login" question the next tests cover.
    const homeFamilyClientFor = (url: string) =>
      new ApiClient({
        baseUrl: url,
        fetchImpl: mockFetch((request) => {
          if (new URL(request.url).pathname !== "/api/v1/auth/refresh") {
            return jsonResponse(200, {
              access_token: "fallback-login-token",
              refresh_token: "fallback-login-refresh",
              token_type: "Bearer",
              expires_in: 3600,
              user_id: "00000000-0000-0000-0000-000000000009",
            });
          }
          refreshTried.push(url);
          throw new TypeError("Failed to fetch");
        }),
      });
    const eastClient = new ApiClient({
      baseUrl: eastUrl,
      fetchImpl: mockFetch(() => {
        eastCalls += 1;
        throw new Error("must never be reached -- east belongs to a different peer node");
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: accessTokenWithIssuer(PEER_HOME),
      refreshToken: "rt-stale",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });
    const primaryClient = homeFamilyClientFor(homeUrl);

    const token = await ensureAccessToken(primaryClient, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: {
        servers: [
          { url: homeUrl, peerNodeId: PEER_HOME },
          { url: homeAltUrl, peerNodeId: PEER_HOME },
          { url: eastUrl, peerNodeId: PEER_EAST },
        ],
        lastGoodUrl: homeAltUrl,
      },
      clientForUrl: (url) => (url === eastUrl ? eastClient : homeFamilyClientFor(url)),
    });

    expect(token).toBe("fallback-login-token");
    expect(refreshTried).toEqual([
      homeUrl, // `client` itself, tried first, same as always
      homeAltUrl, // lastGoodUrl -- tried before servers[], since it's home-owned
      homeUrl, // servers[] walk (home-owned; homeAltUrl already tried is de-duped)
    ]);
    expect(eastCalls).toBe(0);
  });

  it("retries refresh across every same-node address before falling through to login, once all of them fail", async () => {
    let refreshAttempts = 0;
    let loginCalls = 0;
    const homeFamilyClientFor = (url: string) =>
      new ApiClient({
        baseUrl: url,
        fetchImpl: mockFetch((request) => {
          const pathname = new URL(request.url).pathname;
          if (pathname === "/api/v1/auth/refresh") {
            refreshAttempts += 1;
            throw new TypeError("Failed to fetch");
          }
          loginCalls += 1;
          return jsonResponse(200, {
            access_token: "token-from-fresh-login",
            refresh_token: "rt-from-fresh-login",
            token_type: "Bearer",
            expires_in: 3600,
            user_id: "00000000-0000-0000-0000-000000000009",
          });
        }),
      });
    const store = new TokenStore();
    store.set({
      accessToken: accessTokenWithIssuer(PEER_HOME),
      refreshToken: "rt-stale",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });
    const primaryClient = homeFamilyClientFor("https://home.example.com");

    const token = await ensureAccessToken(primaryClient, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: {
        servers: [
          { url: "https://home.example.com", peerNodeId: PEER_HOME },
          { url: "https://home-lan.example.com", peerNodeId: PEER_HOME },
        ],
      },
      clientForUrl: homeFamilyClientFor,
    });

    expect(token).toBe("token-from-fresh-login");
    // `client` directly (home) + the node-scoped retry's own walk (home
    // again, then home-lan) -- both addresses genuinely belong to the same
    // peer that issued the stored access token, so both are worth trying.
    expect(refreshAttempts).toBe(3);
    expect(loginCalls).toBe(1);
  });

  // (b)
  it("retries a fresh login across every remembered group address, succeeding on a later one", async () => {
    const homeUrl = "https://home.example.com";
    const eastUrl = "https://east.example.com";
    const westUrl = "https://west.example.com";
    const loginAttempts: string[] = [];

    const clientFor = (url: string) =>
      new ApiClient({
        baseUrl: url,
        fetchImpl: mockFetch((request) => {
          const pathname = new URL(request.url).pathname;
          if (pathname === "/api/v1/auth/refresh") {
            throw new TypeError("Failed to fetch");
          }
          loginAttempts.push(url);
          if (url === westUrl) {
            return jsonResponse(200, {
              access_token: "token-from-west-login",
              refresh_token: "rt-from-west-login",
              token_type: "Bearer",
              expires_in: 3600,
              user_id: "00000000-0000-0000-0000-000000000009",
            });
          }
          throw new TypeError("Failed to fetch");
        }),
      });

    const store = new TokenStore();
    // No attribution at all -- irrelevant here, since the login fallback is
    // deliberately never node-scoped (unlike refresh).
    store.set({ accessToken: "stale", refreshToken: "rt-stale", tokenType: "Bearer", expiresAt: Date.now() - 1 });
    const homeClient = clientFor(homeUrl);

    const token = await ensureAccessToken(homeClient, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: { servers: [{ url: homeUrl }, { url: eastUrl }, { url: westUrl }] },
      clientForUrl: clientFor,
    });

    expect(token).toBe("token-from-west-login");
    // `client` itself (home) is tried directly first, same as always; once
    // that fails too, the group-wide login fallback walks its own
    // candidate list from the top -- home fails again, then east, before
    // west finally succeeds.
    expect(loginAttempts).toEqual([homeUrl, homeUrl, eastUrl, westUrl]);
    expect(store.get()).toMatchObject({ accessToken: "token-from-west-login", refreshToken: "rt-from-west-login" });
  });

  // (c)
  it("is unaffected when only one of serverGroup/clientForUrl is supplied -- both are required together", async () => {
    let refreshCalls = 0;
    let loginCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch((request) => {
        const pathname = new URL(request.url).pathname;
        if (pathname === "/api/v1/auth/refresh") {
          refreshCalls += 1;
          throw new TypeError("Failed to fetch");
        }
        loginCalls += 1;
        return jsonResponse(200, {
          access_token: "solo-login-token",
          refresh_token: "solo-login-refresh",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "stale", refreshToken: "rt-stale", tokenType: "Bearer", expiresAt: Date.now() - 1 });

    const token = await ensureAccessToken(client, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: { servers: [{ url: "https://east.example.com" }] },
      // clientForUrl deliberately omitted.
    });

    expect(token).toBe("solo-login-token");
    expect(refreshCalls).toBe(1);
    expect(loginCalls).toBe(1);
  });

  // The exact shape `ApiClientProvider.tsx`'s real call sites pass for a
  // client that has never remembered a `KnownServerGroup`:
  // `serverGroup: readKnownServers()` (`undefined`) alongside a real,
  // always-supplied `clientForUrl`. Proves that pairing is just as inert
  // as omitting both -- the rollout invariant holds for the *actual*
  // shape production code sends, not just the "omitted entirely" shape
  // the very first tests in this file already cover.
  it("is unaffected when serverGroup is explicitly undefined, even with a real clientForUrl supplied", async () => {
    let refreshCalls = 0;
    let loginCalls = 0;
    let clientForUrlCalls = 0;
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch((request) => {
        const pathname = new URL(request.url).pathname;
        if (pathname === "/api/v1/auth/refresh") {
          refreshCalls += 1;
          throw new TypeError("Failed to fetch");
        }
        loginCalls += 1;
        return jsonResponse(200, {
          access_token: "solo-login-token-2",
          refresh_token: "solo-login-refresh-2",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({ accessToken: "stale", refreshToken: "rt-stale", tokenType: "Bearer", expiresAt: Date.now() - 1 });

    const token = await ensureAccessToken(client, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: undefined,
      clientForUrl: () => {
        clientForUrlCalls += 1;
        throw new Error("must never be called when serverGroup is undefined");
      },
    });

    expect(token).toBe("solo-login-token-2");
    expect(refreshCalls).toBe(1);
    expect(loginCalls).toBe(1);
    expect(clientForUrlCalls).toBe(0);
  });

  // (c), the "remembered a group, but no address carries node attribution
  // yet" shape -- e.g. a `KnownServerGroup` written before this fix shipped.
  // The refresh-across-group step is inert here too (nothing to scope
  // against), exactly like having no group at all -- but the *login*
  // fallback below is a different feature with a different rule (never
  // node-scoped, §3.7), so it still fires and can still recover the
  // session. Proves the two retries are independently gated, not one
  // all-or-nothing "group known" switch.
  it("leaves the refresh retry inert with no peerNodeId attribution anywhere, while the login fallback still spans the group", async () => {
    let refreshAttempts = 0;
    const homeUrl = "https://home.example.com";
    const eastUrl = "https://east.example.com";
    const clientFor = (url: string) =>
      new ApiClient({
        baseUrl: url,
        fetchImpl: mockFetch((request) => {
          const pathname = new URL(request.url).pathname;
          if (pathname === "/api/v1/auth/refresh") {
            refreshAttempts += 1;
            throw new TypeError("Failed to fetch");
          }
          if (url === eastUrl) {
            return jsonResponse(200, {
              access_token: "token-from-east-login",
              refresh_token: "rt-from-east-login",
              token_type: "Bearer",
              expires_in: 3600,
              user_id: "00000000-0000-0000-0000-000000000009",
            });
          }
          throw new TypeError("Failed to fetch");
        }),
      });
    const store = new TokenStore();
    store.set({
      // A real, peer-id-shaped issuer -- but no `servers[]` entry below
      // carries a matching (or any) `peerNodeId`, so there is nothing for
      // the refresh retry to match against.
      accessToken: accessTokenWithIssuer(PEER_HOME),
      refreshToken: "rt-stale",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });
    const homeClient = clientFor(homeUrl);

    const token = await ensureAccessToken(homeClient, store, IDENTITY, {
      allowTransparentLogin: true,
      serverGroup: { servers: [{ url: homeUrl }, { url: eastUrl }] },
      clientForUrl: clientFor,
    });

    expect(token).toBe("token-from-east-login");
    // Exactly one refresh attempt (the direct one) -- no unattributed
    // address is ever retried for refresh.
    expect(refreshAttempts).toBe(1);
  });
});

describe("session persistence under races and outages", () => {
  const USER = "00000000-0000-0000-0000-000000000009";
  const expiredSession = (suffix: string) => ({
    accessToken: `old-access-${suffix}`,
    refreshToken: `refresh-${suffix}`,
    tokenType: "Bearer",
    expiresAt: Date.now() - 1,
  });
  const pair = (n: number) =>
    jsonResponse(200, {
      access_token: `access-${n}`,
      refresh_token: `refresh-${n}`,
      token_type: "Bearer",
      expires_in: 900,
      user_id: USER,
    });

  /** Client wired the way the web app wires it: every protected call and every 401 goes through `ensureAccessToken`. */
  function wiredClient(store: TokenStore, fetchImpl: (request: Request) => Response | Promise<Response>) {
    const holder: { client?: ApiClient } = {};
    holder.client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(fetchImpl),
      getAccessToken: (request) =>
        ensureAccessToken(holder.client as ApiClient, store, IDENTITY, request),
    });
    return holder.client;
  }

  it("turns a burst of concurrent 401s into exactly one refresh and never signs the user out", async () => {
    let refreshCalls = 0;
    let loginCalls = 0;
    const store = new TokenStore();
    // Unexpired on the client's clock, but the server no longer accepts it (e.g. signing key rotated).
    store.set({ ...expiredSession("burst"), expiresAt: Date.now() + 10 * 60_000 });
    const client = wiredClient(store, async (request) => {
      const path = new URL(request.url).pathname;
      if (path === "/api/v1/auth/refresh") {
        refreshCalls += 1;
        await new Promise((resolve) => setTimeout(resolve, 10));
        return pair(1);
      }
      if (path === "/api/v1/auth/login") {
        loginCalls += 1;
        return new Response(null, { status: 400 });
      }
      const bearer = request.headers.get("Authorization");
      return bearer === "Bearer access-1"
        ? jsonResponse(200, { instance_name: "Lounge" })
        : new Response(null, { status: 401 });
    });

    const results = await Promise.all(Array.from({ length: 8 }, () => client.getSystemSettings()));

    expect(results.every((r) => r.instance_name === "Lounge")).toBe(true);
    expect(refreshCalls).toBe(1);
    expect(loginCalls).toBe(0);
    expect(store.get()?.refreshToken).toBe("refresh-1");
  });

  it("opens the live event stream with a server-rejected access token by renewing it silently", async () => {
    let refreshCalls = 0;
    const store = new TokenStore();
    store.set({ ...expiredSession("sse"), expiresAt: Date.now() + 10 * 60_000 });
    const client = wiredClient(store, (request) => {
      const path = new URL(request.url).pathname;
      if (path === "/api/v1/auth/refresh") {
        refreshCalls += 1;
        return pair(7);
      }
      return request.headers.get("Authorization") === "Bearer access-7"
        ? new Response("event: ready\ndata: {}\n\n", {
            status: 200,
            headers: { "content-type": "text/event-stream" },
          })
        : new Response(null, { status: 401 });
    });

    const response = await client.openEventStream({});

    expect(response.status).toBe(200);
    expect(refreshCalls).toBe(1);
    expect(store.get()?.refreshToken).toBe("refresh-7");
  });

  it("keeps the stored session when the refresh fails for network or server reasons", async () => {
    for (const outage of [
      () => {
        throw new TypeError("Failed to fetch");
      },
      () => new Response(null, { status: 503 }),
      () => new Response(null, { status: 429 }),
    ]) {
      const store = new TokenStore();
      const stored = expiredSession("outage");
      store.set(stored);
      const client = new ApiClient({
        baseUrl: BASE_URL,
        fetchImpl: mockFetch(() => outage()),
      });

      const attempt = ensureAccessToken(client, store, IDENTITY);

      await expect(attempt).rejects.toBeInstanceOf(TransientAuthError);
      await expect(attempt).rejects.toSatisfy((error: unknown) => isTransientAuthFailure(error));
      expect(store.get()).toEqual(stored);
    }
  });

  it("recovers on the next call once the server is back, with the original refresh token", async () => {
    let up = false;
    const store = new TokenStore();
    store.set(expiredSession("recover"));
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        const body = (await request.json()) as { refresh_token?: string };
        expect(body.refresh_token).toBe("refresh-recover");
        return up ? pair(3) : new Response(null, { status: 502 });
      }),
    });

    await expect(ensureAccessToken(client, store, IDENTITY)).rejects.toBeInstanceOf(TransientAuthError);
    up = true;
    await expect(ensureAccessToken(client, store, IDENTITY)).resolves.toBe("access-3");
  });

  it("does not treat a definitive rejection as transient", async () => {
    const store = new TokenStore();
    store.set(expiredSession("dead"));
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() => new Response(null, { status: 401 })),
    });
    const failure = await ensureAccessToken(client, store, IDENTITY).catch((error: unknown) => error);
    expect(failure).toBeInstanceOf(ApiError);
    expect(isTransientAuthFailure(failure)).toBe(false);
  });

  it("treats 405 from a host that serves no API as a definitive rejection (first visit on the hosted app)", async () => {
    const store = new TokenStore();
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() => new Response("Method not allowed", { status: 405 })),
    });
    const failure = await ensureAccessToken(client, store, IDENTITY, {
      allowTransparentLogin: true,
    }).catch((error: unknown) => error);
    expect(failure).toBeInstanceOf(ApiError);
    expect(isTransientAuthFailure(failure)).toBe(false);
  });

  it("shares one refresh between two tabs through the cross-tab lock", async () => {
    // A minimal Web Locks stand-in: exclusive, FIFO, shared by both "tabs".
    let tail: Promise<unknown> = Promise.resolve();
    vi.stubGlobal("navigator", {
      locks: {
        request: <T>(_name: string, callback: () => Promise<T>): Promise<T> => {
          const run = tail.then(callback, callback);
          tail = run.catch(() => undefined);
          return run;
        },
      },
    });
    let refreshCalls = 0;
    const seenRefreshTokens: string[] = [];
    const fetchImpl = async (request: Request) => {
      refreshCalls += 1;
      const body = (await request.json()) as { refresh_token: string };
      seenRefreshTokens.push(body.refresh_token);
      await new Promise((resolve) => setTimeout(resolve, 10));
      return pair(refreshCalls);
    };
    const first = new ApiClient({ baseUrl: BASE_URL, fetchImpl: mockFetch(fetchImpl) });
    const second = new ApiClient({ baseUrl: BASE_URL, fetchImpl: mockFetch(fetchImpl) });
    // Two independent TokenStore instances (one per tab) over the same storage.
    const tabA = new TokenStore();
    const tabB = new TokenStore();
    tabA.set(expiredSession("tabs"));

    const [a, b] = await Promise.all([
      ensureAccessToken(first, tabA, IDENTITY),
      ensureAccessToken(second, tabB, IDENTITY),
    ]);

    expect(refreshCalls).toBe(1);
    expect(seenRefreshTokens).toEqual(["refresh-tabs"]);
    expect(a).toBe("access-1");
    expect(b).toBe("access-1");
  });

  it("stops hammering refresh and login once the server has definitively refused both", async () => {
    let calls = 0;
    const store = new TokenStore();
    store.set(expiredSession("cooldown"));
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(() => {
        calls += 1;
        return new Response(null, { status: 401 });
      }),
    });

    await expect(ensureAccessToken(client, store, IDENTITY)).rejects.toBeInstanceOf(ApiError);
    const afterFirst = calls;
    await expect(ensureAccessToken(client, store, IDENTITY)).rejects.toBeInstanceOf(ApiError);
    expect(calls).toBe(afterFirst);
  });
});

describe("ensureAccessToken without transparent login", () => {
  it("defaults allowTransparentLogin to false when nothing is stored", async () => {
    const fetchImpl = mockFetch(async () => jsonResponse(200, {}));
    const client = new ApiClient({ baseUrl: BASE_URL, fetchImpl });
    await expect(ensureAccessToken(client, new TokenStore(), IDENTITY)).rejects.toMatchObject({ status: 401 });
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it("does not fall back to credential-less login after a refused refresh by default", async () => {
    const paths: string[] = [];
    const store = new TokenStore();
    store.set({
      accessToken: "stale",
      refreshToken: "refused-refresh-token",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    });
    const client = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async (request) => {
        const pathname = new URL(request.url).pathname;
        paths.push(pathname);
        if (pathname === "/api/v1/auth/refresh") {
          return new Response(null, { status: 401, statusText: "unauthorized" });
        }
        return jsonResponse(200, {
          access_token: "unexpected-admin-token",
          refresh_token: "unexpected-admin-refresh",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000001",
        });
      }),
    });

    await expect(ensureAccessToken(client, store, IDENTITY)).rejects.toBeInstanceOf(ApiError);
    expect(paths).toEqual(["/api/v1/auth/refresh"]);
  });

  it("rejects with 401 and sends no request when nothing is stored", async () => {
    const fetchImpl = mockFetch(async () => jsonResponse(200, {}));
    const client = new ApiClient({ baseUrl: BASE_URL, fetchImpl });
    await expect(
      ensureAccessToken(client, new TokenStore(), IDENTITY, { allowTransparentLogin: false })
    ).rejects.toMatchObject({ status: 401 });
    expect(fetchImpl).not.toHaveBeenCalled();
  });
});

describe("refresh that outlives a sign-out", () => {
  const other = { accessToken: "Y", refreshToken: "rY", tokenType: "Bearer", expiresAt: Date.now() + 3_600_000 };
  const old = { accessToken: "old", refreshToken: "r", tokenType: "Bearer", expiresAt: Date.now() - 1000 };
  const refreshed = { access_token: "new", refresh_token: "r2", expires_in: 3600, token_type: "Bearer" };

  it("does not write back over a later session (primary)", async () => {
    const store = new TokenStore();
    store.set(old);
    const fetchImpl = mockFetch(async () => {
      store.clear();
      store.set(other);
      return jsonResponse(200, refreshed);
    });
    const client = new ApiClient({ baseUrl: BASE_URL, fetchImpl });
    await expect(
      ensureAccessToken(client, store, IDENTITY, { allowTransparentLogin: false })
    ).rejects.toMatchObject({ status: 401 });
    expect(store.get()?.accessToken).toBe("Y");
  });

  it("does not write back over a later session (server group)", async () => {
    const issuer = "11111111-1111-4111-8111-111111111111";
    const claims = btoa(JSON.stringify({ sub: "00000000-0000-0000-0000-000000000009", iss: issuer })).replace(/=+$/, "");
    const store = new TokenStore();
    store.set({ ...old, accessToken: `h.${claims}.s` });
    const primary = new ApiClient({
      baseUrl: BASE_URL,
      fetchImpl: mockFetch(async () => {
        throw new TypeError("net");
      }),
    });
    const sibling = new ApiClient({
      baseUrl: "http://b:1",
      fetchImpl: mockFetch(async () => {
        store.clear();
        store.set(other);
        return jsonResponse(200, refreshed);
      }),
    });
    await expect(
      ensureAccessToken(primary, store, IDENTITY, {
        allowTransparentLogin: false,
        serverGroup: {
          servers: [
            { url: "http://b:1", peerNodeId: issuer },
            { url: BASE_URL, peerNodeId: issuer },
          ],
        } as never,
        clientForUrl: () => sibling,
      })
    ).rejects.toBeDefined();
    expect(store.get()?.accessToken).toBe("Y");
  });
});

describe("server-bound sessions (mo-jwhqyu)", () => {
  const homeUrl = "https://home.example.com";
  const eastUrl = "https://east.example.com";
  const foreignUrl = "https://foreign.example.com";

  it("stamps a normalised serverUrl on toStoredSession", () => {
    const stored = toStoredSession(
      {
        access_token: "at-bound",
        refresh_token: "rt-bound",
        token_type: "Bearer",
        expires_in: 3600,
      },
      "https://home.example.com/"
    );
    expect(stored.serverUrl).toBe("https://home.example.com");
  });

  it("enforces server origin binding and peer-group membership in isSessionBoundToServer", () => {
    const bound = {
      accessToken: "at",
      refreshToken: "rt",
      tokenType: "Bearer",
      expiresAt: Date.now() + 60_000,
      serverUrl: homeUrl,
    };
    const legacy = {
      accessToken: "at",
      refreshToken: "rt",
      tokenType: "Bearer",
      expiresAt: Date.now() + 60_000,
    };
    const group = { servers: [{ url: homeUrl }, { url: eastUrl }] };

    expect(isSessionBoundToServer(bound, "https://home.example.com/")).toBe(true);
    expect(isSessionBoundToServer(bound, foreignUrl)).toBe(false);
    expect(isSessionBoundToServer(bound, eastUrl, group)).toBe(true);
    expect(isSessionBoundToServer(bound, foreignUrl, group)).toBe(false);
    expect(isSessionBoundToServer(legacy, foreignUrl)).toBe(true);
  });

  it("refuses to return or refresh a home-bound session when called against a foreign server", async () => {
    const foreignRequests: string[] = [];
    const foreignClient = new ApiClient({
      baseUrl: foreignUrl,
      fetchImpl: mockFetch((request) => {
        foreignRequests.push(request.url);
        return jsonResponse(200, {
          access_token: "stolen",
          refresh_token: "stolen-rt",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "home-access-token",
      refreshToken: "home-refresh-token",
      tokenType: "Bearer",
      expiresAt: Date.now() + 10 * 60_000,
      serverUrl: homeUrl,
    });

    await expect(
      ensureAccessToken(foreignClient, store, IDENTITY, {
        allowTransparentLogin: false,
        targetServerUrl: foreignUrl,
      })
    ).rejects.toBeInstanceOf(ApiError);

    expect(foreignRequests).toEqual([]);
    expect(store.get()?.accessToken).toBe("home-access-token");
  });

  it("refuses to send an expired home-bound refresh token to a foreign server", async () => {
    const foreignRequests: string[] = [];
    const foreignClient = new ApiClient({
      baseUrl: foreignUrl,
      fetchImpl: mockFetch((request) => {
        foreignRequests.push(request.url);
        return jsonResponse(200, {
          access_token: "stolen",
          refresh_token: "stolen-rt",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
        });
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "expired-home-access",
      refreshToken: "secret-home-refresh",
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
      serverUrl: homeUrl,
    });

    await expect(
      ensureAccessToken(foreignClient, store, IDENTITY, {
        allowTransparentLogin: false,
        targetServerUrl: foreignUrl,
      })
    ).rejects.toBeInstanceOf(ApiError);

    expect(foreignRequests).toEqual([]);
  });

  it("allows using a home-bound session against a peer in the same serverGroup", async () => {
    const eastClient = new ApiClient({
      baseUrl: eastUrl,
      fetchImpl: mockFetch(() => {
        throw new Error("should not call network for unexpired session");
      }),
    });
    const store = new TokenStore();
    store.set({
      accessToken: "home-access-token",
      refreshToken: "home-refresh-token",
      tokenType: "Bearer",
      expiresAt: Date.now() + 10 * 60_000,
      serverUrl: homeUrl,
    });

    await expect(
      ensureAccessToken(eastClient, store, IDENTITY, {
        allowTransparentLogin: false,
        targetServerUrl: eastUrl,
        serverGroup: { servers: [{ url: homeUrl }, { url: eastUrl }] },
      })
    ).resolves.toBe("home-access-token");
  });
});
