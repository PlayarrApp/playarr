import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  advertiseHarmonyCapabilities,
  applyCastConnected,
  applyCastError,
  applyCastPairing,
  applyCastTargets,
  applyCastUnavailable,
  applyCastWaiting,
  beginCastDiscovery,
  beginCastHandoff,
  buildCastRequestKey,
  castButtonAriaLabel,
  disconnectCast,
  emptyCastState,
  filterCastTargets,
  findSelfTargetId,
  harmonySourceCapabilities,
  isSupportedRemoteRole,
  runCastHandoffFlow,
} from '../main/ets/core/Cast';
import type {
  CastHandoffApi,
  CastHandoffProgress,
  CreateRemoteHandoffRequest,
  RemoteHandoff,
  RemotePairing,
  RemoteTarget,
} from '../main/ets/core/Cast';
import {
  remoteHandoffCancelUrl,
  remoteHandoffsUrl,
  remoteHandoffUrl,
  remotePairingsUrl,
  remotePairingUrl,
  remoteTargetsUrl,
  remoteTargetUrl,
} from '../main/ets/core/Endpoints';

function makeTarget(overrides: Partial<RemoteTarget>): RemoteTarget {
  return {
    device_id: overrides.device_id ?? 'dev-1',
    name: overrides.name ?? 'Living Room TV',
    platform: overrides.platform ?? 'android-tv',
    capabilities: overrides.capabilities ?? ['playback', 'handoff'],
    online: overrides.online ?? true,
    is_self: overrides.is_self ?? false,
  };
}

function makeHandoff(status: string, failureReason: string | null = null): RemoteHandoff {
  return {
    id: 'ho-1',
    status: status,
    source_device_id: 'dev-self',
    destination_device_id: 'dev-tv',
    media_file_id: 'mf-1',
    work_id: 'w-1',
    acked_position_ms: status === 'committed' ? 12000 : null,
    failure_reason: failureReason,
    created_ms: 1000,
    expires_ms: 61000,
    completed_ms: status === 'pending' ? null : 2000,
  };
}

function makePairing(status: string, code: string | null = '123456'): RemotePairing {
  return {
    id: 'pair-1',
    status: status,
    controller_device_id: 'dev-self',
    controller_name: 'Harmony TV',
    target_device_id: 'dev-tv',
    scopes: ['handoff'],
    verification_code: code,
    created_ms: 1000,
    expires_ms: 301000,
    is_controller: true,
    is_target: false,
  };
}

function makeRequest(): CreateRemoteHandoffRequest {
  return {
    request_key: buildCastRequestKey(1000, 1),
    source_device_id: 'dev-self',
    destination_device_id: 'dev-tv',
    media_file_id: 'mf-1',
    snapshot: { position_ms: 12000, duration_ms: 120000, paused: false },
  };
}

test('filterCastTargets keeps only online non-self targets with handoff capability', () => {
  const self = makeTarget({ device_id: 'self', is_self: true });
  const offline = makeTarget({ device_id: 'off', online: false });
  const noHandoff = makeTarget({ device_id: 'no-ho', capabilities: ['playback'] });
  const valid = makeTarget({ device_id: 'ok', name: 'Bedroom Screen' });
  const filtered = filterCastTargets([self, offline, noHandoff, valid]);
  assert.equal(filtered.length, 1);
  assert.equal(filtered[0].device_id, 'ok');
  assert.equal(findSelfTargetId([offline, self, valid]), 'self');
  assert.equal(findSelfTargetId([offline, valid]), null);
});

test('discovery marks offline local playback as unavailable honestly', () => {
  const state = beginCastDiscovery(emptyCastState(), true);
  assert.equal(state.kind, 'unavailable');
  assert.equal(state.errorReason, 'offline');
  assert.ok(state.errorMessage.length > 0);
});

