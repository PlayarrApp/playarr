import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { LoginResponse, RefreshResponse } from "@playarr-tv/api-client";
import { readKnownServers, rememberGroup, setStoredApiBaseUrl } from "@playarr-tv/domain";
import {
  clearSignedInDeviceState,
  createManagedApiClient,
  profileDisplayNameFor,
  readStoredProfileSessions,
  reconcileServerClients,
  signOutStoredProfiles,
  writeStoredProfileSessions,
  resolveInitialApiBaseUrl,
  sameStoredProfileSessions,
  selectRestorableProfileSession,
  upsertProfileSession,
  type ActiveProfileMarker,
  type SecondaryServerClientRecord,
  type StoredProfileSession,
} from "./ApiClientProvider";
import { TokenStore } from "@playarr-tv/device-auth";
import type { ConnectedServerClient } from "./joinedServers";

/** Matches `knownServers.test.ts`'s own `localStorage` stub convention. */
function createMemoryLocalStorage(): Storage {
  const store = new Map<string, string>();
  return {
    getItem: (key: string) => store.get(key) ?? null,
    setItem: (key: string, value: string) => {
      store.set(key, value);
    },
    removeItem: (key: string) => {
      store.delete(key);
    },
    clear: () => store.clear(),
    key: (index: number) => Array.from(store.keys())[index] ?? null,
    get length() {
      return store.size;
    },
  } as Storage;
}

function stubWindowLocation(href: string): void {
  const url = new URL(href);
  vi.stubGlobal("window", {
    location: {
      origin: url.origin,
      search: url.search,
      hostname: url.hostname,
    },
  });
}

function mockFetch(handler: (request: Request) => Response | Promise<Response>) {
  return vi.fn(async (request: Request) => handler(request));
}

