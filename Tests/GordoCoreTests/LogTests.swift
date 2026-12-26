import XCTest
@testable import GordoCore

final class LogTests: XCTestCase {
    private func entries(_ show: ShowController, _ kind: String) -> [String] {
        show.logEntries.filter { $0.kind == kind }.map(\.detail)
    }

    func testContinuousAudioHasNoGapsAndReportsStatus() {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(), frames: 300, rate: .fps25))
        XCTAssertEqual(entries(player.show, "gap"), [])
        XCTAssertEqual(entries(player.show, "status").count, 1)
    }

    func testTimingGapsSilenceAndReturnAreLogged() {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(), frames: 25, rate: .fps25))
        player.time += 0.05
        player.play(ltcSignal(from: Timecode(seconds: 1), frames: 25, rate: .fps25))
        XCTAssertEqual(entries(player.show, "gap"), ["audio timing off by 50.0 ms (total 1)"])
        player.silence(1)
        player.play(ltcSignal(from: Timecode(seconds: 5), frames: 25, rate: .fps25))
        let signal = entries(player.show, "signal")
        XCTAssertEqual(signal.count, 2)
        XCTAssertEqual(signal.first, "input silent")
        XCTAssertTrue(player.show.exportCSV(metadata: []).contains("# audio_timing_gaps: 1\n"))
    }

    func testClockColumnIsOptional() {
        let show = ShowController()
        show.note("test", "x", at: 1)
        let csv = show.exportCSV(metadata: []) { _ in "12:00:00.000" }
        XCTAssertTrue(csv.contains("detail,clock\n"))
        XCTAssertTrue(csv.contains("\"x\",12:00:00.000\n"))
    }

    func testNetworkChangesReportLinkAndNewErrors() {
        let before = [NetworkInterface(name: "en5", isActive: true, megabits: 1000, inputErrors: 2)]
        XCTAssertEqual(NetworkInterface.changes(from: before, to: before), [])
        var after = before
        after[0].inputErrors = 7
        after[0].isActive = false
        let changes = NetworkInterface.changes(from: before, to: after)
        XCTAssertEqual(changes.count, 2)
        XCTAssertTrue(changes.contains("en5: +5 errores de entrada"))
        XCTAssertEqual(NetworkInterface.changes(from: before, to: []), ["desaparece en5"])
    }

    func testDeviceChanges() {
        let device = InputDeviceInfo(uid: "sg", name: "SoundGrid", inputChannels: 8,
                                     sampleRate: 48_000, bufferFrames: 128, latencyFrames: 32)
        var faster = device
        faster.sampleRate = 96_000
        XCTAssertEqual(InputDeviceInfo.changes(from: [device], to: [device]), [])
        XCTAssertTrue(InputDeviceInfo.changes(from: [device], to: [faster])[0].hasPrefix("cambia SoundGrid"))
        XCTAssertEqual(InputDeviceInfo.changes(from: [device], to: []), ["desaparece SoundGrid"])
    }
}
