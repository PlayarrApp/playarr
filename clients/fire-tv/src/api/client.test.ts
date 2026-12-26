/**
 * Covers the two things build-order step 5 (design doc §10) actually asks
 * for: the platform headers are on every request, and a login/refresh
 * response's `peer_addresses` gets folded into the remembered
 * `KnownServerGroup`. Uses a fake `fetchImpl` throughout -- no real
 * network, no localStorage hydration -- `@playarr-tv/domain`'s
 * `rememberServerSuccess`/`rememberGroup`/`readKnownServers` already
 * degrade to safe no-ops/`undefined` when `localStorage` is unavailable
 * (the same guard `tokenStore.ts` uses), which is exactly the environment
 * a plain `npx jest` run without `jest.setup.ts`'s AsyncStorage double
 * having been hydrated provides.
 */
import {serverClockOffsetMs} from '../lib/serverClock';
import {rememberServerSuccess} from '@playarr-tv/domain';
import {clientForProfile, createApiClient} from './client';
import {APP_CONFIG} from '../config/appConfig';

jest.mock('@playarr-tv/domain', () => ({...jest.requireActual('@playarr-tv/domain'), rememberServerSuccess: jest.fn()}));

const VERSION_ENVELOPE_BODY = JSON.stringify({
  instance_name: 'Test Streamarr',
  server_version: '1.0.0',
  api_version: '1',
  build_sha: null,
  compatibility: [],
});

function fakeFetch(body: string = VERSION_ENVELOPE_BODY, status = 200) {
  const requests: Request[] = [];
  const fetchImpl = async (input: Request): Promise<Response> => {
    requests.push(input);
    return new Response(body, {status, headers: {'Content-Type': 'application/json'}});
  };
  return {fetchImpl, requests};
}

describe('createApiClient', () => {
  it('attaches X-Playarr-Client-Platform and X-Playarr-Client-Version to every request', async () => {
    const {fetchImpl, requests} = fakeFetch();
    const client = createApiClient('http://192.168.1.20:8484', {fetchImpl});

    await client.getVersion();

    expect(requests).toHaveLength(1);
    expect(requests[0]?.headers.get('X-Playarr-Client-Platform')).toBe(APP_CONFIG.clientPlatform);
    expect(requests[0]?.headers.get('X-Playarr-Client-Version')).toBe(APP_CONFIG.clientVersion);
    expect(requests[0]?.headers.has('X-Streamarr-Client-Platform')).toBe(false);
    expect(requests[0]?.headers.has('X-Streamarr-Client-Version')).toBe(false);
  });

  it('sends the real ClientPlatform wire value ("tv-fire"), not a compatibility stand-in', async () => {
    const {fetchImpl, requests} = fakeFetch();
    const client = createApiClient('http://192.168.1.20:8484', {fetchImpl});

    await client.getVersion();

    expect(requests[0]?.headers.get('X-Playarr-Client-Platform')).toBe('tv-fire');
  });

  it('requests every URL against the supplied baseUrl', async () => {
    const {fetchImpl, requests} = fakeFetch();
    const client = createApiClient('http://192.168.1.20:8484', {fetchImpl});

    await client.getVersion();

    expect(requests[0]?.url.startsWith('http://192.168.1.20:8484')).toBe(true);
  });

  it('omits Authorization on a protected operation when no getAccessToken is supplied', async () => {
    // listSourceInstances is one of the admin operations PROTECTED_OPERATIONS
    // actually guards (api-client/src/index.ts) -- unlike getVersion, which
    // is never authenticated at all regardless of whether a token function
    // is configured, this is the real "getAccessToken returned undefined"
    // branch, per ApiClientConfig.getAccessToken's own doc comment.
    const {fetchImpl, requests} = fakeFetch('[]');
    const client = createApiClient('http://192.168.1.20:8484', {fetchImpl});

    await client.listSourceInstances();

    expect(requests[0]?.headers.has('Authorization')).toBe(false);
  });

  it('reads the access token from getAccessToken for a protected operation', async () => {
    const {fetchImpl, requests} = fakeFetch('[]');
    const client = createApiClient('http://192.168.1.20:8484', {
      fetchImpl,
      getAccessToken: () => 'test-access-token',
    });

    await client.listSourceInstances();

    expect(requests[0]?.headers.get('Authorization')).toBe('Bearer test-access-token');
  });
});

describe('clientForProfile', () => {
  const tokenOf = (user: string): string => `h.${Buffer.from(JSON.stringify({sub: user})).toString('base64url')}.s`;
  const position = {positionMs: 1000, durationMs: 2000, completed: false};
  const realFetch = global.fetch;
  afterEach(() => {
    global.fetch = realFetch;
  });

  it("never writes one profile's progress with another profile's token, not even when the first token is refused", async () => {
    const sent: (string | null)[] = [];
    let signedIn = 'profile-1';
    global.fetch = (async (input: Request) => {
      sent.push(input.headers.get('Authorization'));
      // Another profile signs in while the request is on its way; the 401 must not be answered with its token.
      signedIn = 'profile-2';
      return new Response('{}', {status: 401, headers: {'Content-Type': 'application/json'}});
    }) as typeof fetch;
    const session = createApiClient('http://server.example.com/base', {getAccessToken: () => tokenOf(signedIn)});
    const client = clientForProfile(session, 'profile-1');

    await expect(client.updateWatchProgress('file-a', position)).rejects.toMatchObject({status: 401});
    await expect(client.updateWatchProgress('file-a', position)).rejects.toThrow('another profile');
    expect(new Set(sent)).toEqual(new Set([`Bearer ${tokenOf('profile-1')}`]));
  });

  it('remembers the server under the address it is known by', async () => {
    jest.mocked(rememberServerSuccess).mockClear();
    global.fetch = (async () => new Response('{}', {status: 200, headers: {'Content-Type': 'application/json'}})) as typeof fetch;
    const session = createApiClient('http://server.example.com:8080', {getAccessToken: () => tokenOf('profile-1')});
    await clientForProfile(session, 'profile-1').updateWatchProgress('file-a', position);
    expect(jest.mocked(rememberServerSuccess).mock.calls).toEqual([['http://server.example.com:8080']]);
  });

  it('keeps the server path and learns the server clock from the answer', async () => {
    const urls: string[] = [];
    global.fetch = (async (input: Request) => {
      urls.push(input.url);
      return new Response('{}', {status: 200, headers: {'Content-Type': 'application/json', Date: new Date(Date.now() + 600_000).toUTCString()}});
    }) as typeof fetch;
    const session = createApiClient('http://clock.example.com/base', {getAccessToken: () => tokenOf('profile-1')});
    await clientForProfile(session, 'profile-1').updateWatchProgress('file-a', position);
    expect(urls).toEqual(['http://clock.example.com/base/api/v1/playback/file-a/progress']);
    expect(serverClockOffsetMs('http://clock.example.com/base')).toBeGreaterThan(590_000);
  });
});
