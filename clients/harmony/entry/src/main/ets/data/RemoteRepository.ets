/**
 * Data repository for remote control and playback handoff (cast) endpoints.
 * Follows the same `getPlayarrClient()` + `ApiResult<T>` contract as
 * `data/PlaybackRepository.ets`. Every path comes from `core/Endpoints.ts`.
 */

import { getPlayarrClient } from '../AppContainer';
import { ApiResult } from '../net/ApiResult';
import {
  remoteTargetUrl,
  remoteTargetsUrl,
  remotePairingsUrl,
  remotePairingUrl,
  remoteHandoffsUrl,
  remoteHandoffUrl,
  remoteHandoffCancelUrl,
} from '../core/Endpoints.ts';
import type {
  RegisterRemoteTargetRequest,
  RemoteTarget,
  CreateRemotePairingRequest,
  RemotePairing,
  CreateRemoteHandoffRequest,
  RemoteHandoff,
} from '../core/Cast.ts';

interface EmptyBody {}

/** Registers or refreshes this Harmony device as a remote target on the active server. */
export function registerRemoteTarget(
  name: string,
  platform: string,
  capabilities: string[]
): Promise<ApiResult<RemoteTarget>> {
  const body: RegisterRemoteTargetRequest = {
    name: name,
    platform: platform,
    capabilities: capabilities,
  };
  return getPlayarrClient().putJson<RegisterRemoteTargetRequest, RemoteTarget>(
    remoteTargetUrl(),
    body
  );
}

/** Removes this device from the account's remote targets, so other devices stop offering it. */
export function unregisterRemoteTarget(): Promise<ApiResult<Object>> {
  return getPlayarrClient().deleteJson<Object>(remoteTargetUrl());
}

/** Lists all remote targets registered on the signed-in account. */
export function listRemoteTargets(): Promise<ApiResult<RemoteTarget[]>> {
  return getPlayarrClient().getJson<RemoteTarget[]>(remoteTargetsUrl());
}

/** Requests a pairing with another device for the given scopes (e.g. `['handoff']`). */
export function createRemotePairing(
  request: CreateRemotePairingRequest
): Promise<ApiResult<RemotePairing>> {
  return getPlayarrClient().postJson<CreateRemotePairingRequest, RemotePairing>(
    remotePairingsUrl(),
    request
  );
}

/** Fetches the latest state of a pending or active pairing. */
export function getRemotePairing(id: string): Promise<ApiResult<RemotePairing>> {
  return getPlayarrClient().getJson<RemotePairing>(remotePairingUrl(id));
}

/** Offers a playback handoff from this device to a destination target. */
export function createRemoteHandoff(
  request: CreateRemoteHandoffRequest
): Promise<ApiResult<RemoteHandoff>> {
  return getPlayarrClient().postJson<CreateRemoteHandoffRequest, RemoteHandoff>(
    remoteHandoffsUrl(),
    request
  );
}

/** Fetches a handoff, optionally asking the server to long-poll up to `waitSeconds`. */
export function getRemoteHandoff(
  id: string,
  waitSeconds: number
): Promise<ApiResult<RemoteHandoff>> {
  const path: string =
    waitSeconds > 0
      ? remoteHandoffUrl(id) + '?wait=' + String(waitSeconds)
      : remoteHandoffUrl(id);
  const timeoutMs: number = waitSeconds > 0 ? (waitSeconds + 10) * 1000 : 10000;
  return getPlayarrClient().getJson<RemoteHandoff>(path, timeoutMs);
}

/** Cancels an in-flight handoff offer. */
export function cancelRemoteHandoff(id: string): Promise<ApiResult<RemoteHandoff>> {
  const body: EmptyBody = {};
  return getPlayarrClient().postJson<EmptyBody, RemoteHandoff>(
    remoteHandoffCancelUrl(id),
    body
  );
}