function jsonResponse(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

const LOGIN_RESPONSE_BASE: Omit<LoginResponse, "peer_addresses"> = {
  access_token: "at-1",
  refresh_token: "rt-1",
  token_type: "Bearer",
  expires_in: 3600,
  user_id: "00000000-0000-0000-0000-000000000009",
};

beforeEach(() => {
  vi.stubGlobal("localStorage", createMemoryLocalStorage());
});

afterEach(() => {
  vi.unstubAllGlobals();
});

function savedProfile(
  profileKey: string,
  apiBaseUrl: string,
  userId: string
): StoredProfileSession {
  return {
    profileKey,
    apiBaseUrl,
    userId,
    name: userId,
    deviceId: `device-${userId}`,
    session: {
      accessToken: `access-${userId}`,
      refreshToken: `refresh-${userId}`,
      tokenType: "Bearer",
      expiresAt: Date.now() - 1,
    },
  };
}

describe("selectRestorableProfileSession", () => {
  it("restores the marked saved profile even when its access token has expired", () => {
    const first = savedProfile("first", "https://server.example", "u1");
    const second = savedProfile("second", "https://server.example", "u2");
    const marker: ActiveProfileMarker = {
      profileKey: second.profileKey,
      apiBaseUrl: second.apiBaseUrl,
      userId: second.userId,
    };

    expect(
      selectRestorableProfileSession([first, second], "https://server.example", marker)
    ).toEqual(second);
  });

  it("restores the sole matching legacy profile when no marker exists", () => {
    const profile = savedProfile("legacy", "https://server.example", "u1");

    expect(
      selectRestorableProfileSession([profile], "https://server.example")
    ).toEqual(profile);
  });

  it("does not guess between multiple profiles without an active marker", () => {
    const first = savedProfile("first", "https://server.example", "u1");
    const second = savedProfile("second", "https://server.example", "u2");

    expect(
      selectRestorableProfileSession([first, second], "https://server.example")
    ).toBeUndefined();
  });
});

// `docs/architecture/peer-groups.md`'s rollout invariant, restated in §7.3:
// for a client with no `KnownServerGroup` ever stored, every §7 change is a
// complete no-op -- the existing single-`apiBaseUrl` code path is exercised
// byte for byte, exactly as it is today.
describe("resolveInitialApiBaseUrl -- rollout invariant (no KnownServerGroup ever stored)", () => {
  it("falls back to this page's own origin when nothing is stored and no query param is present", () => {
    stubWindowLocation("https://media.example.com/login");
    expect(resolveInitialApiBaseUrl()).toBe("https://media.example.com");
  });

  it("prefers a legacy stored apiBaseUrl over same-origin, unchanged", () => {
    stubWindowLocation("https://media.example.com/login");
    setStoredApiBaseUrl("http://192.168.1.20:8484");
    expect(resolveInitialApiBaseUrl()).toBe("http://192.168.1.20:8484");
  });

  it("prefers a ?apiBaseUrl= query param over same-origin when nothing is stored, unchanged", () => {
    stubWindowLocation("https://media.example.com/login?apiBaseUrl=http%3A%2F%2F10.0.0.5%3A8484");
    expect(resolveInitialApiBaseUrl()).toBe("http://10.0.0.5:8484");
  });

  it("still prefers a legacy stored apiBaseUrl over a query param, unchanged priority order", () => {
    stubWindowLocation("https://media.example.com/login?apiBaseUrl=http%3A%2F%2F10.0.0.5%3A8484");
    setStoredApiBaseUrl("http://192.168.1.20:8484");
    expect(resolveInitialApiBaseUrl()).toBe("http://192.168.1.20:8484");
  });
});

describe("resolveInitialApiBaseUrl -- saved sign-in without a stored base address", () => {
  it("uses the saved profile's DNS-named server instead of this page's own origin", () => {
    stubWindowLocation("https://app.example.com/movies");
    vi.stubGlobal("window", { ...window, localStorage });
    const server = "https://v4-203-0-114-7.relay.playarr.app:8484";
    localStorage.setItem(
      "playarr.activeProfile.v1",
      JSON.stringify({ profileKey: "p", apiBaseUrl: server, userId: "u" })
    );
    expect(resolveInitialApiBaseUrl()).toBe(server);
  });

  it("still falls back to the page's origin with no saved sign-in", () => {
    stubWindowLocation("https://app.example.com/movies");
    vi.stubGlobal("window", { ...window, localStorage });
    expect(resolveInitialApiBaseUrl()).toBe("https://app.example.com");
  });
});

describe("resolveInitialApiBaseUrl -- group-aware (§7.3)", () => {
  it("prefers a remembered group's lastGoodUrl over a legacy stored apiBaseUrl", () => {
    stubWindowLocation("https://media.example.com/login");
    setStoredApiBaseUrl("http://192.168.1.20:8484");
    rememberGroup({
      servers: [{ url: "https://home.example.com" }, { url: "https://east.example.com" }],
      lastGoodUrl: "https://east.example.com",
    });
    expect(resolveInitialApiBaseUrl()).toBe("https://east.example.com");
  });

  it("falls back to servers[0] when a remembered group has no lastGoodUrl yet", () => {
    stubWindowLocation("https://media.example.com/login");
    rememberGroup({ servers: [{ url: "https://home.example.com" }, { url: "https://east.example.com" }] });
    expect(resolveInitialApiBaseUrl()).toBe("https://home.example.com");
  });

  it("falls back to the legacy chain when a remembered group exists but has zero servers", () => {
    stubWindowLocation("https://media.example.com/login");
    setStoredApiBaseUrl("http://192.168.1.20:8484");
    rememberGroup({ servers: [] });
    expect(resolveInitialApiBaseUrl()).toBe("http://192.168.1.20:8484");
  });
});

describe("sign-out forgets the remembered server group", () => {
  it("clears KnownServerGroup so the next start no longer prefers its lastGoodUrl", () => {
    stubWindowLocation("https://media.example.com/login");
    vi.stubGlobal("window", { ...window, localStorage });
    setStoredApiBaseUrl("http://192.168.1.20:8484");
    rememberGroup({
      servers: [{ url: "https://home.example.com" }, { url: "https://east.example.com" }],
      lastGoodUrl: "https://east.example.com",
    });
    expect(resolveInitialApiBaseUrl()).toBe("https://east.example.com");

    clearSignedInDeviceState();

    expect(readKnownServers()).toBeUndefined();
    expect(resolveInitialApiBaseUrl()).toBe("http://192.168.1.20:8484");
  });
});

// §7.1's self-healing. Every `ApiClient` this provider builds goes through
// `createManagedApiClient`; these tests exercise that factory directly
// rather than rendering the full React provider (no test in this package
// renders `<ApiClientProvider>` today -- see this file's sibling tests for
// the same "test the pure/exported pieces" convention).
describe("createManagedApiClient -- rollout invariant (peer_addresses: null)", () => {
  it("does not remember a group when a login response carries peer_addresses: null (a standalone node)", async () => {
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, { ...LOGIN_RESPONSE_BASE, peer_addresses: null })
      ),
    });

    await client.login({
      device_id: "d1",
      device_name: "Test",
      client_platform: "web",
      client_version: "1.0.0",
    });

    expect(readKnownServers()).toBeUndefined();
  });

  it("does not remember a group on a successful (non-auth) call either, when none was ever remembered", async () => {
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          server_version: "1.0.0",
          api_version: "1",
          instance_name: "Home",
          compatible_clients: [],
        })
      ),
    });

    await client.getVersion();

    expect(readKnownServers()).toBeUndefined();
  });
});

