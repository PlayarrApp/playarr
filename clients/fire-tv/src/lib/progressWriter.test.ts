import {ApiError} from '@playarr-tv/api-client';
import {createProgressWriter, onProgressSaved, type ProgressPosition, type ProgressWriterOptions} from './progressWriter';

const STORAGE_KEY = 'playarr.pendingWatchProgress.v1';
const at = (positionMs: number, completed = false): ProgressPosition => ({positionMs, durationMs: 3_600_000, completed});

interface Request {
  id: string;
  positionMs: number;
  occurredAt?: string;
  ok(updatedAt?: string): void;
  fail(error?: unknown): void;
}

function harness() {
  const requests: Request[] = [];
  const clock: {offsetMs: number | null} = {offsetMs: null};
  const options = {
    clockOffsetMs: () => clock.offsetMs,
    send: jest.fn(
      (_scope: string | null, id: string, update: {positionMs: number; occurredAt?: string}) =>
        new Promise((resolve, reject) => {
          requests.push({
            id,
            positionMs: update.positionMs,
            occurredAt: update.occurredAt,
            ok: (updatedAt = new Date().toISOString()) => resolve({updated_at: updatedAt, position_ms: update.positionMs}),
            fail: (error = new TypeError('Network request failed')) => reject(error),
          });
        }),
    ),
  };
  return {requests, clock, client: options as never as Omit<ProgressWriterOptions, 'scope'>};
}

const settle = async (): Promise<void> => {
  for (let i = 0; i < 10; i += 1) await Promise.resolve();
};
const wait = async (ms: number): Promise<void> => {
  jest.advanceTimersByTime(ms);
  await settle();
};
const stored = (): {mediaFileId: string; positionMs: number}[] => JSON.parse(globalThis.localStorage.getItem(STORAGE_KEY) ?? '[]');

