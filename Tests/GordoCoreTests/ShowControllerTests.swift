import XCTest
@testable import GordoCore

final class ShowControllerTests: XCTestCase {
    func testPhraseSelectionBoundaries() {
        let timeline = PhraseTimeline.synthetic(count: 3)
        XCTAssertNil(timeline.index(at: 0))
        XCTAssertNil(timeline.index(at: 1.999))
        XCTAssertEqual(timeline.index(at: 2), 0)
        XCTAssertEqual(timeline.index(at: 5.499), 0)
        XCTAssertNil(timeline.index(at: 5.5))
        XCTAssertEqual(timeline.index(at: 6), 1)
        XCTAssertNil(timeline.index(at: 100))
        XCTAssertNil(timeline.index(at: -1))
        XCTAssertNil(PhraseTimeline(phrases: []).index(at: 0))
    }

    func testSimulationDrivesTimelineWithoutAudio() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.simulationStart(at: 0)
        XCTAssertNil(show.render(at: 1).phraseIndex)
        XCTAssertEqual(show.render(at: 2.1).phraseIndex, 0)
        show.simulationPause(at: 2.1)
        XCTAssertEqual(show.render(at: 60).phraseIndex, 0)
        show.simulationSeek(to: 10, at: 60)
        XCTAssertEqual(show.render(at: 60).phraseIndex, 2)
    }

    func testOriginOffset() {
        let show = ShowController()
        show.setOrigin(Timecode(hours: 1))
        show.setSource(.simulation, at: 0)
        show.simulationSeek(to: 6, at: 0)
        XCTAssertEqual(show.render(at: 0).phraseIndex, 1)
        XCTAssertEqual(show.render(at: 0).timecode, "01:00:06:00")
    }

    func testManualHasPriorityUntilExplicitResync() {
        var player = Player(show: ShowController())
        player.play(ltcSignal(from: Timecode(seconds: 2), frames: 25, rate: .fps25))
        player.show.nextPhrase(at: player.time)
        XCTAssertEqual(player.show.render(at: player.time).mode, .manual)
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 1)
        // New LTC, even a jump, does not move the manual selection.
        player.play(ltcSignal(from: Timecode(minutes: 5), frames: 25, rate: .fps25))
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 1)
        player.show.previousPhrase(at: player.time)
        player.show.previousPhrase(at: player.time)
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 0, "clamped")
        XCTAssertTrue(player.show.resync(at: player.time))
        XCTAssertEqual(player.show.render(at: player.time).mode, .automatic)
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 74)
    }

    func testPreviousInAGapReturnsToTheLastPhrase() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.simulationSeek(to: 9.7, at: 0) // after phrase 2, before phrase 3
        show.previousPhrase(at: 0)
        XCTAssertEqual(show.render(at: 0).phraseIndex, 1)
    }

    func testPickingAPhraseFromTheList() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.selectPhrase(5, at: 0)
        XCTAssertEqual(show.render(at: 0).phraseIndex, 5)
        XCTAssertEqual(show.render(at: 0).mode, .manual)
        show.selectPhrase(9_999, at: 0)
        show.selectPhrase(-1, at: 0)
        XCTAssertEqual(show.render(at: 0).phraseIndex, 5, "ignored")
        show.nextPhrase(at: 0)
        XCTAssertEqual(show.render(at: 0).phraseIndex, 6)
        XCTAssertTrue(show.resync(at: 0))
        XCTAssertEqual(show.render(at: 0).mode, .automatic)
    }

    func testResyncRefusedWithoutLiveSignal() {
        var player = Player(show: ShowController())
        player.show.nextPhrase(at: player.time)
        XCTAssertFalse(player.show.resync(at: player.time), "Waiting")
        player.play(ltcSignal(from: Timecode(seconds: 2), frames: 25, rate: .fps25))
        player.silence(1)
        XCTAssertFalse(player.show.resync(at: player.time), "Hold")
        XCTAssertEqual(player.show.render(at: player.time).mode, .manual)
        XCTAssertEqual(player.show.render(at: player.time).phraseIndex, 0)
    }

    func testFullBlackSurvivesModeChanges() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.setFullBlack(true, at: 0)
        show.nextPhrase(at: 0)
        XCTAssertTrue(show.resync(at: 0))
        XCTAssertTrue(show.render(at: 3).fullBlack)
        show.setFullBlack(false, at: 3)
        XCTAssertFalse(show.render(at: 3).fullBlack)
    }

    func testStageModesKeepTheCurrentPhraseAndRespectFullBlack() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.nextPhrase(at: 0)
        let lyrics = show.render(at: 0)
        XCTAssertTrue(lyrics.showsLyrics)

        show.setStageMode(.blankLyrics, at: 1)
        let blank = show.render(at: 1)
        XCTAssertFalse(blank.showsLyrics)
        XCTAssertTrue(blank.allowsTimecode)
        XCTAssertEqual(blank.phraseIndex, lyrics.phraseIndex)
        XCTAssertNotEqual(blank.outputKey(includingTimecode: false), lyrics.outputKey(includingTimecode: false))

        show.setStageMode(.standby, at: 2)
        let standby = show.render(at: 2)
        XCTAssertTrue(standby.showsStandby)
        XCTAssertFalse(standby.allowsTimecode)
        show.setFullBlack(true, at: 3)
        let black = show.render(at: 3)
        XCTAssertFalse(black.showsStandby)
        XCTAssertFalse(black.showsLyrics)
        XCTAssertFalse(black.allowsTimecode)

        show.setFullBlack(false, at: 4)
        XCTAssertTrue(show.render(at: 4).showsStandby)
        show.setStageMode(.lyrics, at: 5)
        XCTAssertEqual(show.render(at: 5).phraseIndex, lyrics.phraseIndex)
    }

    func testOnsetErrorIsRecordedAndExported() {
        let show = ShowController()
        show.setSource(.simulation, at: 0)
        show.simulationStart(at: 0)
        for tick in 0..<1200 { // 60 Hz for 20 s
            let time = Double(tick) / 60 + 0.003
            show.presented(show.render(at: time), at: time)
        }
        let onsets = show.logEntries.filter { $0.kind == "onset" }
        XCTAssertEqual(onsets.count, 4)
        XCTAssertTrue(onsets.allSatisfy { $0.errorMilliseconds! < 16.7 })
        let csv = show.exportCSV(metadata: [("app", "test")])
        XCTAssertTrue(csv.hasPrefix("# app: test\n"))
        XCTAssertTrue(csv.contains("time_s,kind,state,timecode,error_ms,detail"))
        XCTAssertTrue(csv.contains("onset_samples: 4"))
    }

    func testLogIsBounded() {
        var log = DiagnosticsLog(capacity: 3)
        for i in 0..<10 {
            log.append(.init(time: Double(i), kind: "k", state: "s", timecode: "", errorMilliseconds: Double(i), detail: ""))
        }
        XCTAssertEqual(log.entries.map(\.time), [7, 8, 9])
        XCTAssertEqual(log.discarded, 7)
        XCTAssertEqual(log.percentileError(0.95), 9.5)
    }

    func testCaptureSupervisorHandlesDeviceChanges() {
        let device = InputDeviceInfo(uid: "sg", name: "SoundGrid", inputChannels: 8,
                                     sampleRate: 48_000, bufferFrames: 128, latencyFrames: 32)
        let other = InputDeviceInfo(uid: "mic", name: "Built-in", inputChannels: 1,
                                    sampleRate: 48_000, bufferFrames: 512, latencyFrames: 0)
        var supervisor = CaptureSupervisor()
        supervisor.select(uid: "sg", channel: 3)
        XCTAssertEqual(supervisor.reconcile(devices: [device]), [.none])
        supervisor.setWanted(true)
        XCTAssertEqual(supervisor.reconcile(devices: [other, device]), [.start(device, channel: 3)])
        XCTAssertEqual(supervisor.reconcile(devices: [other, device]), [.none])
        XCTAssertEqual(supervisor.reconcile(devices: [other]), [.stop(reason: "device disconnected")],
                       "never falls back to another device")
        XCTAssertEqual(supervisor.reconcile(devices: [other, device]), [.start(device, channel: 3)])
        var faster = device
        faster.sampleRate = 96_000
        XCTAssertEqual(supervisor.reconcile(devices: [faster]),
                       [.stop(reason: "device or channel changed"), .start(faster, channel: 3)])
        supervisor.select(uid: "sg", channel: 20)
        XCTAssertEqual(supervisor.reconcile(devices: [faster]), [.stop(reason: "device or channel changed")])
        supervisor.setWanted(false)
        XCTAssertEqual(supervisor.reconcile(devices: [faster]), [.none])
    }

    func testOutputSupervisorRecoversOnlyTheSameDisplay() {
        var output = OutputSupervisor()
        XCTAssertEqual(output.screensChanged(available: ["a"]), .none)
        XCTAssertEqual(output.open(id: "hdmi", available: ["a", "hdmi"]), .show("hdmi"))
        XCTAssertEqual(output.screensChanged(available: ["a", "other"]), .hide)
        XCTAssertEqual(output.status, .disconnected)
        XCTAssertEqual(output.screensChanged(available: ["a", "hdmi"]), .show("hdmi"))
        XCTAssertEqual(output.status, .open)
        XCTAssertEqual(output.close(), .hide)
        XCTAssertEqual(output.screensChanged(available: ["a", "hdmi"]), .none)
    }
}

final class ShowClockTests: XCTestCase {
    func testCountdownUsesMonotonicTimeAndStopsAtZero() {
        var clock = ShowClock()
        clock.reset(mode: .remain, seconds: 65)
        XCTAssertEqual(ShowClock.label(clock.seconds(at: 0)), "00:01:05")
        clock.toggle(at: 10)
        clock.toggle(at: 20.5)
        XCTAssertEqual(clock.seconds(at: 100), 55)
        clock.toggle(at: 100)
        clock.stopAtEnd(at: 155)
        XCTAssertEqual(clock.seconds(at: 155), 0)
        XCTAssertFalse(clock.isRunning)
    }

    func testElapsedCanRestartAfterReset() {
        var clock = ShowClock()
        clock.toggle(at: 10)
        XCTAssertEqual(clock.seconds(at: 12.5), 2)
        clock.reset(mode: .elapsed, seconds: 50)
        XCTAssertFalse(clock.isRunning)
        XCTAssertEqual(clock.seconds(at: 40), 0)
    }
}