describe("createManagedApiClient -- self-healing", () => {
  it("remembers a new group from a login response's peer_addresses, promoting the responding url to lastGoodUrl", async () => {
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          ...LOGIN_RESPONSE_BASE,
          peer_addresses: {
            group_id: "11111111-1111-4111-8111-111111111111",
            group_name: "Home Group",
            addresses: [
              { peer_node_id: "11111111-1111-4111-8111-111111111111", url: "https://home.example.com" },
              { peer_node_id: "22222222-2222-4222-8222-222222222222", url: "https://east.example.com" },
            ],
          },
        })
      ),
    });

    await client.login({
      device_id: "d1",
      device_name: "Test",
      client_platform: "web",
      client_version: "1.0.0",
    });

    expect(readKnownServers()).toEqual({
      groupId: "11111111-1111-4111-8111-111111111111",
      groupName: "Home Group",
      servers: [
        { url: "https://home.example.com", peerNodeId: "11111111-1111-4111-8111-111111111111" },
        { url: "https://east.example.com", peerNodeId: "22222222-2222-4222-8222-222222222222" },
      ],
      lastGoodUrl: "https://home.example.com",
    });
  });

  it("preserves a still-listed, non-responding address's lastSuccessAt across a membership refresh", async () => {
    // "north" isn't the server this client talks to, so nothing about this
    // call should touch its `lastSuccessAt` -- only `home` (the address
    // that actually just answered, via `withServerSuccessTracking`) is
    // expected to move.
    rememberGroup({
      servers: [
        { url: "https://home.example.com", lastSuccessAt: 1000 },
        { url: "https://north.example.com", lastSuccessAt: 5000 },
      ],
      lastGoodUrl: "https://home.example.com",
    });
    const beforeCall = Date.now();
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          ...LOGIN_RESPONSE_BASE,
          peer_addresses: {
            group_id: null,
            group_name: null,
            // "north" stays, "east" has newly joined.
            addresses: [
              { peer_node_id: "11111111-1111-4111-8111-111111111111", url: "https://home.example.com" },
              { peer_node_id: "33333333-3333-4333-8333-333333333333", url: "https://north.example.com" },
              { peer_node_id: "22222222-2222-4222-8222-222222222222", url: "https://east.example.com" },
            ],
          },
        })
      ),
    });

    await client.login({
      device_id: "d1",
      device_name: "Test",
      client_platform: "web",
      client_version: "1.0.0",
    });

    const group = readKnownServers();
    const home = group?.servers.find((server) => server.url === "https://home.example.com");
    const north = group?.servers.find((server) => server.url === "https://north.example.com");
    const east = group?.servers.find((server) => server.url === "https://east.example.com");
    // `home` just answered -- `withServerSuccessTracking` bumped it to "now",
    // not the stale 1000 it started with.
    expect(home?.lastSuccessAt).toBeGreaterThanOrEqual(beforeCall);
    // `north` never got called -- untouched.
    expect(north?.lastSuccessAt).toBe(5000);
    // `east` is brand new -- nothing to preserve.
    expect(east?.lastSuccessAt).toBeUndefined();
  });

  it("bumps rememberServerSuccess/lastGoodUrl on any successful (non-auth) call once a group is already remembered", async () => {
    rememberGroup({
      servers: [{ url: "https://home.example.com" }, { url: "https://east.example.com" }],
      lastGoodUrl: "https://home.example.com",
    });
    const client = createManagedApiClient({
      baseUrl: "https://east.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          server_version: "1.0.0",
          api_version: "1",
          instance_name: "East",
          compatible_clients: [],
        })
      ),
    });

    await client.getVersion();

    expect(readKnownServers()?.lastGoodUrl).toBe("https://east.example.com");
  });

  it("does not mark a server successful for a non-2xx response", async () => {
    rememberGroup({
      servers: [{ url: "https://home.example.com" }],
      lastGoodUrl: "https://home.example.com",
    });
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() => new Response(null, { status: 500 })),
    });

    await expect(client.getVersion()).rejects.toThrow();

    // lastGoodUrl is untouched -- still whatever it was, not re-stamped by a failed call.
    expect(readKnownServers()?.lastGoodUrl).toBe("https://home.example.com");
  });

  it("folds peer_addresses from a refresh response the same way as login", async () => {
    const client = createManagedApiClient({
      baseUrl: "https://home.example.com",
      fetchImpl: mockFetch(() =>
        jsonResponse(200, {
          access_token: "at-2",
          refresh_token: "rt-2",
          token_type: "Bearer",
          expires_in: 3600,
          user_id: "00000000-0000-0000-0000-000000000009",
          peer_addresses: {
            group_id: "22222222-2222-4222-8222-222222222222",
            group_name: null,
            addresses: [{ peer_node_id: "11111111-1111-4111-8111-111111111111", url: "https://home.example.com" }],
          },
        } satisfies RefreshResponse)
      ),
    });

    await client.refresh({ device_id: "d1", refresh_token: "rt-old" });

    expect(readKnownServers()?.groupId).toBe("22222222-2222-4222-8222-222222222222");
  });
});

