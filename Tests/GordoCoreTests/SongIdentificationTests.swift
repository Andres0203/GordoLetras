import XCTest
@testable import GordoCore

final class SongIdentificationTests: XCTestCase {
    private func song(_ title: String, from start: Int, to end: Int, rate: FrameRate = .fps25) -> Song {
        Song(title: title, rate: rate, start: Timecode(seconds: Double(start), rate: rate), lines: [
            SongLine(time: Timecode(seconds: Double(start + 1), rate: rate), text: "\(title) uno"),
            SongLine(time: Timecode(seconds: Double(start + 3), rate: rate), text: "\(title) dos"),
            SongLine(time: Timecode(seconds: Double(end), rate: rate), text: "")
        ])
    }

    private func damagedSignal(_ seconds: Int) -> [Float] {
        (0..<(seconds * 48_000)).map { ($0 / 700) % 2 == 0 ? 0.4 : -0.4 }
    }

    private func play(_ seconds: Int, into player: inout Player, rate: FrameRate = .fps25) {
        player.play(ltcSignal(from: Timecode(seconds: Double(seconds), rate: rate), frames: rate.rawValue, rate: rate))
    }

    func testUnorderedSongsAndConfirmedJumpsInBothDirections() {
        let early = song("A", from: 60, to: 70)
        let late = song("B", from: 120, to: 130)
        let show = ShowController()
        show.setRepertoire([late, early])
        var player = Player(show: show)
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .waiting)

        play(61, into: &player)
        let first = show.snapshot(at: player.time)
        XCTAssertEqual(first.song?.id, early.id)
        XCTAssertEqual(first.render.text, "A uno")
        XCTAssertEqual(first.phrases.map(\.text), ["A uno", "A dos"])

