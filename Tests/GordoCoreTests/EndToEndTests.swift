import XCTest
@testable import GordoCore

/// Synthetic audio through decoder, state machine and operator logic.
final class EndToEndTests: XCTestCase {
    func testAcquisitionLossAndRecoveryWithin250ms() {
        for rate in FrameRate.allCases {
            for block in [64, 256, 1024, 2048] {
                var player = Player(show: ShowController(), block: block, rate: rate)
                let signal = ltcSignal(from: Timecode(seconds: 10), frames: rate.rawValue * 2, rate: rate)
                let show = player.show
                var began = player.time
                var lockedAt: Double?
                let watch: (Double) -> Void = { time in
                    if lockedAt == nil, show.render(at: time).syncState == .locked { lockedAt = time }
                }
                // Start mid-frame, the usual case on stage.
                player.play(Array(signal.dropFirst(777)), observe: watch)
                XCTAssertNotNil(lockedAt, "\(rate) block \(block)")
                XCTAssertLessThanOrEqual(lockedAt! - began, 0.25, "acquisition \(rate) block \(block)")
                XCTAssertEqual(player.state, .locked)

                player.silence(1)
                XCTAssertEqual(player.state, .hold)

                began = player.time
                lockedAt = nil
                player.play(ltcSignal(from: Timecode(seconds: 40), frames: rate.rawValue, rate: rate), observe: watch)
                XCTAssertNotNil(lockedAt)
                XCTAssertLessThanOrEqual(lockedAt! - began, 0.25, "recovery \(rate) block \(block)")
            }
        }
    }

    func testContinuousSignalStaysLockedAndAccurate() {
        for rate in FrameRate.allCases {
            var player = Player(show: ShowController(), block: 512, rate: rate)
            let start = player.time
            var worst = 0.0
            var lockLost = false
            var everLocked = false
            let show = player.show
            player.play(ltcSignal(from: Timecode(seconds: 0), frames: rate.rawValue * 30, rate: rate)) { time in
                let state = show.render(at: time)
                if state.syncState == .locked { everLocked = true } else if everLocked { lockLost = true }
                guard state.syncState == .locked, let tc = Timecode(state.timecode, rate: rate) else { return }
                let shown = Double(tc.frameNumber(at: rate)) * rate.frameDuration
                worst = max(worst, abs(shown - (time - start)))
            }
            XCTAssertTrue(everLocked)
            XCTAssertFalse(lockLost)
            XCTAssertLessThanOrEqual(worst, rate.frameDuration * 1.01)
            XCTAssertEqual(player.show.snapshot(at: player.time).measuredFPS!, Double(rate.rawValue), accuracy: 0.05)
        }
    }

    func testTimeJumpMovesToNewPhrase() {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(seconds: 2), frames: 25, rate: .fps25))
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 0)
        player.play(ltcSignal(from: Timecode(minutes: 1, seconds: 2), frames: 25, rate: .fps25))
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 15)
        XCTAssertEqual(player.show.snapshot(at: player.time).counters.jumps, 1)
    }

    func testDeviceRestartRequiresReacquisition() {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(seconds: 2), frames: 25, rate: .fps25))
        player.show.inputStopped(reason: "device disconnected", at: player.time)
        XCTAssertEqual(player.state, .hold)
        player.show.inputStarted(sampleRate: 96_000, bufferFrames: 512, at: player.time)
        var second = Player(show: player.show, sampleRate: 96_000, block: 512, start: player.time)
        second.play(ltcSignal(from: Timecode(seconds: 20), frames: 25, rate: .fps25, sampleRate: 96_000))
        XCTAssertEqual(second.state, .locked)
    }

    func testInputLatencyIsCompensated() {
        var plain = Player(show: ShowController())
        var trimmed = Player(show: ShowController())
        trimmed.show.setLatency(deviceInput: 0.03, inputTrim: 0.05)
        let signal = ltcSignal(from: Timecode(seconds: 0), frames: 50, rate: .fps25)
        plain.play(signal)
        trimmed.play(signal)
        let a = Timecode(plain.show.render(at: plain.time).timecode, rate: .fps25)!
        let b = Timecode(trimmed.show.render(at: trimmed.time).timecode, rate: .fps25)!
        XCTAssertEqual(b.frameNumber(at: .fps25) - a.frameNumber(at: .fps25), 2)
    }
}