test('state transitions cover discovery, handoff, connected, error, and disconnect', () => {
  const self = makeTarget({ device_id: 'dev-self', is_self: true });
  const tv = makeTarget({ device_id: 'dev-tv', name: 'Lounge TV' });

  let state = emptyCastState();
  assert.equal(castButtonAriaLabel(state), 'Play on another device');

  state = beginCastDiscovery(state, false);
  assert.equal(state.kind, 'loading');

  state = applyCastTargets(state, [self, tv]);
  assert.equal(state.kind, 'choose');
  assert.equal(state.selfDeviceId, 'dev-self');
  assert.equal(state.targets.length, 1);

  state = beginCastHandoff(state, tv);
  assert.equal(state.kind, 'offering');
  assert.equal(castButtonAriaLabel(state), 'Sending playback to device');

  state = applyCastPairing(state, '654321');
  assert.equal(state.kind, 'pairing');
  assert.equal(state.verificationCode, '654321');

  state = applyCastWaiting(state, 'ho-1');
  assert.equal(state.kind, 'waiting');
  assert.equal(state.activeHandoffId, 'ho-1');

  state = applyCastConnected(state, tv, 'ho-1');
  assert.equal(state.kind, 'connected');
  assert.equal(castButtonAriaLabel(state), 'Playing on Lounge TV');

  state = disconnectCast(state);
  assert.equal(state.kind, 'idle');
  assert.equal(state.selectedTarget, null);
  assert.equal(state.activeHandoffId, null);

  state = applyCastError(state, 'failed', 'Destination unreachable');
  assert.equal(state.kind, 'error');
  assert.equal(state.errorReason, 'failed');
  assert.equal(state.errorMessage, 'Destination unreachable');

  state = applyCastUnavailable('Unsupported server');
  assert.equal(state.kind, 'unavailable');
  assert.equal(state.errorMessage, 'Unsupported server');
});

test('runCastHandoffFlow commits directly when already paired', async () => {
  const stages: string[] = [];
  let polls = 0;
  let clockMs = 0;
  const api: CastHandoffApi = {
    async createHandoff() {
      return { ok: true, value: makeHandoff('pending') };
    },
    async getHandoff() {
      polls += 1;
      return { ok: true, value: makeHandoff(polls >= 2 ? 'committed' : 'pending') };
    },
    async createPairing() {
      throw new Error('should not pair');
    },
    async getPairing() {
      throw new Error('should not poll pairing');
    },
    async cancelHandoff() {},
  };
  const outcome = await runCastHandoffFlow({
    api,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
    onProgress: (p: CastHandoffProgress) => stages.push(p.stage),
    now: () => clockMs,
    sleep: async (ms: number) => {
      clockMs += ms;
    },
  });
  assert.equal(outcome.ok, true);
  assert.deepEqual(stages, ['offering', 'waiting']);
  assert.equal(polls, 2);
});

test('runCastHandoffFlow pairs on pairing_required, waits for approval, and retries handoff', async () => {
  const stages: string[] = [];
  let offerCalls = 0;
  let pairPolls = 0;
  let clockMs = 0;
  const api: CastHandoffApi = {
    async createHandoff() {
      offerCalls += 1;
      if (offerCalls === 1) {
        return { ok: false, code: 'pairing_required', message: 'Pairing required' };
      }
      return { ok: true, value: makeHandoff('committed') };
    },
    async getHandoff() {
      throw new Error('committed immediately');
    },
    async createPairing(req) {
      assert.deepEqual(req.scopes, ['handoff']);
      return { ok: true, value: makePairing('pending', '482910') };
    },
    async getPairing() {
      pairPolls += 1;
      return { ok: true, value: makePairing(pairPolls >= 2 ? 'active' : 'pending', '482910') };
    },
    async cancelHandoff() {},
  };
  const outcome = await runCastHandoffFlow({
    api,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
    onProgress: (p: CastHandoffProgress) => stages.push(p.stage),
    now: () => clockMs,
    sleep: async (ms: number) => {
      clockMs += ms;
    },
  });
  assert.equal(outcome.ok, true);
  assert.equal(offerCalls, 2);
  assert.equal(pairPolls, 2);
  assert.deepEqual(stages, ['offering', 'pairing', 'offering', 'waiting']);
});

