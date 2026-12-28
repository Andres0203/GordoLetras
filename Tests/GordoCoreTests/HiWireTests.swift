import XCTest
@testable import GordoCore

/// The fixture is synthetic: scripts/make-hiwire-fixture.py.
final class HiWireTests: XCTestCase {
    private var fixture: URL {
        Bundle.module.url(forResource: "synthetic-hiwire", withExtension: "sqlite", subdirectory: "Fixtures")!
    }

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("hw-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testImportsIncompleteRecordsWithoutInventingTiming() throws {
        XCTAssertTrue(HiWireProject.isProject(fixture))
        let project = try HiWireProject(contentsOf: fixture)
        XCTAssertEqual(project.songs.count, 9)
        XCTAssertEqual(project.synced, 1)
        XCTAssertEqual(project.partial, 2)
        XCTAssertEqual(project.untimed, 6)

        let partial = project.songs[0]
        XCTAssertEqual(partial.title, "A  CON TIEMPOS")
        XCTAssertNil(partial.startTimecode)
        XCTAssertEqual(partial.rate, .fps30)
        XCTAssertEqual(partial.lines.filter(\.isTimed).map(\.time.description), ["00:20:00:18", "00:20:09:00", "00:20:13:10"])
        XCTAssertEqual(partial.lines.filter { !$0.isTimed }.map(\.text), ["sigue sin tiempo", "3:00 en punto", "final"])
        XCTAssertEqual(partial.lyricTiming, .partial)
        XCTAssertNil(SongRange(partial))
        XCTAssertEqual(try XCTUnwrap(partial.hiWireSource?.timelineArchive).isEmpty, false)

        let untimed = project.songs[1]
        XCTAssertNil(untimed.startTimecode)
        XCTAssertEqual(untimed.title, "B SIN TIEMPOS")
        XCTAssertEqual(untimed.lines.map(\.text), ["uno", "dos", "tres", "cuatro"])
        XCTAssertTrue(untimed.lines.allSatisfy { !$0.isTimed })
        XCTAssertEqual(untimed.lyricTiming, .none)

        XCTAssertFalse(project.songs[2].hasLyrics)
        XCTAssertEqual(project.songs[2].hiWireSource?.containsTimecodes, false)
        XCTAssertFalse(project.songs[3].hasLyrics)
        XCTAssertTrue(project.notes.contains { $0.contains("D DAÑADA") })
        XCTAssertFalse(project.songs[4].hasLyrics)
        XCTAssertEqual(project.songs[4].hiWireSource?.containsTimecodes, true)
        XCTAssertEqual(project.songs[5].lines.first?.time, Timecode())
        XCTAssertEqual(project.songs[5].lyricTiming, .complete)
        XCTAssertNil(project.songs[5].startTimecode)
        XCTAssertEqual(project.songs[6].lines.filter { !$0.isTimed }.map(\.text), ["Dos"])
        XCTAssertTrue(project.songs.allSatisfy { $0.problems().isEmpty })
        XCTAssertEqual(try SongArchive.decode(SongArchive.encode(project.songs)), project.songs)
    }

    func testReimportKeepsEditsAndMissingUUIDVersionsAcrossLibraryReload() throws {
        let first = try HiWireProject(contentsOf: fixture)
        let second = try HiWireProject(contentsOf: fixture)
        var library = SongLibrary(directory: directory)
        let plan = library.planHiWire(for: first.songs + second.songs)
        XCTAssertEqual(plan.new.count, 9)
        XCTAssertEqual(plan.unchanged, 9)
        for song in plan.new { try library.save(song) }

        var edited = library.songs[0]
        edited.title = "Nombre editado"
        edited.lines.removeLast()
        try library.save(edited)
        library = SongLibrary(directory: directory)
        let repeated = library.planHiWire(for: second.songs)
        XCTAssertTrue(repeated.new.isEmpty)
        XCTAssertEqual(repeated.unchanged, 9)
        XCTAssertEqual(library.song(edited.id), edited)
        XCTAssertEqual(library.songs.filter { $0.title == "H SIN UUID" }.count, 2)
    }

    func testNewSourceRevisionWithSameUUIDBecomesAnotherSong() throws {
        let project = try HiWireProject(contentsOf: fixture)
        var version = project.songs[0]
        let source = try XCTUnwrap(version.hiWireSource)
        version.hiWireSource = HiWireSource(sourceID: source.sourceID, row: nil, title: source.title,
                                           textArchive: Data("Revisión sintética".utf8),
                                           timelineArchive: source.timelineArchive, containsTimecodes: true)
        var library = SongLibrary(directory: directory)
        try library.save(project.songs[0])
        let versionID = try XCTUnwrap(library.planHiWire(for: [version]).new.first)
        XCTAssertNotEqual(versionID.id, project.songs[0].id)
        try library.save(versionID)
        XCTAssertEqual(library.songs.count, 2)
        XCTAssertTrue(library.planHiWire(for: [version]).new.isEmpty)
    }

    func testProtectsLegacyUUIDAndDoesNotMergeHomonyms() throws {
        let project = try HiWireProject(contentsOf: fixture)
        var library = SongLibrary(directory: directory)
        let imported = project.songs[0]
        let homonym = Song(title: imported.title)
        let legacy = Song(id: imported.id, title: "Nombre editado")
        try library.save(homonym)
        XCTAssertEqual(library.planHiWire(for: [imported]).new.count, 1)
        try library.save(legacy)
        let plan = library.planHiWire(for: [imported])
        XCTAssertEqual(plan.protectedLegacy, 1)
        XCTAssertTrue(plan.new.isEmpty)
        XCTAssertEqual(library.song(legacy.id), legacy)
    }

    func testAutomaticRangeRequiresIndependentStartAndCompleteLyrics() {
        var song = Song(title: "Ensayo", start: nil)
        song.lines = [
            SongLine(time: Timecode(minutes: 3), text: "Entrada"),
            SongLine(time: Timecode(minutes: 3, seconds: 7), text: "")
        ]
        XCTAssertEqual(song.start, Timecode(minutes: 3), "relative coordinates may use the first event")
        XCTAssertNil(SongRange(song))
        song.startTimecode = Timecode(minutes: 2, seconds: 59)
        XCTAssertNotNil(SongRange(song))
        var pending = SongLine(time: Timecode(), text: "Pendiente")
        pending.pendingTiming = true
        song.lines.insert(pending, at: 1)
        XCTAssertNil(SongRange(song))
        song.lines[1].time = Timecode(minutes: 3, seconds: 3)
        song.lines[1].pendingTiming = nil
        XCTAssertNotNil(SongRange(song))
    }

    func testOtherFilesAreRejected() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let text = directory.appendingPathComponent("a.hwp")
        try Data("no".utf8).write(to: text)
        XCTAssertFalse(HiWireProject.isProject(text))
        XCTAssertThrowsError(try HiWireProject(contentsOf: text))
    }
}