describe("profile session persistence keeps React state stable", () => {
  const entry = (overrides: Partial<StoredProfileSession> = {}): StoredProfileSession => ({
    profileKey: "profile-a",
    apiBaseUrl: "http://server.example",
    userId: "user-1",
    name: "Viewer",
    deviceId: "device-1",
    session: { accessToken: "a", refreshToken: "r", tokenType: "Bearer", expiresAt: 100 },
    ...overrides,
  });

  it("returns the same array when the stored entry is unchanged", () => {
    const sessions = [entry()];
    expect(upsertProfileSession(sessions, entry())).toBe(sessions);
  });

  it("replaces the entry when the token changed", () => {
    const sessions = [entry()];
    const next = upsertProfileSession(sessions, entry({ session: { ...entry().session, accessToken: "b" } }));
    expect(next).not.toBe(sessions);
    expect(next[0]?.session.accessToken).toBe("b");
  });

  it("appends an entry for a new profile", () => {
    const sessions = [entry()];
    const next = upsertProfileSession(sessions, entry({ profileKey: "profile-b", userId: "user-2" }));
    expect(next).toHaveLength(2);
  });

  it("treats a re-read, equal list as the same list", () => {
    expect(sameStoredProfileSessions([entry()], [entry()])).toBe(true);
    expect(sameStoredProfileSessions([entry()], [entry({ name: "Other" })])).toBe(false);
    expect(sameStoredProfileSessions([entry()], [])).toBe(false);
  });
});

