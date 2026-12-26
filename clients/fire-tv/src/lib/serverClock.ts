/**
 * How far each server's clock is ahead of this device's, from the `Date` header of its answers. A TV's clock can be
 * minutes off, and the server orders watch progress by time, so a position must be stamped on the server's clock.
 */
interface Bounds {
  low: number;
  high: number;
}

const bounds = new Map<string, Bounds>();

function keyOf(baseUrl: string): string {
  try {
    return new URL(baseUrl).host;
  } catch {
    return baseUrl;
  }
}

/** `date` was written between `sentAt` and `receivedAt` (device clock) and is cut to the whole second. */
export function observeServerDate(baseUrl: string, date: string | null | undefined, sentAt: number, receivedAt: number): void {
  const server = Date.parse(date ?? '');
  if (!Number.isFinite(server)) return;
  const seen = {low: server - receivedAt, high: server + 999 - sentAt};
  const known = bounds.get(keyOf(baseUrl));
  const both = known && {low: Math.max(known.low, seen.low), high: Math.min(known.high, seen.high)};
  // No overlap: one of the clocks was set since, so only the new answer counts.
  bounds.set(keyOf(baseUrl), both && both.low <= both.high ? both : seen);
}

/**
 * Add to a device time to get the server's; null before the first answer. This is the upper bound on purpose: a stamp a
 * moment too late is cut to "now" by the server, one a moment too early could lose to the position saved before it.
 */
export function serverClockOffsetMs(baseUrl: string): number | null {
  return bounds.get(keyOf(baseUrl))?.high ?? null;
}