describe('createProgressWriter', () => {
  const original = globalThis.localStorage;
  let profile: string | null;
  const scope = () => profile;

  beforeEach(() => {
    jest.useFakeTimers();
    jest.setSystemTime(new Date('2026-10-07T12:00:00Z'));
    profile = 'profile-1';
    const values = new Map<string, string>();
    Object.defineProperty(globalThis, 'localStorage', {
      configurable: true,
      writable: true,
      value: {
        getItem: (key: string) => values.get(key) ?? null,
        setItem: (key: string, value: string) => void values.set(key, value),
        removeItem: (key: string) => void values.delete(key),
      },
    });
  });

  afterEach(() => {
    jest.useRealTimers();
    Object.defineProperty(globalThis, 'localStorage', {configurable: true, writable: true, value: original});
  });

  it('sends one request per title at a time and skips to the newest position', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    void writer.save('a', at(1000));
    void writer.save('a', at(2000));
    void writer.save('a', at(3000));
    void writer.save('b', at(50));
    expect(requests.map((r) => [r.id, r.positionMs])).toEqual([['a', 1000], ['b', 50]]);
    requests[0].ok();
    await settle();
    expect(requests.map((r) => [r.id, r.positionMs])).toEqual([['a', 1000], ['b', 50], ['a', 3000]]);
  });

  it('resolves a superseded save with the one that replaced it', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    let resolved = false;
    void writer.save('a', at(1000));
    void writer.save('a', at(2000)).then(() => (resolved = true));
    void writer.save('a', at(3000));
    requests[0].ok();
    await settle();
    expect(resolved).toBe(false);
    requests[1].ok();
    await settle();
    expect(resolved).toBe(true);
  });

  it('retries with a backoff, says when it happened by the server clock, and clears the stored copy once saved', async () => {
    const {requests, client, clock} = harness();
    const writer = createProgressWriter({...client, scope});
    // The device clock is ten minutes behind the server's.
    clock.offsetMs = 600_000;
    void writer.save('a', at(2000));
    expect(requests[0].occurredAt).toBe('2026-10-07T12:10:00.000Z');
    requests[0].fail();
    await settle();
    expect(stored()).toMatchObject([{mediaFileId: 'a', positionMs: 2000}]);
    expect(writer.pending('a')?.positionMs).toBe(2000);
    await wait(2000);
    expect(requests[1]).toMatchObject({positionMs: 2000, occurredAt: '2026-10-07T12:10:00.000Z'});
    requests[1].ok();
    await settle();
    expect(stored()).toEqual([]);
    expect(writer.pending('a')).toBeNull();
  });

  it('lets the server say "now" only for a fresh position, while its clock is unknown', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    void writer.save('a', at(1000));
    expect(requests[0].occurredAt).toBeUndefined();
    // Queued behind the first one while the TV sleeps for an hour.
    void writer.save('a', at(2000));
    jest.setSystemTime(new Date('2026-10-07T13:00:00Z'));
    requests[0].ok();
    await settle();
    expect(requests[1]).toMatchObject({positionMs: 2000, occurredAt: '2026-10-07T12:00:00.000Z'});
  });

  it('never stamps a position before the one it stored ahead of it, whatever the clock estimate says', async () => {
    const {requests, client, clock} = harness();
    const writer = createProgressWriter({...client, scope});
    clock.offsetMs = 1000;
    void writer.save('a', at(1000));
    requests[0].ok('2026-10-07T12:00:00.900Z');
    await settle();
    clock.offsetMs = 100;
    void writer.save('a', at(2000));
    expect(requests[1].occurredAt).toBe('2026-10-07T12:00:00.901Z');
  });

  it('keeps the server clock with a position left behind by a killed app', async () => {
    const first = harness();
    first.clock.offsetMs = 600_000;
    void createProgressWriter({...first.client, scope}).save('a', at(4000));
    const second = harness();
    createProgressWriter({...second.client, scope}).flush();
    expect(second.requests[0].occurredAt).toBe('2026-10-07T12:10:00.000Z');
  });

  it('gives up on a request that never settles and sends the position again', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    void writer.save('a', at(1000));
    await wait(15_000);
    await wait(2000);
    expect(requests).toHaveLength(2);
  });

  it('drops a position the server refuses, but not one it cannot take right now', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    void writer.save('gone', at(1000));
    void writer.save('busy', at(1000));
    requests[0].fail(new ApiError(404, 'Not Found', null));
    requests[1].fail(new ApiError(503, 'Service Unavailable', null));
    await settle();
    expect(writer.pending('gone')).toBeNull();
    expect(stored()).toMatchObject([{mediaFileId: 'busy'}]);
  });

  it('delivers what a killed app left behind', async () => {
    const first = harness();
    void createProgressWriter({...first.client, scope}).save('a', at(4000));
    const second = harness();
    const writer = createProgressWriter({...second.client, scope});
    expect(writer.pending('a')?.positionMs).toBe(4000);
    writer.flush();
    expect(second.requests[0]).toMatchObject({id: 'a', positionMs: 4000, occurredAt: '2026-10-07T12:00:00.000Z'});
  });

  it('never sends or shows one profile\'s position to another', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    void writer.save('a', at(1000));
    requests[0].fail();
    await settle();
    profile = 'profile-2';
    await wait(60_000);
    writer.flush();
    expect(writer.pending('a')).toBeNull();
    expect(requests).toHaveLength(1);
    profile = 'profile-1';
    writer.flush();
    expect(requests[1]).toMatchObject({id: 'a', positionMs: 1000});
  });

  it('announces a finished session only once its progress is on the server', async () => {
    const {requests, client} = harness();
    const writer = createProgressWriter({...client, scope});
    const listener = jest.fn();
    const unsubscribe = onProgressSaved(listener);
    void writer.save('a', at(1000));
    requests[0].ok();
    await settle();
    expect(listener).not.toHaveBeenCalled();
    void writer.save('a', at(2000), {final: true});
    requests[1].fail();
    await settle();
    expect(listener).not.toHaveBeenCalled();
    await wait(2000);
    requests[2].ok();
    await settle();
    expect(listener).toHaveBeenCalledTimes(1);
    unsubscribe();
  });
});
