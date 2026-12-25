import Foundation
import XCTest
@testable import PlayarrKit

final class AudioTrackLabelsTests: XCTestCase {
    func testDubReadsLikeWebAndAndroid() {
        let dub = PlaybackAudioTrackOption(
            id: "dubarr-1",
            streamIndex: 9,
            label: "Test Movie A (German dub)",
            language: "deu",
            codec: "ac3",
            codecLabel: nil,
            channels: 1,
            isDefault: false
        )
        XCTAssertEqual(AudioTrackLabels.audio(dub), "German \u{00B7} AC3 \u{00B7} Mono")
    }

    func testCodecLabelTakesPrecedenceOverRawCodec() {
        let track = PlaybackAudioTrackOption(
            id: "source-audio-1",
            streamIndex: 1,
            label: "deu",
            language: "deu",
            codec: "dts",
            codecLabel: "DTS-HD MA",
            channels: 6,
            isDefault: false
        )
        XCTAssertEqual(AudioTrackLabels.audio(track), "German \u{00B7} DTS-HD MA \u{00B7} 5.1")
    }

    func testDecodesDubTrackWithAndWithoutCodecLabel() throws {
        let json = """
        [
          {"id":"source-audio-1","stream_index":1,"label":"English","language":"eng","codec":"aac","codec_label":"AAC","channels":2,"is_default":true},
          {"id":"dubarr-2","stream_index":9,"label":"Test Movie A (German dub)","language":"deu","codec":"ac3","channels":1,"is_default":false}
        ]
        """
        let tracks = try JSONDecoder().decode([PlaybackAudioTrackOption].self, from: Data(json.utf8))
        XCTAssertEqual(tracks.count, 2)
        XCTAssertEqual(tracks[0].codecLabel, "AAC")
        XCTAssertNil(tracks[1].codecLabel)
        XCTAssertEqual(AudioTrackLabels.audio(tracks[1]), "German \u{00B7} AC3 \u{00B7} Mono")
    }

    func testFallbackWithoutLanguageOrCodec() {
        let bare = PlaybackAudioTrackOption(id: "bare", streamIndex: 10, label: "Unknown")
        XCTAssertEqual(AudioTrackLabels.audio(bare), "Unknown")
    }
}
