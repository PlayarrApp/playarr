import { readFileSync } from "node:fs";
import { describe, expect, it, vi } from "vitest";
import type { ApiClient, PlaybackInfo } from "@playarr-tv/api-client";
import {
  acquireInitialPlaybackInfo,
  claimAbandonedInitialStop,
  shouldShortCircuitOfflineNegotiation,
} from "./usePlaybackEngine";

function makePlaybackInfo(sessionId: string): PlaybackInfo {
  return {
    session_id: sessionId,
    mode: "direct",
    url: "/api/v1/stream/test-file",
    mime_type: "video/mp4",
    duration_ms: 120_000,
    source_offset_ms: 0,
    quality_options: [],
    selected_quality_id: "original",
    audio_tracks: [],
    subtitle_tracks: [],
  } as unknown as PlaybackInfo;
}

describe("offline negotiation short-circuit (mo-80t1ll)", () => {
  it("short-circuits only when offline with no active session and no loaded URL", () => {
    expect(shouldShortCircuitOfflineNegotiation(false, null, null)).toBe(true);
    expect(shouldShortCircuitOfflineNegotiation(true, null, null)).toBe(false);
  });

  it("never tears down an active session or loaded stream on a brief offline flip", () => {
    expect(shouldShortCircuitOfflineNegotiation(false, "sess-live", null)).toBe(false);
    expect(
      shouldShortCircuitOfflineNegotiation(false, null, "/api/v1/stream/test-file")
    ).toBe(false);
    expect(
      shouldShortCircuitOfflineNegotiation(false, "sess-live", "/api/v1/stream/test-file")
    ).toBe(false);
  });

  it("does not re-run the negotiation effect on online flips and preserves current position on re-negotiation", () => {
    const source = readFileSync(new URL("./usePlaybackEngine.ts", import.meta.url), "utf8");
    expect(source).toContain("shouldShortCircuitOfflineNegotiation(");
    expect(source).toContain(
      "if (latestPlaybackRef.current.positionMs > 0 && !pendingQualitySwitchRef.current)"
    );
    expect(source).toContain('!online && localLookupDone && negotiation.kind !== "ready"');
  });
});

describe("early exit initial negotiation cleanup (mo-0pdlql)", () => {
  it("stops the server session when the sole subscriber unmounts before negotiation resolves", async () => {
    let resolveInfo!: (info: PlaybackInfo) => void;
    let markCalled!: () => void;
    const called = new Promise<void>((resolve) => {
      markCalled = resolve;
    });
    const getPlaybackInfo = vi.fn(
      () =>
        new Promise<PlaybackInfo>((resolve) => {
          resolveInfo = resolve;
          markCalled();
        })
    );
    const client = { getPlaybackInfo } as unknown as ApiClient;

    const first = acquireInitialPlaybackInfo(client, "file-1", {});
    expect(first.entry.subscribers).toBe(1);

    // User exits the player before the server answers.
    first.release();
    expect(first.entry.subscribers).toBe(0);

    await called;
    resolveInfo(makePlaybackInfo("sess-early-exit"));
    const info = await first.entry.promise;

    expect(claimAbandonedInitialStop(first.entry, info.session_id, null)).toBe(true);
    // Calling a second time must be a no-op so stop is only sent once.
    expect(claimAbandonedInitialStop(first.entry, info.session_id, null)).toBe(false);
  });

  it("does not stop the session when a second StrictMode subscriber is still mounted", async () => {
    let resolveInfo!: (info: PlaybackInfo) => void;
    let markCalled!: () => void;
    const called = new Promise<void>((resolve) => {
      markCalled = resolve;
    });
    const getPlaybackInfo = vi.fn(
      () =>
        new Promise<PlaybackInfo>((resolve) => {
          resolveInfo = resolve;
          markCalled();
        })
    );
    const client = { getPlaybackInfo } as unknown as ApiClient;

    const mount1 = acquireInitialPlaybackInfo(client, "file-2", {});
    mount1.release();
    const mount2 = acquireInitialPlaybackInfo(client, "file-2", {});

    expect(mount2.entry).toBe(mount1.entry);
    expect(mount1.entry.subscribers).toBe(1);

    await called;
    expect(getPlaybackInfo).toHaveBeenCalledTimes(1);
    resolveInfo(makePlaybackInfo("sess-strictmode"));
    const info = await mount1.entry.promise;

    // Mount 1 was cancelled, but mount 2 is active: must NOT stop the session.
    expect(claimAbandonedInitialStop(mount1.entry, info.session_id, null)).toBe(false);
  });

  it("stops the session exactly once if both StrictMode subscribers unmount before resolve", async () => {
    let resolveInfo!: (info: PlaybackInfo) => void;
    let markCalled!: () => void;
    const called = new Promise<void>((resolve) => {
      markCalled = resolve;
    });
    const getPlaybackInfo = vi.fn(
      () =>
        new Promise<PlaybackInfo>((resolve) => {
          resolveInfo = resolve;
          markCalled();
        })
    );
    const client = { getPlaybackInfo } as unknown as ApiClient;

    const mount1 = acquireInitialPlaybackInfo(client, "file-3", {});
    mount1.release();
    const mount2 = acquireInitialPlaybackInfo(client, "file-3", {});
    mount2.release();

    expect(mount1.entry.subscribers).toBe(0);

    await called;
    resolveInfo(makePlaybackInfo("sess-both-exited"));
    const info = await mount1.entry.promise;

    expect(claimAbandonedInitialStop(mount1.entry, info.session_id, null)).toBe(true);
    expect(claimAbandonedInitialStop(mount2.entry, info.session_id, null)).toBe(false);
  });
});