test('runCastHandoffFlow handles already_paired on pairing retry', async () => {
  let offerCalls = 0;
  const api: CastHandoffApi = {
    async createHandoff() {
      offerCalls += 1;
      if (offerCalls === 1) {
        return { ok: false, code: 'pairing_required', message: 'Pairing required' };
      }
      return { ok: true, value: makeHandoff('committed') };
    },
    async getHandoff() {
      return { ok: true, value: makeHandoff('committed') };
    },
    async createPairing() {
      return { ok: false, code: 'already_paired', message: 'Already paired' };
    },
    async getPairing() {
      throw new Error('should not poll pairing');
    },
    async cancelHandoff() {},
  };
  const outcome = await runCastHandoffFlow({
    api,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
  });
  assert.equal(outcome.ok, true);
  assert.equal(offerCalls, 2);
});

test('runCastHandoffFlow reports denied, timeout, expired, failed, rejected, and cancelled outcomes', async () => {
  const deniedApi: CastHandoffApi = {
    async createHandoff() {
      return { ok: false, code: 'pairing_required', message: 'Pairing required' };
    },
    async getHandoff() {
      return { ok: true, value: makeHandoff('committed') };
    },
    async createPairing() {
      return { ok: true, value: makePairing('denied', null) };
    },
    async getPairing() {
      return { ok: true, value: makePairing('denied', null) };
    },
    async cancelHandoff() {},
  };
  const denied = await runCastHandoffFlow({
    api: deniedApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
  });
  assert.equal(denied.ok, false);
  if (!denied.ok) assert.equal(denied.reason, 'denied');

  let pairClock = 0;
  const timeoutApi: CastHandoffApi = {
    async createHandoff() {
      return { ok: false, code: 'pairing_required', message: 'Pairing required' };
    },
    async getHandoff() {
      return { ok: true, value: makeHandoff('committed') };
    },
    async createPairing() {
      return { ok: true, value: makePairing('pending', '111222') };
    },
    async getPairing() {
      pairClock += 5000;
      return { ok: true, value: makePairing('pending', '111222') };
    },
    async cancelHandoff() {},
  };
  const timedOut = await runCastHandoffFlow({
    api: timeoutApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
    pairingTimeoutMs: 4000,
    now: () => pairClock,
    sleep: async (ms: number) => {
      pairClock += ms;
    },
  });
  assert.equal(timedOut.ok, false);
  if (!timedOut.ok) assert.equal(timedOut.reason, 'pairing_timeout');

  const failedApi: CastHandoffApi = {
    async createHandoff() {
      return { ok: true, value: makeHandoff('failed', 'Decoder unsupported') };
    },
    async getHandoff() {
      return { ok: true, value: makeHandoff('failed', 'Decoder unsupported') };
    },
    async createPairing() {
      throw new Error('unused');
    },
    async getPairing() {
      throw new Error('unused');
    },
    async cancelHandoff() {},
  };
  const failed = await runCastHandoffFlow({
    api: failedApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
  });
  assert.equal(failed.ok, false);
  if (!failed.ok) {
    assert.equal(failed.reason, 'failed');
    assert.equal(failed.message, 'Decoder unsupported');
  }

  const cancelled = await runCastHandoffFlow({
    api: failedApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
    isCancelled: () => true,
  });
  assert.equal(cancelled.ok, false);
  if (!cancelled.ok) assert.equal(cancelled.reason, 'cancelled');

  const rejectedApi: CastHandoffApi = {
    async createHandoff() {
      return { ok: false, code: 'bad_request', message: 'Invalid media file' };
    },
    async getHandoff() {
      throw new Error('unused');
    },
    async createPairing() {
      throw new Error('unused');
    },
    async getPairing() {
      throw new Error('unused');
    },
    async cancelHandoff() {},
  };
  const rejected = await runCastHandoffFlow({
    api: rejectedApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
  });
  assert.equal(rejected.ok, false);
  if (!rejected.ok) assert.equal(rejected.reason, 'rejected');

  const expiredApi: CastHandoffApi = {
    async createHandoff() {
      return { ok: true, value: makeHandoff('expired') };
    },
    async getHandoff() {
      throw new Error('unused');
    },
    async createPairing() {
      throw new Error('unused');
    },
    async getPairing() {
      throw new Error('unused');
    },
    async cancelHandoff() {},
  };
  const expired = await runCastHandoffFlow({
    api: expiredApi,
    request: makeRequest(),
    destinationDeviceId: 'dev-tv',
    controllerName: 'Harmony TV',
  });
  assert.equal(expired.ok, false);
  if (!expired.ok) assert.equal(expired.reason, 'expired');
});

