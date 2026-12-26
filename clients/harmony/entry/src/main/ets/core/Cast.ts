// core/Cast.ts
//
// Pure state machine, DTO types, and source-side handoff orchestrator for
// Harmony player Cast ("Play on another device"), matching the Playarr Web
// and server remote-handoff contract (`docs/architecture/remote-control.md`).
//
// No ArkUI, no @kit./@ohos. imports, no decorators: plain, Linux-testable
// TypeScript that also satisfies the ArkTS restriction lint.

export interface RemoteTarget {
  device_id: string;
  name: string;
  platform: string;
  capabilities: string[];
  online: boolean;
  is_self: boolean;
}

export interface RegisterRemoteTargetRequest {
  name: string;
  platform: string;
  capabilities: string[];
}

export interface RemotePlaybackSnapshot {
  position_ms: number;
  duration_ms?: number;
  paused: boolean;
  audio_language?: string;
  subtitle_language?: string;
}

export interface CreateRemoteHandoffRequest {
  request_key: string;
  source_device_id: string;
  destination_device_id: string;
  media_file_id?: string;
  snapshot?: RemotePlaybackSnapshot;
}

export interface RemoteHandoff {
  id: string;
  status: string;
  source_device_id: string;
  destination_device_id: string;
  media_file_id: string;
  work_id: string;
  acked_position_ms: number | null;
  failure_reason: string | null;
  created_ms: number;
  expires_ms: number;
  completed_ms: number | null;
}

export interface CreateRemotePairingRequest {
  target_device_id: string;
  scopes: string[];
  controller_name: string;
}

export interface RemotePairing {
  id: string;
  status: string;
  controller_device_id: string;
  controller_name: string;
  target_device_id: string;
  scopes: string[];
  verification_code: string | null;
  created_ms: number;
  expires_ms: number;
  is_controller: boolean;
  is_target: boolean;
}

export type CastPhaseKind =
  | 'idle'
  | 'loading'
  | 'choose'
  | 'unavailable'
  | 'offering'
  | 'pairing'
  | 'waiting'
  | 'connected'
  | 'error';

export type CastErrorReason =
  | 'denied'
  | 'pairing_timeout'
  | 'failed'
  | 'expired'
  | 'rejected'
  | 'not_ready'
  | 'offline'
  | 'cancelled';

export interface CastState {
  kind: CastPhaseKind;
  targets: RemoteTarget[];
  selfDeviceId: string | null;
  selectedTarget: RemoteTarget | null;
  activeHandoffId: string | null;
  verificationCode: string | null;
  errorReason: CastErrorReason | null;
  errorMessage: string;
}