describe("profileDisplayNameFor", () => {
  const profiles = [
    { id: "u1", display_name: "Fixture Viewer" },
    { id: "u2", display_name: "  " },
    { id: "u3" },
  ];
  it("returns the trimmed server display name of the user", () => {
    expect(profileDisplayNameFor(profiles, "u1")).toBe("Fixture Viewer");
  });
  it("returns undefined for a blank, missing or unknown name so the stored name is kept", () => {
    expect(profileDisplayNameFor(profiles, "u2")).toBeUndefined();
    expect(profileDisplayNameFor(profiles, "u3")).toBeUndefined();
    expect(profileDisplayNameFor(profiles, "nobody")).toBeUndefined();
  });
});

describe("signed-in hint follows an active session, not saved profiles", () => {
  const saved = (key: string): StoredProfileSession => ({
    profileKey: key,
    apiBaseUrl: "http://server.example",
    userId: `user-${key}`,
    name: key,
    deviceId: `device-${key}`,
    session: { accessToken: "a", refreshToken: "r", tokenType: "Bearer", expiresAt: 100 },
  });
  const doc = { cookie: "" };

  beforeEach(() => {
    doc.cookie = "";
    vi.stubGlobal("document", doc);
    vi.stubGlobal("window", { localStorage: createMemoryLocalStorage(), location: { protocol: "http:" } });
  });
  afterEach(() => vi.unstubAllGlobals());

  it("writing and reading saved profiles (boot, cross-tab) never sets the hint", () => {
    writeStoredProfileSessions([saved("a"), saved("b")]);
    expect(readStoredProfileSessions("http://server.example")).toHaveLength(2);
    expect(doc.cookie).toBe("");
  });

  it("sign-out of the active profile clears the hint while other profiles stay saved", () => {
    writeStoredProfileSessions([saved("a"), saved("b")]);
    doc.cookie = "playarr_signed_in=1";
    const next = signOutStoredProfiles((p) => p.profileKey === "a", true, [], "http://server.example");
    expect(next.map((p) => p.profileKey)).toEqual(["b"]);
    expect(doc.cookie).toContain("Max-Age=0");
  });

  it("sign-out with no active profile (auth failed) still clears the hint", () => {
    writeStoredProfileSessions([saved("a")]);
    signOutStoredProfiles(undefined, true, [saved("a")], "http://server.example");
    expect(doc.cookie).toContain("Max-Age=0");
  });

  it("removing a non-active saved profile leaves the hint alone", () => {
    writeStoredProfileSessions([saved("a"), saved("b")]);
    signOutStoredProfiles((p) => p.profileKey === "b", false, [], "http://server.example");
    expect(doc.cookie).toBe("");
  });
});

describe("resolveInitialApiBaseUrl -- refuses foreign KnownServerGroup (mo-jwhqyu)", () => {
  it("ignores a foreign remembered group when an active profile marker points to home", () => {
    stubWindowLocation("https://app.example.com/movies");
    vi.stubGlobal("window", { ...window, localStorage });
    const home = "https://home.example.com";
    const foreign = "https://foreign.example.com";
    localStorage.setItem(
      "playarr.activeProfile.v1",
      JSON.stringify({ profileKey: "p1", apiBaseUrl: home, userId: "u1" })
    );
    rememberGroup({
      servers: [{ url: foreign }],
      lastGoodUrl: foreign,
    });

    expect(resolveInitialApiBaseUrl()).toBe(home);
  });

  it("ignores a foreign remembered group when TokenStore holds a session bound to home", () => {
    stubWindowLocation("https://app.example.com/movies");
    vi.stubGlobal("window", { ...window, localStorage });
    const home = "https://home.example.com";
    const foreign = "https://foreign.example.com";
    setStoredApiBaseUrl(home);
    new TokenStore().set({
      accessToken: "home-at",
      refreshToken: "home-rt",
      tokenType: "Bearer",
      expiresAt: Date.now() + 60_000,
      serverUrl: home,
    });
    rememberGroup({
      servers: [{ url: foreign }],
      lastGoodUrl: foreign,
    });

    expect(resolveInitialApiBaseUrl()).toBe(home);
  });

  it("still uses a remembered group when it contains the active profile's server", () => {
    stubWindowLocation("https://app.example.com/movies");
    vi.stubGlobal("window", { ...window, localStorage });
    const home = "https://home.example.com";
    const east = "https://east.example.com";
    localStorage.setItem(
      "playarr.activeProfile.v1",
      JSON.stringify({ profileKey: "p1", apiBaseUrl: home, userId: "u1" })
    );
    rememberGroup({
      servers: [{ url: home }, { url: east }],
      lastGoodUrl: east,
    });

    expect(resolveInitialApiBaseUrl()).toBe(east);
  });
});