        // One frame of a jump is insufficient to switch the show.
        player.play(ltcSignal(from: Timecode(minutes: 2, seconds: 1), frames: 1, rate: .fps25))
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .unique(early.id))
        play(121, into: &player)
        let second = show.snapshot(at: player.time)
        XCTAssertEqual(second.song?.id, late.id)
        XCTAssertEqual(second.render.text, "B uno")
        XCTAssertEqual(second.render.phraseIndex, first.render.phraseIndex)
        XCTAssertNotEqual(second.render.outputKey(includingTimecode: false), first.render.outputKey(includingTimecode: false))
        XCTAssertEqual(second.songJumps, 1)

        play(64, into: &player)
        XCTAssertEqual(show.render(at: player.time).text, "A dos")
        XCTAssertEqual(show.snapshot(at: player.time).songJumps, 2)
    }

    func testOverlapRequiresManualChoiceAndResyncDoesNotPickACandidate() {
        let a = song("A", from: 60, to: 72)
        let b = song("B", from: 64, to: 78)
        let show = ShowController()
        show.setRepertoire([b, a])
        var player = Player(show: show)
        play(61, into: &player)
        let aRevision = show.render(at: player.time).contentRevision

        play(68, into: &player)
        let overlap = show.snapshot(at: player.time)
        XCTAssertEqual(overlap.songMatch, .ambiguous([b.id, a.id]))
        XCTAssertEqual(overlap.render.syncState, .locked)
        XCTAssertNil(overlap.song)
        XCTAssertEqual(overlap.render.text, "")
        show.nextPhrase(at: player.time)
        show.selectPhrase(0, revision: aRevision, at: player.time)
        XCTAssertEqual(show.render(at: player.time).mode, .automatic)

        show.selectSong(b.id, at: player.time)
        XCTAssertEqual(show.render(at: player.time).text, "B dos")
        XCTAssertEqual(show.render(at: player.time).mode, .manual)
        XCTAssertTrue(show.resync(at: player.time))
        XCTAssertNil(show.snapshot(at: player.time).song)
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .ambiguous([b.id, a.id]))
        play(73, into: &player)
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .unique(b.id))
    }

    func testManualClickAndArrowSurviveLTCJumpsAndResyncUsesLatestSong() {
        let a = song("A", from: 60, to: 70)
        let b = song("B", from: 120, to: 130)
        let otherRate = song("30 fps", from: 120, to: 130, rate: .fps30)
        let show = ShowController()
        show.setRepertoire([otherRate, a, b])
        var player = Player(show: show)
        play(61, into: &player)
        show.selectPhrase(1, revision: show.render(at: player.time).contentRevision, at: player.time)
        play(121, into: &player)
        XCTAssertEqual(show.render(at: player.time).text, "A dos")
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .unique(b.id))
        show.previousPhrase(at: player.time)
        XCTAssertEqual(show.render(at: player.time).text, "A uno")

        show.selectSong(otherRate.id, at: player.time)
        XCTAssertEqual(show.render(at: player.time).text, "30 fps uno")
        XCTAssertEqual(player.state, .locked)
        XCTAssertTrue(show.resync(at: player.time))
        XCTAssertEqual(show.render(at: player.time).text, "B uno")
        XCTAssertEqual(show.render(at: player.time).mode, .automatic)
        XCTAssertEqual(show.snapshot(at: player.time).song?.id, b.id)
    }

    func testValidTimeOutsideRangesIsDistinctFromSilenceAndRecovery() {
        let a = song("A", from: 60, to: 70)
        let b = song("B", from: 120, to: 130)
        let show = ShowController()
        show.setRepertoire([a, b])
        var player = Player(show: show)
        play(90, into: &player)
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .outsideRanges)
        XCTAssertEqual(player.state, .locked)
        XCTAssertEqual(show.snapshot(at: player.time).counters.dropouts, 0)

        play(61, into: &player)
        player.silence(0.1)
        XCTAssertEqual(player.state, .freewheel)
        XCTAssertEqual(show.snapshot(at: player.time).song?.id, a.id)
        player.silence(1)
        let held = show.snapshot(at: player.time)
        XCTAssertEqual(held.render.syncState, .hold)
        XCTAssertEqual(held.render.text, "A uno")
        XCTAssertEqual(held.song?.id, a.id)

        show.nextPhrase(at: player.time)
        XCTAssertFalse(show.resync(at: player.time))
        play(121, into: &player)
        XCTAssertEqual(show.render(at: player.time).text, "A dos")
        XCTAssertTrue(show.resync(at: player.time))
        XCTAssertEqual(show.render(at: player.time).text, "B uno")
    }

    func testDamagedSignalContinuesThroughBoundaryAndRecovers() {
        let a = song("A", from: 60, to: 65)
        let b = song("B", from: 65, to: 76)
        let show = ShowController()
        show.setRepertoire([b, a])
        var player = Player(show: show)
        play(63, into: &player)
        XCTAssertEqual(show.render(at: player.time).text, "A dos")

        player.play(damagedSignal(5))
        XCTAssertEqual(player.state, .freewheel)
        XCTAssertEqual(show.render(at: player.time).text, "B dos")
        play(69, into: &player)
        XCTAssertEqual(player.state, .locked)
        XCTAssertEqual(show.render(at: player.time).text, "B dos")
        XCTAssertEqual(show.snapshot(at: player.time).songJumps, 0, "continuous boundary crossing")
    }

    func testJumpBackAfterFreewheelUsesTheSongActuallyOnStage() {
        let a = song("A", from: 60, to: 65)
        let b = song("B", from: 65, to: 76)
        let show = ShowController()
        show.setRepertoire([b, a])
        var player = Player(show: show)
        play(63, into: &player)
        player.play(damagedSignal(5))
        XCTAssertEqual(show.snapshot(at: player.time).song?.id, b.id)

        play(61, into: &player)
        XCTAssertEqual(show.snapshot(at: player.time).song?.id, a.id)
        XCTAssertEqual(show.snapshot(at: player.time).songJumps, 1)
    }

    func testIncompleteOrEmptySongIsOnlyManuallySelectable() {
        var incomplete = song("Incompleta", from: 60, to: 70)
        incomplete.lines.removeLast()
        let empty = Song(title: "Vacía", start: incomplete.start)
        var invalid = song("Inválida", from: 60, to: 70)
        invalid.lines[0].time.frames = 90
        let show = ShowController()
        show.setRepertoire([empty, incomplete, invalid])
        var player = Player(show: show)
        play(61, into: &player)
        XCTAssertEqual(show.snapshot(at: player.time).songMatch, .outsideRanges)

        show.selectSong(incomplete.id, at: player.time)
        XCTAssertEqual(show.render(at: player.time).text, "Incompleta uno")
        for song in [empty, invalid] {
            show.selectSong(song.id, at: player.time)
            show.nextPhrase(at: player.time)
            XCTAssertEqual(show.snapshot(at: player.time).song?.id, song.id)
            XCTAssertNil(show.render(at: player.time).phraseIndex)
        }
    }

    func testRangeIncludesLeadInAndExcludesFinalBlankAcrossMidnight() throws {
        let midnight = song("Medianoche", from: 86_397, to: 2)
        let range = try XCTUnwrap(SongRange(midnight))
        func frame(_ seconds: Double) -> Int {
            Timecode(seconds: seconds, rate: .fps25).frameNumber(at: .fps25)
        }

        XCTAssertFalse(range.contains(frame: frame(86_396.96)))
        XCTAssertTrue(range.contains(frame: frame(86_397)))
        XCTAssertTrue(range.contains(frame: frame(86_399.96)))
        XCTAssertTrue(range.contains(frame: frame(0)))
        XCTAssertTrue(range.contains(frame: frame(1.96)))
        XCTAssertFalse(range.contains(frame: frame(2)))

        let following = try XCTUnwrap(SongRange(song("Siguiente", from: 2, to: 10)))
        XCTAssertTrue(following.contains(frame: frame(2)))
    }

    func testManualSelectionKeepsItsSavedVersionAndRejectsStaleRowClicks() {
        let a = song("A", from: 60, to: 70)
        var updated = a
        updated.lines[0].text = "A editada"
        let show = ShowController()
        show.setRepertoire([a])
        var player = Player(show: show)
        play(61, into: &player)
        let oldRevision = show.render(at: player.time).contentRevision
        show.selectSong(a.id, at: player.time)
        show.setRepertoire([updated])
        XCTAssertEqual(show.render(at: player.time).text, "A uno")
        XCTAssertTrue(show.resync(at: player.time))
        XCTAssertEqual(show.render(at: player.time).text, "A editada")
        show.selectPhrase(1, revision: oldRevision, at: player.time)
        XCTAssertEqual(show.render(at: player.time).mode, .automatic)
    }
}
