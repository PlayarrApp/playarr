import {
  advertiseFireTvCapabilities,
  FireTvRemoteTargetHost,
  parseHandoffOffer,
  supportsRemoteRole,
  type RemoteTargetClient,
} from './capabilities';

describe('Fire TV remote capabilities and target host', () => {
  it('advertises only honoured roles and hides unsupported ones', () => {
    expect(
      advertiseFireTvCapabilities({
        canNavigate: true,
        canText: false,
        canControlPlayback: true,
        canHandOff: false,
      })
    ).toEqual(['navigate', 'playback']);

    const empty = advertiseFireTvCapabilities({
      canNavigate: false,
      canText: false,
      canControlPlayback: false,
      canHandOff: false,
    });
    expect(empty).toEqual([]);
    expect(supportsRemoteRole(empty, 'input')).toBe(false);
    expect(supportsRemoteRole(['navigate'], 'navigate')).toBe(true);
  });

  it('parses valid handoff offers and rejects malformed payloads', () => {
    expect(parseHandoffOffer({})).toBeNull();
    expect(
      parseHandoffOffer({
        handoff_id: 'h-1',
        media_file_id: 'm-1',
        work_id: 'w-1',
        snapshot: {position_ms: 4200, paused: true, audio_language: 'eng'},
        expires_ms: 99999,
      })
    ).toEqual({
      handoffId: 'h-1',
      mediaFileId: 'm-1',
      workId: 'w-1',
      positionMs: 4200,
      paused: true,
      audioLanguage: 'eng',
      subtitleLanguage: undefined,
      expiresMs: 99999,
    });
  });

  it('acks unsupported commands and handoff offers honestly', async () => {
    const acks: Array<{eventId: string; status: string; detail?: string}> = [];
    const client: RemoteTargetClient = {
      registerRemoteTarget: async () => undefined,
      pollRemoteInbox: async () => ({events: [], next: 0}),
      ackRemoteEvent: async (eventId, status, detail) => {
        acks.push({eventId, status, detail});
      },
      ackRemoteHandoff: async () => undefined,
    };

    const host = new FireTvRemoteTargetHost(
      client,
      {
        onPairingRequest: () => undefined,
        onPairingRevoked: () => undefined,
        execute: async () => ({status: 'ok'}),
      },
      ['navigate']
    );

    await host.handle({
      id: 'e-1',
      seq: 1,
      kind: 'command',
      payload: {kind: 'input', args: {input_id: 'hdmi-1'}},
    });
    await host.handle({
      id: 'e-2',
      seq: 2,
      kind: 'handoff_offer',
      payload: {handoff_id: 'h-1', media_file_id: 'm-1'},
    });
    await host.handle({
      id: 'e-3',
      seq: 3,
      kind: 'command',
      payload: {kind: 'navigate', args: {key: 'up'}},
    });

    expect(acks).toEqual([
      {eventId: 'e-1', status: 'unsupported', detail: 'capability not available'},
      {eventId: 'e-2', status: 'unsupported', detail: 'handoff not supported'},
      {eventId: 'e-3', status: 'ok', detail: undefined},
    ]);
  });
});