describe("reconcileServerClients -- joined-server token rotation stability (mo-x677dt)", () => {
  it("preserves secondary ApiClient identity and serverClients array reference across token rotations", () => {
    const primaryUrl = "https://home.example.com";
    const joinedUrl = "https://joined.example.com";
    const primaryClient = createManagedApiClient({
      baseUrl: primaryUrl,
      fetchImpl: mockFetch(() => jsonResponse(200, {})),
    });
    const cache = new Map<string, SecondaryServerClientRecord>();
    const persist = vi.fn();

    const initialSessions: StoredProfileSession[] = [
      savedProfile("profile-1", primaryUrl, "user-1"),
      {
        ...savedProfile("profile-1", joinedUrl, "user-joined"),
        session: {
          accessToken: "joined-access-1",
          refreshToken: "joined-refresh-1",
          tokenType: "Bearer",
          expiresAt: Date.now() + 60_000,
          serverUrl: joinedUrl,
        },
      },
    ];

    const first = reconcileServerClients({
      client: primaryClient,
      apiBaseUrl: primaryUrl,
      activeProfileKey: "profile-1",
      storedProfileSessions: initialSessions,
      cache,
      previous: [],
      persistProfileSession: persist,
    });
    expect(first).toHaveLength(2);
    const joinedBefore = first[1]!;

    // Simulate a token rotation updating `storedProfileSessions` with a new array and new tokens.
    const rotatedSessions: StoredProfileSession[] = [
      initialSessions[0]!,
      {
        ...initialSessions[1]!,
        session: {
          accessToken: "joined-access-2",
          refreshToken: "joined-refresh-2",
          tokenType: "Bearer",
          expiresAt: Date.now() + 900_000,
          serverUrl: joinedUrl,
        },
      },
    ];

    const second = reconcileServerClients({
      client: primaryClient,
      apiBaseUrl: primaryUrl,
      activeProfileKey: "profile-1",
      storedProfileSessions: rotatedSessions,
      cache,
      previous: first,
      persistProfileSession: persist,
    });

    expect(second).toBe(first);
    expect(second[1]).toBe(joinedBefore);
    expect(second[1]?.client).toBe(joinedBefore.client);
  });

  it("evicts a secondary client from the cache when the joined server is disconnected", () => {
    const primaryUrl = "https://home.example.com";
    const joinedUrl = "https://joined.example.com";
    const primaryClient = createManagedApiClient({
      baseUrl: primaryUrl,
      fetchImpl: mockFetch(() => jsonResponse(200, {})),
    });
    const cache = new Map<string, SecondaryServerClientRecord>();
    const persist = vi.fn();

    const initialSessions: StoredProfileSession[] = [
      savedProfile("profile-1", primaryUrl, "user-1"),
      savedProfile("profile-1", joinedUrl, "user-joined"),
    ];

    const first: ConnectedServerClient[] = reconcileServerClients({
      client: primaryClient,
      apiBaseUrl: primaryUrl,
      activeProfileKey: "profile-1",
      storedProfileSessions: initialSessions,
      cache,
      previous: [],
      persistProfileSession: persist,
    });
    expect(cache.size).toBe(1);

    const afterDisconnect = reconcileServerClients({
      client: primaryClient,
      apiBaseUrl: primaryUrl,
      activeProfileKey: "profile-1",
      storedProfileSessions: [initialSessions[0]!],
      cache,
      previous: first,
      persistProfileSession: persist,
    });
    expect(afterDisconnect).toHaveLength(1);
    expect(cache.size).toBe(0);
  });
});
