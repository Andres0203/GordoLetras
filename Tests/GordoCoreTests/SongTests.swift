import XCTest
@testable import GordoCore

/// All titles and lyrics here are synthetic.
private let start = Timecode(hours: 1)

private func parse(_ text: String, rate: FrameRate = .fps25, start: Timecode = start) throws -> Song {
    try SongText.parse(text, into: Song(title: "Prueba", rate: rate, start: start))
}

private func problemLines(_ text: String, file: StaticString = #filePath, line: UInt = #line) -> [Int] {
    do {
        _ = try parse(text)
        XCTFail("expected a failure", file: file, line: line)
        return []
    } catch {
        return (error as? SongText.Failure)?.problems.map(\.line) ?? []
    }
}

final class SongTextTests: XCTestCase {
    func testParsesPhrasesContinuationsAndBlanks() throws {
        let song = try parse("\u{FEFF}01:00:02:00 uno\r\nsegunda línea\r\n\r\n01:00:04:00\t dos \n01:00:05:00\n1:00:06:00\ntres\n")
        XCTAssertEqual(song.lines.map(\.text), ["uno\nsegunda línea", "dos", "", "tres"])
        XCTAssertEqual(song.lines[3].time, Timecode(hours: 1, seconds: 6))
        XCTAssertEqual(try parse(SongText.format(song.lines)).lines, song.lines, "round trip")
        XCTAssertEqual(try parse("").lines, [])
    }

    func testBadInputIsReportedByLineAndNeverBecomesLyrics() {
        XCTAssertEqual(problemLines("intro\n01:00:01:00 a"), [1])
        for bad in ["01:00:1:00 x", "01:00:02 x", "01:00:02;00 x", "01:00:02:25 x", "01.00.02.00 x",
                    "01 : 00:02:00 x", "01:00:02:00x", "01:61:00:00 x"] {
            XCTAssertEqual(problemLines("01:00:01:00 a\n\(bad)\ncontinuación"), [2], bad)
        }
        XCTAssertEqual(problemLines("01:00:02:00 a\n01:00:02:00 b"), [2], "duplicate")
        XCTAssertEqual(problemLines("01:00:03:00 a\n01:00:02:00 b"), [2], "out of order")
        XCTAssertEqual(problemLines("00:59:59:00 a\n01:00:02:00 b"), [1], "before the start")
    }

    func testNumbersThatAreNotTimecodesAreText() throws {
        XCTAssertEqual(try parse("01:00:01:00 a\n1.000 veces\n2 x 2").lines[0].text, "a\n1.000 veces\n2 x 2")
    }

    func testRateDecidesWhichFramesExist() throws {
        XCTAssertNoThrow(try parse("01:00:02:29 a", rate: .fps30))
        XCTAssertThrowsError(try parse("01:00:02:29 a", rate: .fps25))
    }

    func testTimelineAcrossMidnight() throws {
        let midnight = Timecode(hours: 23, minutes: 59, seconds: 58)
        let timeline = try parse("23:59:59:00 a\n00:00:01:00 b\n00:00:02:00", start: midnight).timeline()
        XCTAssertEqual(timeline.phrases.map(\.start), [1, 3])
        XCTAssertEqual(timeline.phrases.map(\.end), [3, 4])
        XCTAssertNil(timeline.index(at: 4))
    }

    func testLastPhraseStaysWithoutABlank() throws {
        XCTAssertEqual(try parse("01:00:01:00 a").timeline().index(at: 3600), 0)
    }

    func testSyntheticSongMatchesTheSyntheticTimeline() {
        for rate in FrameRate.allCases {
            let song = Song.synthetic(rate: rate)
            XCTAssertEqual(song.problems(), [])
            let phrases = song.timeline().phrases
            XCTAssertEqual(phrases.count, 900)
            for (phrase, expected) in zip(phrases, PhraseTimeline.synthetic().phrases) {
                XCTAssertEqual(phrase.start, expected.start)
                XCTAssertEqual(phrase.text, expected.text)
                XCTAssertEqual(phrase.end, expected.end, accuracy: rate.frameDuration, "whole frames")
            }
        }
    }
}

