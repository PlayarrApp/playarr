import {observeServerDate, serverClockOffsetMs} from './serverClock';

const SERVER = 'http://server.example.com';
const T = Date.parse('2026-10-07T12:00:00Z');

describe('serverClock', () => {
  it('is unknown until a server answers, and never estimates too early', () => {
    expect(serverClockOffsetMs(SERVER)).toBeNull();
    observeServerDate(SERVER, 'not a date', T, T);
    expect(serverClockOffsetMs(SERVER)).toBeNull();
    // Truly 10 minutes ahead; the header lost 700 ms and the request took 300 ms.
    observeServerDate(`${SERVER}/`, new Date(T + 600_000).toUTCString(), T + 500, T + 800);
    expect(serverClockOffsetMs(SERVER)).toBeGreaterThanOrEqual(600_000);
    expect(serverClockOffsetMs(SERVER)).toBeLessThanOrEqual(600_999);
  });

  it('is not loosened by a slow answer, and starts again when a clock was set', () => {
    const before = serverClockOffsetMs(SERVER);
    observeServerDate(SERVER, new Date(T + 630_000).toUTCString(), T, T + 30_500);
    expect(serverClockOffsetMs(SERVER)).toBe(before);
    observeServerDate(SERVER, new Date(T).toUTCString(), T, T);
    expect(serverClockOffsetMs(SERVER)).toBe(999);
  });
});
