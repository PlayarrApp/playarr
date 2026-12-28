// entry/src/test/TrackLabels.test.ts: core/TrackLabels.ts against web lib/trackLabels.ts.
import { test } from "node:test";
import { strict as assert } from "node:assert";

import { activeAudioLabel, activeAudioTrack, audioTrackLabel, audioCodecName, channelLayoutLabel, trackLanguageName, trackTitle } from "../main/ets/core/TrackLabels";

test("dub track reads like the web and Android clients", () => {
  assert.equal(
    audioTrackLabel({
      id: "dubarr-1",
      stream_index: 9,
      label: "Test Movie A (German dub)",
      language: "deu",
      codec: "ac3",
      codec_label: null,
      channels: 1,
      is_default: false,
    }),
    "German · AC3 · Mono"
  );
});

test("codec_label takes precedence over raw codec", () => {
  assert.equal(
    audioTrackLabel({
      id: "source-audio-1",
      stream_index: 1,
      label: "deu",
      language: "deu",
      codec: "dts",
      codec_label: "DTS-HD MA",
      channels: 6,
      is_default: false,
    }),
    "German · DTS-HD MA · 5.1"
  );
});

test("bibliographic and unknown language codes, codecs, and channel layouts", () => {
  assert.equal(trackLanguageName("fre"), "French");
  assert.equal(trackLanguageName("ger"), "German");
  assert.equal(trackLanguageName("und"), null);
  assert.equal(trackLanguageName("zzz"), "zzz");
  assert.equal(audioCodecName("eac3"), "E-AC3");
  assert.equal(audioCodecName("truehd"), "TrueHD");
  assert.equal(audioCodecName("pcm_s16le"), "PCM");
  assert.equal(channelLayoutLabel(2), "Stereo");
  assert.equal(channelLayoutLabel(8), "7.1");
  assert.equal(channelLayoutLabel(10), "10 ch");
  assert.equal(channelLayoutLabel(0), null);
});

test("bare track falls back to server label", () => {
  assert.equal(
    audioTrackLabel({
      id: "bare",
      stream_index: 10,
      label: "Unknown",
      language: null,
      codec: null,
      codec_label: null,
      channels: null,
      is_default: false,
    }),
    "Unknown"
  );
});

test("the server's composed label of an untitled audio track is not repeated", () => {
  assert.equal(
    audioTrackLabel({
      id: "untitled-20",
      stream_index: 1,
      label: "eng · AAC 2.0",
      language: "eng",
      codec: "aac",
      codec_label: "AAC",
      channels: 2,
      is_default: false,
    }),
    "English · AAC · Stereo"
  );
  assert.equal(
    audioTrackLabel({
      id: "untitled-nolang",
      stream_index: 2,
      label: "AAC 1.0",
      language: null,
      codec: "aac",
      codec_label: "AAC",
      channels: 1,
      is_default: false,
    }),
    "AAC · Mono"
  );
  assert.equal(
    audioTrackLabel({
      id: "commentary",
      stream_index: 3,
      label: "eng · Commentary",
      language: "eng",
      codec: "aac",
      codec_label: "AAC",
      channels: 2,
      is_default: false,
    }),
    "English · eng · Commentary · AAC · Stereo"
  );
  assert.equal(
    audioTrackLabel({
      id: "normal",
      stream_index: 4,
      label: "Commentary",
      language: "eng",
      codec: "ac3",
      codec_label: null,
      channels: 2,
      is_default: false,
    }),
    "English · Commentary · AC3 · Stereo"
  );
  assert.equal(trackTitle("eng · SDH", "eng", "English"), "eng · SDH");
});

test("the audio button names the selected track, else the first, and is empty without audio", () => {
  const track = (id: string, language: string) => ({
    id, stream_index: 1, label: "", language, codec: "aac", codec_label: null, channels: 2, is_default: false,
  });
  const tracks = [track("a", "eng"), track("b", "deu")];
  assert.equal(activeAudioTrack(tracks, "b")?.id, "b");
  assert.equal(activeAudioTrack(tracks, null)?.id, "a");
  assert.equal(activeAudioLabel([tracks[0]], null), audioTrackLabel(tracks[0]));
  assert.equal(activeAudioLabel([], null), "");
});