test('Endpoints remote URL builders match the Playarr server contract and encode IDs', () => {
  assert.equal(remoteTargetUrl(), '/api/v1/remote/target');
  assert.equal(remoteTargetsUrl(), '/api/v1/remote/targets');
  assert.equal(remotePairingsUrl(), '/api/v1/remote/pairings');
  assert.equal(remotePairingUrl('pair/1'), '/api/v1/remote/pairings/pair%2F1');
  assert.equal(remoteHandoffsUrl(), '/api/v1/remote/handoffs');
  assert.equal(remoteHandoffUrl('ho/1'), '/api/v1/remote/handoffs/ho%2F1');
  assert.equal(remoteHandoffCancelUrl('ho/1'), '/api/v1/remote/handoffs/ho%2F1/cancel');
});

test('advertiseHarmonyCapabilities hides unsupported roles', () => {
  const caps = advertiseHarmonyCapabilities({
    canNavigate: true,
    canText: false,
    canControlPlayback: true,
    canInput: false,
    canHandOff: true,
  });
  assert.deepEqual(caps, ['navigate', 'playback', 'handoff']);
  assert.equal(isSupportedRemoteRole(caps, 'handoff'), true);
  assert.equal(isSupportedRemoteRole(caps, 'text'), false);
  assert.equal(isSupportedRemoteRole(caps, 'input'), false);
  assert.deepEqual(
    advertiseHarmonyCapabilities({
      canNavigate: false,
      canText: false,
      canControlPlayback: false,
      canInput: false,
      canHandOff: false,
    }),
    []
  );
});

test('this device registers only as a handoff source, with no control capability it cannot answer', () => {
  assert.deepEqual(harmonySourceCapabilities(), ['handoff']);
});

test('a cancel while the offer is in flight withdraws the offer, whose id nobody else knows', async () => {
  for (const status of ['pending', 'committed']) {
    let cancelled = false;
    const withdrawn: string[] = [];
    const stages: string[] = [];
    const api: CastHandoffApi = {
      async createHandoff() {
        cancelled = true;
        return { ok: true, value: makeHandoff(status) };
      },
      async getHandoff() {
        throw new Error('should not poll after a cancel');
      },
      async createPairing() {
        throw new Error('should not pair');
      },
      async getPairing() {
        throw new Error('should not poll pairing');
      },
      async cancelHandoff(id: string) {
        withdrawn.push(id);
      },
    };
    const outcome = await runCastHandoffFlow({
      api,
      request: makeRequest(),
      destinationDeviceId: 'dev-tv',
      controllerName: 'Harmony TV',
      isCancelled: () => cancelled,
      onProgress: (p: CastHandoffProgress) => stages.push(p.stage),
    });
    assert.equal(outcome.ok, false);
    assert.equal(outcome.reason, 'cancelled');
    assert.deepEqual(withdrawn, status === 'pending' ? ['ho-1'] : []);
    assert.deepEqual(stages, ['offering']);
  }
});