export function emptyCastState(): CastState {
  return {
    kind: 'idle',
    targets: [],
    selfDeviceId: null,
    selectedTarget: null,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

export interface HarmonyRemoteCapabilityFlags {
  canNavigate: boolean;
  canText: boolean;
  canControlPlayback: boolean;
  canInput: boolean;
  canHandOff: boolean;
}

/** Returns only the remote capabilities this Harmony device can honour. */
export function advertiseHarmonyCapabilities(flags: HarmonyRemoteCapabilityFlags): string[] {
  const out: string[] = [];
  if (flags.canNavigate) {
    out.push('navigate');
  }
  if (flags.canText) {
    out.push('text');
  }
  if (flags.canControlPlayback) {
    out.push('playback');
  }
  if (flags.canInput) {
    out.push('input');
  }
  if (flags.canHandOff) {
    out.push('handoff');
  }
  return out;
}

/**
 * What this client registers with. `handoff` is required on the SOURCE of a handoff. Nothing here reads the remote inbox, so
 * no control capability is offered.
 */
export function harmonySourceCapabilities(): string[] {
  return advertiseHarmonyCapabilities({
    canNavigate: false,
    canText: false,
    canControlPlayback: false,
    canInput: false,
    canHandOff: true,
  });
}

/** True when the given remote role is present in the advertised capability list. */
export function isSupportedRemoteRole(capabilities: string[], role: string): boolean {
  return capabilities.indexOf(role) !== -1;
}

/** Keeps online non-self targets that advertise the `handoff` capability. */
export function filterCastTargets(targets: RemoteTarget[]): RemoteTarget[] {
  const out: RemoteTarget[] = [];
  for (let i = 0; i < targets.length; i = i + 1) {
    const target = targets[i];
    if (!target.is_self && target.online && target.capabilities.indexOf('handoff') !== -1) {
      out.push(target);
    }
  }
  return out;
}

/** Finds this device's own `device_id` in the remote targets list, or null. */
export function findSelfTargetId(targets: RemoteTarget[]): string | null {
  for (let i = 0; i < targets.length; i = i + 1) {
    if (targets[i].is_self) {
      return targets[i].device_id;
    }
  }
  return null;
}

/** Starts discovery; local offline playback reports honest unavailability. */
export function beginCastDiscovery(state: CastState, isOfflineLocal: boolean): CastState {
  if (isOfflineLocal) {
    return {
      kind: 'unavailable',
      targets: [],
      selfDeviceId: null,
      selectedTarget: null,
      activeHandoffId: null,
      verificationCode: null,
      errorReason: 'offline',
      errorMessage: 'Casting is unavailable while playing an offline download.',
    };
  }
  return {
    kind: 'loading',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: state.selectedTarget,
    activeHandoffId: state.activeHandoffId,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

/** Applies a fresh target list fetched from the server. */
export function applyCastTargets(state: CastState, targets: RemoteTarget[]): CastState {
  if (state.kind === 'connected' && state.selectedTarget !== null) {
    return {
      kind: 'connected',
      targets: filterCastTargets(targets),
      selfDeviceId: findSelfTargetId(targets),
      selectedTarget: state.selectedTarget,
      activeHandoffId: state.activeHandoffId,
      verificationCode: null,
      errorReason: null,
      errorMessage: '',
    };
  }
  return {
    kind: 'choose',
    targets: filterCastTargets(targets),
    selfDeviceId: findSelfTargetId(targets),
    selectedTarget: null,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

/** Marks cast handoff as unavailable on this runtime or server. */
export function applyCastUnavailable(message: string): CastState {
  return {
    kind: 'unavailable',
    targets: [],
    selfDeviceId: null,
    selectedTarget: null,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: message,
  };
}

export function beginCastHandoff(state: CastState, target: RemoteTarget): CastState {
  return {
    kind: 'offering',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: target,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

export function applyCastPairing(state: CastState, verificationCode: string | null): CastState {
  return {
    kind: 'pairing',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: state.selectedTarget,
    activeHandoffId: state.activeHandoffId,
    verificationCode: verificationCode,
    errorReason: null,
    errorMessage: '',
  };
}

export function applyCastWaiting(state: CastState, handoffId: string): CastState {
  return {
    kind: 'waiting',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: state.selectedTarget,
    activeHandoffId: handoffId,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

export function applyCastConnected(
  state: CastState,
  target: RemoteTarget,
  handoffId: string
): CastState {
  return {
    kind: 'connected',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: target,
    activeHandoffId: handoffId,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

export function applyCastError(
  state: CastState,
  reason: CastErrorReason,
  message: string
): CastState {
  return {
    kind: 'error',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: state.selectedTarget,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: reason,
    errorMessage: message,
  };
}

export function disconnectCast(state: CastState): CastState {
  return {
    kind: 'idle',
    targets: state.targets,
    selfDeviceId: state.selfDeviceId,
    selectedTarget: null,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
}

export function castButtonAriaLabel(state: CastState): string {
  if (state.kind === 'connected' && state.selectedTarget !== null) {
    return 'Playing on ' + state.selectedTarget.name;
  }
  if (state.kind === 'offering' || state.kind === 'waiting' || state.kind === 'pairing') {
    return 'Sending playback to device';
  }
  return 'Play on another device';
}

export function buildCastRequestKey(nowMs: number, counter: number): string {
  return 'harmony-cast-' + String(nowMs) + '-' + String(counter);
}

/** True when a server HTTP failure body carries the expected machine error code. */
export function isCastErrorCode(bodyError: string | undefined, expected: string): boolean {
  return bodyError !== undefined && bodyError === expected;
}

export interface CastCallResult<T> {
  ok: boolean;
  value?: T;
  code?: string;
  message?: string;
}

export interface CastHandoffApi {
  createHandoff(request: CreateRemoteHandoffRequest): Promise<CastCallResult<RemoteHandoff>>;
  getHandoff(id: string, waitSeconds: number): Promise<CastCallResult<RemoteHandoff>>;
  createPairing(request: CreateRemotePairingRequest): Promise<CastCallResult<RemotePairing>>;
  getPairing(id: string): Promise<CastCallResult<RemotePairing>>;
  /** Withdraws a pending offer. Best effort: a failure leaves the offer to expire. */
  cancelHandoff(id: string): Promise<void>;
}

export type CastHandoffProgress =
  | { stage: 'offering' }
  | { stage: 'pairing'; verificationCode: string | null }
  | { stage: 'waiting'; handoffId: string };

export interface CastHandoffFlowParams {
  api: CastHandoffApi;
  request: CreateRemoteHandoffRequest;
  destinationDeviceId: string;
  controllerName: string;
  onProgress?: (progress: CastHandoffProgress) => void;
  isCancelled?: () => boolean;
  pairingTimeoutMs?: number;
  handoffTimeoutMs?: number;
  pairingPollMs?: number;
  handoffPollMs?: number;
  now?: () => number;
  sleep?: (ms: number) => Promise<void>;
}

export interface CastHandoffOutcome {
  ok: boolean;
  handoff?: RemoteHandoff;
  reason?: CastErrorReason;
  message?: string;
}

function defaultSleep(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(resolve, ms);
  });
}

function cancelledOutcome(): CastHandoffOutcome {
  return { ok: false, reason: 'cancelled', message: 'Cast request was cancelled.' };
}

/**
 * Runs the source-side Playarr handoff flow:
 * 1. Offers the handoff to the destination device.
 * 2. If `pairing_required`, creates a `handoff`-scoped pairing, surfaces the
 *    verification code, waits for approval, and retries the handoff offer.
 * 3. Polls the handoff until `committed`, `expired`, `failed`, or `cancelled`.
 */
export async function runCastHandoffFlow(
  params: CastHandoffFlowParams
): Promise<CastHandoffOutcome> {
  const nowFn: () => number = params.now !== undefined ? params.now : (): number => Date.now();
  const sleepFn: (ms: number) => Promise<void> =
    params.sleep !== undefined ? params.sleep : defaultSleep;
  const pairingTimeoutMs: number =
    params.pairingTimeoutMs !== undefined ? params.pairingTimeoutMs : 5 * 60 * 1000;
  const handoffTimeoutMs: number =
    params.handoffTimeoutMs !== undefined ? params.handoffTimeoutMs : 70 * 1000;
  const pairingPollMs: number =
    params.pairingPollMs !== undefined ? params.pairingPollMs : 2000;
  const handoffPollMs: number =
    params.handoffPollMs !== undefined ? params.handoffPollMs : 1000;

  if (params.isCancelled !== undefined && params.isCancelled()) {
    return cancelledOutcome();
  }
  if (params.onProgress !== undefined) {
    params.onProgress({ stage: 'offering' });
  }

  let offer = await params.api.createHandoff(params.request);
  if (!offer.ok || offer.value === undefined) {
    if (!isCastErrorCode(offer.code, 'pairing_required')) {
      return {
        ok: false,
        reason: 'rejected',
        message: offer.message !== undefined ? offer.message : 'Request was rejected.',
      };
    }
    const pairRequest: CreateRemotePairingRequest = {
      target_device_id: params.destinationDeviceId,
      scopes: ['handoff'],
      controller_name: params.controllerName,
    };
    const pairCreate = await params.api.createPairing(pairRequest);
    if (!pairCreate.ok && !isCastErrorCode(pairCreate.code, 'already_paired')) {
      return {
        ok: false,
        reason: 'rejected',
        message: pairCreate.message !== undefined ? pairCreate.message : 'Could not request pairing.',
      };
    }
    const pairCreateValue: RemotePairing | undefined = pairCreate.value;
    if (pairCreate.ok && pairCreateValue !== undefined) {
      let pairing: RemotePairing = pairCreateValue;
      if (params.onProgress !== undefined) {
        params.onProgress({ stage: 'pairing', verificationCode: pairing.verification_code });
      }
      const pairDeadline: number = nowFn() + pairingTimeoutMs;
      while (pairing.status === 'pending') {
        if (params.isCancelled !== undefined && params.isCancelled()) {
          return cancelledOutcome();
        }
        if (nowFn() > pairDeadline) {
          return { ok: false, reason: 'pairing_timeout', message: 'Pairing timed out.' };
        }
        await sleepFn(pairingPollMs);
        if (params.isCancelled !== undefined && params.isCancelled()) {
          return cancelledOutcome();
        }
        const pairPoll = await params.api.getPairing(pairing.id);
        const pairPollValue: RemotePairing | undefined = pairPoll.value;
        if (!pairPoll.ok || pairPollValue === undefined) {
          return {
            ok: false,
            reason: 'failed',
            message: pairPoll.message !== undefined ? pairPoll.message : 'Could not check pairing status.',
          };
        }
        pairing = pairPollValue;
      }
      if (pairing.status !== 'active') {
        return { ok: false, reason: 'denied', message: 'Pairing was not approved.' };
      }
    }

    if (params.isCancelled !== undefined && params.isCancelled()) {
      return cancelledOutcome();
    }
    if (params.onProgress !== undefined) {
      params.onProgress({ stage: 'offering' });
    }
    offer = await params.api.createHandoff(params.request);
    if (!offer.ok || offer.value === undefined) {
      return {
        ok: false,
        reason: 'rejected',
        message: offer.message !== undefined ? offer.message : 'Request was rejected.',
      };
    }
  }

  let handoff: RemoteHandoff = offer.value;
  if (params.isCancelled !== undefined && params.isCancelled()) {
    // Cancelled while the offer was in flight: the caller never learnt its id, so only this flow can withdraw it.
    if (handoff.status === 'pending') {
      await params.api.cancelHandoff(handoff.id);
    }
    return cancelledOutcome();
  }
  if (params.onProgress !== undefined) {
    params.onProgress({ stage: 'waiting', handoffId: handoff.id });
  }
  const deadline: number = nowFn() + handoffTimeoutMs;
  while (handoff.status === 'pending') {
    if (params.isCancelled !== undefined && params.isCancelled()) {
      return cancelledOutcome();
    }
    if (nowFn() > deadline) {
      return { ok: false, reason: 'expired', message: 'Destination did not respond.' };
    }
    const askedAt: number = nowFn();
    const polled = await params.api.getHandoff(handoff.id, 20);
    const polledValue: RemoteHandoff | undefined = polled.value;
    if (!polled.ok || polledValue === undefined) {
      return {
        ok: false,
        reason: 'failed',
        message: polled.message !== undefined ? polled.message : 'Could not check handoff status.',
      };
    }
    handoff = polledValue;
    if (handoff.status === 'pending' && nowFn() - askedAt < 500) {
      await sleepFn(handoffPollMs);
    }
  }

  if (handoff.status === 'committed') {
    return { ok: true, handoff: handoff };
  }
  if (handoff.status === 'expired') {
    return { ok: false, reason: 'expired', message: 'Destination did not respond.' };
  }
  if (handoff.status === 'cancelled') {
    return { ok: false, reason: 'cancelled', message: 'Cast request was cancelled.' };
  }
  const detail: string =
    handoff.failure_reason !== null && handoff.failure_reason.length > 0
      ? handoff.failure_reason
      : 'Destination could not play this item.';
  return { ok: false, reason: 'failed', message: detail };
}