final class SongLibraryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gordoletras-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func song(_ title: String = "Prueba") throws -> Song {
        var song = try parse("01:00:01:00 uno\n01:00:02:00 dos")
        song.id = UUID()
        song.title = title
        return song
    }

    private func file(_ song: Song, _ suffix: String = "json") -> URL {
        directory.appendingPathComponent("\(song.id.uuidString).\(suffix)")
    }

    private func damage(_ url: URL) throws { try Data("{ truncated".utf8).write(to: url) }

    func testSongsPersistRenameAndDelete() throws {
        var library = SongLibrary(directory: directory)
        XCTAssertEqual(library.songs, [])
        var first = try song("B")
        let second = try song("A")
        try library.save(first)
        try library.save(second)
        XCTAssertEqual(SongLibrary(directory: directory).songs, [second, first], "sorted by title")

        first.title = "0 renombrada"
        try library.save(first)
        XCTAssertEqual(SongLibrary(directory: directory).songs, [first, second])

        try library.delete(first.id)
        let reopened = SongLibrary(directory: directory)
        XCTAssertEqual(reopened.songs, [second])
        XCTAssertEqual(reopened.warnings, [], "a deleted song does not come back from its backup")
    }

    func testInvalidSongIsNotWritten() throws {
        var library = SongLibrary(directory: directory)
        var bad = try song()
        bad.title = "  "
        XCTAssertThrowsError(try library.save(bad))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file(bad).path))
    }

    func testDamagedFileIsRecoveredFromThePreviousVersion() throws {
        var library = SongLibrary(directory: directory)
        var edited = try song()
        let original = edited
        let other = try song("Otra")
        try library.save(edited)
        try library.save(other)
        edited.title = "Editada"
        try library.save(edited)
        try damage(file(edited))

        let reopened = SongLibrary(directory: directory)
        XCTAssertEqual(reopened.song(edited.id), original)
        XCTAssertEqual(reopened.song(other.id), other)
        XCTAssertEqual(reopened.warnings.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(edited, "json.damaged").path))
        XCTAssertEqual(SongLibrary(directory: directory).warnings, [], "repaired")
    }

    func testNewSongAlreadyHasABackupAndMissingFileIsRestored() throws {
        var library = SongLibrary(directory: directory)
        let only = try song()
        try library.save(only)
        try FileManager.default.removeItem(at: file(only))
        XCTAssertEqual(SongLibrary(directory: directory).songs, [only])
    }

    func testBothCopiesDamagedSkipsOnlyThatSongAndTouchesNothing() throws {
        var library = SongLibrary(directory: directory)
        let lost = try song("Perdida"), kept = try song("Sana")
        try library.save(lost)
        try library.save(kept)
        try damage(file(lost))
        try damage(file(lost, "json.bak"))
        try Data("x".utf8).write(to: directory.appendingPathComponent("ajeno.json"))

        let reopened = SongLibrary(directory: directory)
        XCTAssertEqual(reopened.songs, [kept])
        XCTAssertEqual(reopened.warnings.count, 1)
        XCTAssertEqual(try String(contentsOf: file(lost)), "{ truncated")
    }

    func testSavingNeverReplacesAGoodBackupWithADamagedFile() throws {
        var library = SongLibrary(directory: directory)
        var edited = try song()
        try library.save(edited)
        try damage(file(edited))
        edited.title = "Nueva"
        try library.save(edited)
        XCTAssertEqual(try SongArchive.decode(Data(contentsOf: file(edited, "json.bak"))).first?.title, "Prueba")
    }

    func testFileFromANewerVersionIsLeftUntouched() throws {
        var library = SongLibrary(directory: directory)
        let future = try song()
        try library.save(future)
        let text = #"{"format":"gordoletras.songs","version":99,"songs":[]}"#
        try Data(text.utf8).write(to: file(future))

        let reopened = SongLibrary(directory: directory)
        XCTAssertEqual(reopened.songs, [])
        XCTAssertEqual(reopened.warnings.count, 1)
        XCTAssertEqual(try String(contentsOf: file(future)), text)
    }

    func testUnusableDirectoryStillOpens() throws {
        try Data().write(to: directory)
        let library = SongLibrary(directory: directory)
        XCTAssertEqual(library.songs, [])
        XCTAssertEqual(library.warnings.count, 1)
    }

    func testExportAndImport() throws {
        var library = SongLibrary(directory: directory)
        let first = try song("Uno"), second = try song("Dos")
        try library.save(first)
        try library.save(second)
        let data = try library.export([first.id, second.id])

        var other = SongLibrary(directory: directory.appendingPathComponent("otra"))
        XCTAssertEqual(try other.importSongs(from: data).count, 2)
        XCTAssertEqual(other.songs, [second, first])

        let copies = try library.importSongs(from: data)
        XCTAssertEqual(library.songs.count, 4, "never overwrites")
        XCTAssertFalse(copies.contains { $0.id == first.id || $0.id == second.id })
    }

    func testImportIsAllOrNothing() throws {
        var library = SongLibrary(directory: directory)
        let good = try song("Uno")
        var bad = try song("Dos")
        bad.lines.reverse()
        let data = try SongArchive.encode([good, bad])
        XCTAssertThrowsError(try library.importSongs(from: data))
        XCTAssertThrowsError(try library.importSongs(from: Data("no".utf8)))
        XCTAssertThrowsError(try library.importSongs(from: Data(count: SongLibrary.maximumImportBytes + 1)))
        XCTAssertEqual(SongLibrary(directory: directory).songs, [])
    }
}

