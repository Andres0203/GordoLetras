import XCTest
@testable import GordoCore

final class DamagedSignalTests: XCTestCase {
    private func noise(_ seconds: Double, amplitude: Float = 0.4) -> [Float] {
        (0..<Int(seconds * 48_000)).map { ($0 / 700) % 2 == 0 ? amplitude : -amplitude }
    }

    private func locked() -> Player {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(), frames: 100, rate: .fps25))
        return player
    }

    private func seconds(_ player: Player) -> Double {
        let timecode = Timecode(player.show.render(at: player.time).timecode, rate: .fps25)!
        return Double(timecode.frameNumber(at: .fps25)) / 25
    }

    func testDamagedSignalKeepsRunningAndRecoversWithoutAJump() {
        var player = locked()
        var states: Set<SyncState> = []
        let show = player.show
        player.play(noise(9)) { states.insert(show.render(at: $0).syncState) }
        XCTAssertFalse(states.contains(.hold))
        XCTAssertEqual(seconds(player), 13, accuracy: 0.1)
        player.play(ltcSignal(from: Timecode(seconds: 13), frames: 50, rate: .fps25))
        XCTAssertEqual(player.state, .locked)
        XCTAssertEqual(player.show.snapshot(at: player.time).counters.jumps, 0)
    }

    func testAFewStaleFramesInDamagedAudioDoNotMoveTheShow() {
        var player = locked()
        player.play(noise(1))
        // Six coherent frames, 0.2 s behind where the show is.
        player.play(ltcSignal(from: Timecode(seconds: 4, frames: 20), frames: 6, rate: .fps25))
        player.play(noise(1))
        XCTAssertEqual(player.show.snapshot(at: player.time).counters.jumps, 0)
        XCTAssertEqual(seconds(player), 4 + 2 + 6.0 / 25, accuracy: 0.1)
    }

    func testARealShortJumpIsStillAccepted() {
        var player = locked()
        player.play(noise(1))
        player.play(ltcSignal(from: Timecode(seconds: 4, frames: 10), frames: 40, rate: .fps25))
        XCTAssertEqual(player.state, .locked)
        XCTAssertEqual(player.show.snapshot(at: player.time).counters.jumps, 1)
    }

    func testStopsAfterTheLimit() {
        var player = locked()
        player.play(noise(20))
        XCTAssertEqual(player.state, .hold)
        XCTAssertEqual(seconds(player), 16, accuracy: 0.3, "4 s of timecode plus 12 s")
    }

    func testSilenceStillHoldsAtOnce() {
        var player = locked()
        player.silence(2)
        XCTAssertEqual(player.state, .hold)
        XCTAssertEqual(seconds(player), 4.2, accuracy: 0.1)
    }

    func testSilenceAfterDamageHoldsWhereItWas() {
        var player = locked()
        player.play(noise(5))
        player.silence(2)
        XCTAssertEqual(player.state, .hold)
        XCTAssertEqual(seconds(player), 9.2, accuracy: 0.15, "never jumps back")
    }

    func testFaintNoiseAfterStopIsNotASignal() {
        var player = locked()
        player.play(noise(2, amplitude: 0.02))
        XCTAssertEqual(player.state, .hold)
    }

    func testCanBeTurnedOff() {
        var player = locked()
        player.show.setDamagedSignal(seconds: 0, at: player.time)
        player.play(noise(2))
        XCTAssertEqual(player.state, .hold)
    }
}
