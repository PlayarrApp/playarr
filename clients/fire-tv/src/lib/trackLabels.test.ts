import {audioCodecName, audioTrackLabel, trackTitle} from './trackLabels';

describe('trackLabels', () => {
  it('joins language, title, codec and channels like the web', () => {
    expect(audioTrackLabel({label: 'Commentary', language: 'eng', codec: 'AC3', channels: 2})).toBe('English · Commentary · AC3 · Stereo');
    expect(audioTrackLabel({label: 'eng · Commentary', language: 'eng', codec: 'AAC', channels: 2})).toBe('English · eng · Commentary · AAC · Stereo');
    expect(trackTitle('eng · SDH', 'eng', 'English')).toBe('eng · SDH');
  });
  it('does not repeat the server composed label of an untitled audio track', () => {
    expect(audioTrackLabel({label: 'eng · TrueHD Atmos 7.1', language: 'eng', codec: 'TrueHD Atmos', channels: 8})).toBe('English · TrueHD Atmos · 7.1');
    expect(audioTrackLabel({label: 'eng · AAC 2.0', language: 'eng', codec: 'AAC', channels: 2})).toBe('English · AAC · Stereo');
    expect(audioTrackLabel({label: 'AAC 1.0', language: null, codec: 'AAC', channels: 1})).toBe('AAC · Mono');
  });
  it('drops a title that only repeats the language and a generic Audio n', () => {
    expect(audioTrackLabel({label: 'English', language: 'eng', codec: 'AAC', channels: 2})).toBe('English · AAC · Stereo');
    expect(audioTrackLabel({label: 'Audio 2', language: 'deu', channels: 6})).toBe('German · 5.1');
  });
  it('names raw codecs', () => {
    expect(audioCodecName('eac3')).toBe('E-AC3');
    expect(audioCodecName('pcm_s16le')).toBe('PCM');
  });
});
