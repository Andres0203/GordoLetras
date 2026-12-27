import XCTest
@testable import GordoCore

final class InputRecorderTests: XCTestCase {
    /// Loud audio that is not timecode.
    private func noise(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * 48_000)).map { ($0 / 700) % 2 == 0 ? 0.4 : -0.4 }
    }

    private func locked() -> Player {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(), frames: 200, rate: .fps25))
        return player
    }

    func testUndecodableAudioIsRecordedOnceWithWhatCameBefore() {
        var player = locked()
        player.play(noise(20))
        let captures = player.show.takeCaptures()
        XCTAssertEqual(captures.count, 1)
        let capture = captures[0]
        // About 5 s before the failure and 15 s after it.
        XCTAssertEqual(Double(capture.sampleCount) / capture.sampleRate, 20, accuracy: 1)
        XCTAssertEqual(capture.blocks.first?.state, .locked)
        XCTAssertEqual(capture.blocks.last?.state, .hold)
        XCTAssertEqual(capture.wav().count, 44 + capture.sampleCount * 4)
        XCTAssertEqual(capture.blockList().split(separator: "\n").count, capture.blocks.count + 1)
        player.play(noise(20))
        XCTAssertEqual(player.show.takeCaptures().count, 0, "one per failure")
    }

    func testStoppingTheInputKeepsTheCaptureInProgress() {
        var player = locked()
        player.play(noise(3))
        player.show.inputStopped(reason: "test", at: player.time)
        XCTAssertEqual(player.show.takeCaptures().count, 1)
    }

    func testSilenceAndShortLossesAreNotRecorded() {
        var player = locked()
        player.silence(10)
        player.play(ltcSignal(from: Timecode(minutes: 1), frames: 50, rate: .fps25))
        player.play(noise(0.8))
        player.play(ltcSignal(from: Timecode(minutes: 2), frames: 50, rate: .fps25))
        player.silence(3)
        player.show.inputStopped(reason: "test", at: player.time)
        XCTAssertEqual(player.show.takeCaptures().count, 0)
    }
}
