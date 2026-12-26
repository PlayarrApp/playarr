/**
 * HarmonyOS live-events service wrapping `core/LiveEvents.ts` and
 * `net/HttpTransport.ets#openStreamingGetRequest`. Keeps all
 * `@kit.NetworkKit` access isolated inside `HttpTransport.ets`.
 */

import { util } from '@kit.ArkTS';

import { absoluteUrl } from '../core/Url.ts';
import { liveEventsUrl } from '../core/Endpoints.ts';
import { buildHeaders } from '../core/Headers.ts';
import { clientVersion } from '../core/AppConfig.ts';
import {
  LIVE_STATE_IDLE,
  LiveEventsCoordinator,
  LiveEventsSwitch,
  LiveInvalidation,
  LiveStreamCallbacks,
  LiveStreamOpenHandle,
  LiveStreamTransport,
  PHONE_POLL_INTERVAL_MS,
  TV_POLL_INTERVAL_MS,
  buildLiveEventHeaders,
} from '../core/LiveEvents.ts';
import { AccessTokenProvider, ActiveServerProvider } from './PlayarrClient';
import {
  StreamingHttpCallbacks,
  StreamingHttpHandle,
  openStreamingGetRequest,
} from './HttpTransport';

const STREAM_TIMEOUT_MS: number = 360000;

class EmptyStreamingHandle implements LiveStreamOpenHandle {
  cancel(): void {
  }
}

class WrappedStreamingHandle implements LiveStreamOpenHandle {
  private readonly handle: StreamingHttpHandle;

  constructor(handle: StreamingHttpHandle) {
    this.handle = handle;
  }

  cancel(): void {
    this.handle.cancel();
  }
}

class LiveEventsStreamCallbacks implements StreamingHttpCallbacks {
  private readonly callbacks: LiveStreamCallbacks;
  private readonly decoder: util.TextDecoder;

  constructor(callbacks: LiveStreamCallbacks, decoder: util.TextDecoder) {
    this.callbacks = callbacks;
    this.decoder = decoder;
  }

  onHeaders(status: number, contentType: string | null): void {
    this.callbacks.onOpen(status, contentType);
  }

  onChunk(bytes: ArrayBuffer): void {
    const text = this.decoder.decodeWithStream(new Uint8Array(bytes), { stream: true });
    if (text.length > 0) {
      this.callbacks.onChunk(text);
    }
  }

  onEnd(cleanClose: boolean): void {
    this.callbacks.onEnd(cleanClose);
  }
}

class LiveEventsStreamTransport implements LiveStreamTransport {
  private readonly serverProvider: ActiveServerProvider;
  private readonly tokenProvider: AccessTokenProvider;
  private readonly clientPlatform: string;
  private readonly decoder: util.TextDecoder;

  constructor(
    serverProvider: ActiveServerProvider,
    tokenProvider: AccessTokenProvider,
    clientPlatform: string,
    decoder: util.TextDecoder
  ) {
    this.serverProvider = serverProvider;
    this.tokenProvider = tokenProvider;
    this.clientPlatform = clientPlatform;
    this.decoder = decoder;
  }

  open(lastEventId: number | null, callbacks: LiveStreamCallbacks): LiveStreamOpenHandle {
    const baseUrl = this.serverProvider.getActiveBaseUrl();
    const token = this.tokenProvider.getAccessToken();
    if (baseUrl === null || baseUrl.length === 0 || token === null || token.length === 0) {
      callbacks.onEnd(false);
      return new EmptyStreamingHandle();
    }
    const url = absoluteUrl(baseUrl, liveEventsUrl());
    const baseHeaders = buildHeaders(this.clientPlatform, clientVersion, token);
    const headers = buildLiveEventHeaders(baseHeaders, lastEventId);

    const handle = openStreamingGetRequest(
      url,
      headers,
      STREAM_TIMEOUT_MS,
      new LiveEventsStreamCallbacks(callbacks, this.decoder)
    );
    return new WrappedStreamingHandle(handle);
  }
}

export class LiveEventsService implements LiveEventsSwitch {
  private readonly coordinator: LiveEventsCoordinator;
  private readonly stateListeners: ((state: string) => void)[] = [];
  private readonly invalidationListeners: ((items: LiveInvalidation[]) => void)[] = [];
  private readonly resyncListeners: (() => void)[] = [];
  private currentState: string = LIVE_STATE_IDLE;

  constructor(
    serverProvider: ActiveServerProvider,
    tokenProvider: AccessTokenProvider,
    clientPlatform: string,
    isTv: boolean
  ) {
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const transport: LiveStreamTransport = new LiveEventsStreamTransport(
      serverProvider,
      tokenProvider,
      clientPlatform,
      decoder
    );

    this.coordinator = new LiveEventsCoordinator({
      transport: transport,
      pollIntervalMs: isTv ? TV_POLL_INTERVAL_MS : PHONE_POLL_INTERVAL_MS,
      onState: (next: string): void => {
        this.currentState = next;
        for (let i = 0; i < this.stateListeners.length; i++) {
          this.stateListeners[i](next);
        }
      },
      onInvalidations: (items: LiveInvalidation[]): void => {
        for (let i = 0; i < this.invalidationListeners.length; i++) {
          this.invalidationListeners[i](items);
        }
      },
      onResync: (): void => {
        for (let i = 0; i < this.resyncListeners.length; i++) {
          this.resyncListeners[i]();
        }
      },
    });
  }

  public getState(): string {
    return this.currentState;
  }

  public setActive(active: boolean): void {
    this.coordinator.setActive(active);
  }

  public reset(): void {
    this.coordinator.reset();
  }

  public dispose(): void {
    this.coordinator.dispose();
  }

  public onState(listener: (state: string) => void): void {
    this.stateListeners.push(listener);
  }

  public onInvalidations(listener: (items: LiveInvalidation[]) => void): void {
    this.invalidationListeners.push(listener);
  }

  public onResync(listener: () => void): void {
    this.resyncListeners.push(listener);
  }
}