final class SongActivationTests: XCTestCase {
    func testActivationLoadsTheSongAndReturnsToAutomatic() throws {
        let show = ShowController(timeline: PhraseTimeline(phrases: []))
        show.setSource(.simulation, at: 0)
        show.setFullBlack(true, at: 0)
        let song = try parse("01:00:01:00 uno\n01:00:03:00 dos")
        show.activate(song, at: 0)
        show.simulationStart(at: 0)
        XCTAssertNil(show.render(at: 0.5).phraseIndex)
        XCTAssertEqual(show.render(at: 1.5).text, "uno")
        XCTAssertEqual(show.render(at: 1.5).timecode, "01:00:01:12")
        XCTAssertTrue(show.render(at: 1.5).fullBlack, "activation never lifts Full Black")

        show.nextPhrase(at: 1.5)
        show.activate(song, at: 1.5)
        XCTAssertEqual(show.render(at: 1.5).mode, .automatic)

        show.activate(nil, at: 2)
        XCTAssertEqual(show.render(at: 2).text, "")
    }

    func testChangingSongRedrawsTheSamePhraseNumber() throws {
        let show = ShowController(timeline: PhraseTimeline(phrases: []))
        show.setSource(.simulation, at: 0)
        show.activate(try parse("01:00:00:00 uno"), at: 0)
        let before = show.render(at: 0)
        show.activate(try parse("01:00:00:00 otro"), at: 0)
        let after = show.render(at: 0)
        XCTAssertEqual(before.phraseIndex, after.phraseIndex)
        XCTAssertNotEqual(before.outputKey(includingTimecode: false), after.outputKey(includingTimecode: false))
    }

    func testSongFollowsLTCAtItsOwnRate() throws {
        let show = ShowController()
        var player = Player(show: show)
        let song = try parse("01:00:00:15 uno", rate: .fps30)
        show.activate(song, at: player.time)
        XCTAssertEqual(player.state, .waiting, "a rate change resets the synchronisation")
        show.inputStarted(sampleRate: 48_000, bufferFrames: 256, at: player.time)
        player.play(ltcSignal(from: start, frames: 30, rate: .fps30))
        XCTAssertEqual(player.state, .locked)
        XCTAssertEqual(show.render(at: player.time).text, "uno")
    }
}
