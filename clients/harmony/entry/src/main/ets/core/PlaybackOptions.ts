// core/PlaybackOptions.ts
//
// The optional negotiation parameters and the one rule for a renegotiation (seek, audio pick, quality pick).
// No ArkUI, no @kit./@ohos. imports.

import { ORIGINAL_QUALITY } from './PlayerDefaults';

/**
 * Optional caller-supplied query params layered on top of the fixed
 * capability string every negotiation call sends (brief 4.10). All five are
 * omitted from the request entirely when left `undefined`, so the server's
 * own defaults (e.g. `profile: "h264-720p-4mbps"`) apply. Supplying
 * `audioStreamIndex` FORCES a fresh transcode server-side; this file passes
 * it through as given and does not second-guess that choice.
 */
export interface PlaybackNegotiationOptions {
  startPositionMs?: number;
  profile?: string;
  forceTranscode?: boolean;
  audioStreamIndex?: number;
  ignoreSavedPreferences?: boolean;
}

/**
 * Options for renegotiating the current file from `startPositionMs`. The viewer's quality and audio pick must be sent every
 * time: an in-player pick is not saved on the server, so leaving one out silently drops it. "original" is sent as no profile.
 */
export function renegotiationOptions(
  startPositionMs: number,
  qualityId: string,
  audioStreamIndex: number | null
): PlaybackNegotiationOptions {
  const options: PlaybackNegotiationOptions = { startPositionMs: startPositionMs };
  if (qualityId !== ORIGINAL_QUALITY) {
    options.profile = qualityId;
  }
  if (audioStreamIndex !== null) {
    options.audioStreamIndex = audioStreamIndex;
  }
  return options;
}
