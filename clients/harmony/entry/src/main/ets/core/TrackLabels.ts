/**
 * Human labels for audio tracks, shared in shape with the web (`lib/trackLabels.ts`)
 * and Android (`PlayarrTrackLabels.kt`) clients: language name, distinguishing title,
 * codec label (preferring the server's `codec_label`), and channel layout joined with " · ".
 *
 * Plain ArkTS-compatible TypeScript with zero `@kit.*`/`@ohos.*` imports so it runs
 * under both HarmonyOS and `node --test`.
 */

import type { AudioTrack } from './Types/Playback.ts';

const SEPARATOR: string = ' \u00B7 ';

const LANGUAGE_NAMES: Record<string, string> = {
  eng: 'English',
  en: 'English',
  spa: 'Spanish',
  es: 'Spanish',
  fra: 'French',
  fre: 'French',
  fr: 'French',
  deu: 'German',
  ger: 'German',
  de: 'German',
  ita: 'Italian',
  it: 'Italian',
  por: 'Portuguese',
  pt: 'Portuguese',
  jpn: 'Japanese',
  ja: 'Japanese',
  kor: 'Korean',
  ko: 'Korean',
  zho: 'Chinese',
  chi: 'Chinese',
  zh: 'Chinese',
  hin: 'Hindi',
  hi: 'Hindi',
  ara: 'Arabic',
  ar: 'Arabic',
  tha: 'Thai',
  th: 'Thai',
  rus: 'Russian',
  ru: 'Russian',
  nld: 'Dutch',
  dut: 'Dutch',
  nl: 'Dutch',
  swe: 'Swedish',
  sv: 'Swedish',
  nor: 'Norwegian',
  no: 'Norwegian',
  dan: 'Danish',
  da: 'Danish',
  fin: 'Finnish',
  fi: 'Finnish',
  pol: 'Polish',
  pl: 'Polish',
  tur: 'Turkish',
  tr: 'Turkish',
  heb: 'Hebrew',
  he: 'Hebrew',
  ell: 'Greek',
  gre: 'Greek',
  el: 'Greek',
  ces: 'Czech',
  cze: 'Czech',
  cs: 'Czech',
  hun: 'Hungarian',
  hu: 'Hungarian',
  ron: 'Romanian',
  rum: 'Romanian',
  ro: 'Romanian',
  ukr: 'Ukrainian',
  uk: 'Ukrainian',
  vie: 'Vietnamese',
  vi: 'Vietnamese',
  ind: 'Indonesian',
  id: 'Indonesian',
};

const GENERIC_TRACK_TITLE: RegExp = /^(audio|subtitles?)\s*\d+$/;

export function trackLanguageName(code?: string | null): string | null {
  if (code === undefined || code === null) {
    return null;
  }
  const trimmed: string = code.trim().toLowerCase();
  if (trimmed.length === 0 || trimmed === 'und') {
    return null;
  }
  const mapped: string | undefined = LANGUAGE_NAMES[trimmed];
  return mapped !== undefined ? mapped : trimmed;
}

export function trackTitle(label: string, code?: string | null, languageName?: string | null): string | null {
  const trimmed: string = label.trim();
  if (trimmed.length === 0) {
    return null;
  }
  const normalised: string = trimmed.toLowerCase();
  if (code !== undefined && code !== null && normalised === code.trim().toLowerCase()) {
    return null;
  }
  if (languageName !== undefined && languageName !== null && normalised.indexOf(languageName.toLowerCase()) >= 0) {
    return null;
  }
  if (GENERIC_TRACK_TITLE.test(normalised)) {
    return null;
  }
  return trimmed;
}

export function audioCodecName(codec?: string | null): string | null {
  if (codec === undefined || codec === null) {
    return null;
  }
  const value: string = codec.trim().toLowerCase();
  if (value.length === 0) {
    return null;
  }
  if (value.indexOf('pcm') === 0) {
    return 'PCM';
  }
  switch (value) {
    case 'ac3':
      return 'AC3';
    case 'eac3':
      return 'E-AC3';
    case 'truehd':
      return 'TrueHD';
    case 'opus':
      return 'Opus';
    case 'vorbis':
      return 'Vorbis';
    default:
      return value.toUpperCase();
  }
}

export function channelLayoutLabel(channels?: number | null): string | null {
  if (channels === undefined || channels === null || channels <= 0) {
    return null;
  }
  switch (channels) {
    case 1:
      return 'Mono';
    case 2:
      return 'Stereo';
    case 3:
      return '2.1';
    case 4:
      return '4.0';
    case 5:
      return '5.0';
    case 6:
      return '5.1';
    case 7:
      return '6.1';
    case 8:
      return '7.1';
    default:
      return String(channels) + ' ch';
  }
}

/** The track the audio button names, as on web: the selected one, otherwise the first. `null` only when there is no audio track. */
export function activeAudioTrack(tracks: AudioTrack[], selectedId: string | null): AudioTrack | null {
  for (const track of tracks) {
    if (track.id === selectedId) {
      return track;
    }
  }
  return tracks.length > 0 ? tracks[0] : null;
}

/** The audio button's text: the active track's label, or `''` (a disabled button) when the title has no audio track. */
export function activeAudioLabel(tracks: AudioTrack[], selectedId: string | null): string {
  const track: AudioTrack | null = activeAudioTrack(tracks, selectedId);
  return track !== null ? audioTrackLabel(track) : '';
}

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/**
 * An untitled audio track's label is composed by the server: "eng · AAC 1.0", or "AAC 1.0" without a language.
 * Every part of it is shown already. Only that exact shape counts, so a real title such as "eng · Commentary" is kept.
 */
export function isComposedAudioLabel(track: AudioTrack): boolean {
  const refined: string | null =
    track.codec_label !== undefined && track.codec_label !== null && track.codec_label.trim().length > 0
      ? track.codec_label.trim()
      : null;
  const codec: string | null = refined !== null ? refined : audioCodecName(track.codec);
  if (codec === null) {
    return false;
  }
  const code: string = track.language !== undefined && track.language !== null ? track.language.trim() : '';
  const prefix: string = code + SEPARATOR;
  const raw: string = track.label.trim();
  const detail: string =
    code.length > 0 && raw.toLowerCase().indexOf(prefix.toLowerCase()) === 0 ? raw.slice(prefix.length) : raw;
  return new RegExp('^' + escapeRegExp(codec) + '( \\d+(\\.\\d+)+)?$', 'i').test(detail);
}

export function audioTrackLabel(track: AudioTrack): string {
  const language: string | null = trackLanguageName(track.language);
  const title: string | null = isComposedAudioLabel(track) ? null : trackTitle(track.label, track.language, language);
  const refined: string | null =
    track.codec_label !== undefined && track.codec_label !== null && track.codec_label.trim().length > 0
      ? track.codec_label.trim()
      : null;
  const codec: string | null = refined !== null ? refined : audioCodecName(track.codec);
  const layout: string | null = channelLayoutLabel(track.channels);
  const parts: string[] = [];
  if (language !== null) {
    parts.push(language);
  }
  if (title !== null) {
    parts.push(title);
  }
  if (codec !== null) {
    parts.push(codec);
  }
  if (layout !== null) {
    parts.push(layout);
  }
  return parts.length > 0 ? parts.join(SEPARATOR) : track.label;
}
