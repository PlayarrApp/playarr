/**
 * Pure TypeScript remote-control capability advertisement, handoff offer
 * parsing, and long-poll target host for Fire TV Vega
 * (`docs/architecture/remote-control.md`).
 *
 * Unsupported roles (such as capture `input`) are omitted from advertised
 * capabilities so controllers keep them hidden.
 */

export type RemoteCapability = 'navigate' | 'text' | 'playback' | 'input' | 'handoff';

export interface FireTvRemoteCapabilityFlags {
  canNavigate: boolean;
  canText: boolean;
  canControlPlayback: boolean;
  canInput?: boolean;
  canHandOff: boolean;
}

/** Returns only the remote capabilities this Fire TV runtime can actually honour. */
export function advertiseFireTvCapabilities(
  flags: FireTvRemoteCapabilityFlags
): RemoteCapability[] {
  const out: RemoteCapability[] = [];
  if (flags.canNavigate) out.push('navigate');
  if (flags.canText) out.push('text');
  if (flags.canControlPlayback) out.push('playback');
  if (flags.canInput === true) out.push('input');
  if (flags.canHandOff) out.push('handoff');
  return out;
}

export function supportsRemoteRole(
  capabilities: readonly string[],
  role: RemoteCapability
): boolean {
  return capabilities.indexOf(role) !== -1;
}

export interface RemoteCommandOutcome {
  status: 'ok' | 'failed' | 'unsupported';
  detail?: string;
}

export interface RemoteInboxEvent {
  id: string;
  seq: number;
  kind: string;
  pairing_id?: string | null;
  payload?: unknown;
}

export interface HandoffOffer {
  handoffId: string;
  mediaFileId: string;
  workId: string;
  positionMs: number;
  paused: boolean;
  audioLanguage?: string;
  subtitleLanguage?: string;
  expiresMs: number;
}

export type HandoffResult =
  | {status: 'playing'; positionMs: number}
  | {status: 'failed'; reason: string};

function asRecord(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object' ? (value as Record<string, unknown>) : {};
}

export function parseHandoffOffer(payload: unknown): HandoffOffer | null {
  const p = asRecord(payload);
  const snapshot = asRecord(p.snapshot);
  if (typeof p.handoff_id !== 'string' || typeof p.media_file_id !== 'string') {
    return null;
  }
  return {
    handoffId: p.handoff_id,
    mediaFileId: p.media_file_id,
    workId: typeof p.work_id === 'string' ? p.work_id : '',
    positionMs: typeof snapshot.position_ms === 'number' ? snapshot.position_ms : 0,
    paused: snapshot.paused === true,
    audioLanguage: typeof snapshot.audio_language === 'string' ? snapshot.audio_language : undefined,
    subtitleLanguage:
      typeof snapshot.subtitle_language === 'string' ? snapshot.subtitle_language : undefined,
    expiresMs: typeof p.expires_ms === 'number' ? p.expires_ms : 0,
  };
}

export interface RemoteTargetClient {
  registerRemoteTarget(body: {
    name: string;
    platform?: string;
    capabilities: string[];
    fingerprint?: string;
  }): Promise<unknown>;
  pollRemoteInbox(after: number, wait: number): Promise<{events: RemoteInboxEvent[]; next: number}>;
  ackRemoteEvent(
    eventId: string,
    status: 'ok' | 'failed' | 'unsupported',
    detail?: string
  ): Promise<void>;
  ackRemoteHandoff(
    id: string,
    body: {status: 'playing' | 'failed'; position_ms?: number; reason?: string}
  ): Promise<unknown>;
}

export interface FireTvRemoteTargetHandlers {
  onPairingRequest(request: {
    pairingId: string;
    controllerName: string;
    verificationCode: string;
    scopes: string[];
  }): void;
  onPairingRevoked(pairingId: string): void;
  execute(kind: string, args: Record<string, unknown>): Promise<RemoteCommandOutcome>;
  onHandoffOffer?(offer: HandoffOffer): Promise<HandoffResult>;
  onHandoffStop?(handoffId: string): void;
}

export class FireTvRemoteTargetHost {
  private readonly capabilities: RemoteCapability[];

  constructor(
    private readonly client: RemoteTargetClient,
    private readonly handlers: FireTvRemoteTargetHandlers,
    capabilities: readonly RemoteCapability[]
  ) {
    this.capabilities = capabilities.slice();
  }

  get advertisedCapabilities(): readonly RemoteCapability[] {
    return this.capabilities;
  }

  async handle(event: RemoteInboxEvent): Promise<void> {
    const payload = asRecord(event.payload);
    let outcome: RemoteCommandOutcome;
    try {
      switch (event.kind) {
        case 'pairing_request':
          this.handlers.onPairingRequest({
            pairingId: String(payload.pairing_id ?? event.pairing_id ?? ''),
            controllerName: String(payload.controller_name ?? ''),
            verificationCode: String(payload.verification_code ?? ''),
            scopes: Array.isArray(payload.scopes) ? payload.scopes.map(String) : [],
          });
          outcome = {status: 'ok'};
          break;
        case 'pairing_revoked':
          this.handlers.onPairingRevoked(String(payload.pairing_id ?? event.pairing_id ?? ''));
          outcome = {status: 'ok'};
          break;
        case 'command': {
          const kind = String(payload.kind ?? '');
          if (this.capabilities.indexOf(kind as RemoteCapability) === -1) {
            outcome = {status: 'unsupported', detail: 'capability not available'};
          } else {
            outcome = await this.handlers.execute(kind, asRecord(payload.args));
          }
          break;
        }
        case 'handoff_offer': {
          if (
            this.capabilities.indexOf('handoff') === -1 ||
            typeof this.handlers.onHandoffOffer !== 'function'
          ) {
            outcome = {status: 'unsupported', detail: 'handoff not supported'};
            break;
          }
          const offer = parseHandoffOffer(event.payload);
          if (!offer) {
            outcome = {status: 'failed', detail: 'malformed offer'};
            break;
          }
          const result = await this.handlers.onHandoffOffer(offer);
          await this.client.ackRemoteHandoff(
            offer.handoffId,
            result.status === 'playing'
              ? {status: 'playing', position_ms: Math.max(0, Math.round(result.positionMs))}
              : {status: 'failed', reason: result.reason}
          );
          outcome = {status: 'ok'};
          break;
        }
        case 'handoff_stop':
          if (
            this.capabilities.indexOf('handoff') === -1 ||
            typeof this.handlers.onHandoffStop !== 'function'
          ) {
            outcome = {status: 'unsupported', detail: 'handoff not supported'};
            break;
          }
          this.handlers.onHandoffStop(String(payload.handoff_id ?? ''));
          outcome = {status: 'ok'};
          break;
        default:
          outcome = {status: 'unsupported', detail: 'unknown event'};
          break;
      }
    } catch {
      outcome = {status: 'failed', detail: 'handler error'};
    }

    try {
      await this.client.ackRemoteEvent(
        event.id,
        outcome.status,
        outcome.status === 'ok' ? undefined : outcome.detail
      );
    } catch {
      // Event already acknowledged or expired.
    }
  }
}
