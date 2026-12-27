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

    func testReadsTimedUntimedAndEmptySongs() throws {
        XCTAssertTrue(HiWireProject.isProject(fixture))
        let project = try HiWireProject(contentsOf: fixture)
        XCTAssertEqual(project.songs.map(\.title), ["A CON TIEMPOS", "B SIN TIEMPOS (sin tiempos)", "C VACIA (sin tiempos)"])
        XCTAssertEqual(project.synced, 1)
        XCTAssertEqual(project.untimed, 2)
        XCTAssertEqual(project.notes.count, 1, "the damaged song is reported")

        let timed = project.songs[0]
        XCTAssertEqual(timed.id.uuidString, "11111111-1111-1111-1111-111111111111")
        XCTAssertEqual(timed.rate, .fps30)
        XCTAssertEqual(timed.start, Timecode(minutes: 20))
        XCTAssertEqual(timed.lines.map(\.time.description), ["00:20:00:18", "00:20:09:00", "00:20:13:10", "00:20:16:00"])
        // A continuation that looks like a timecode is joined to the row before.
        XCTAssertEqual(timed.lines.map(\.text), ["título", "primera línea ñ\nsigue sin tiempo", "segunda 3:00 en punto", "final"])

        XCTAssertEqual(project.songs[1].lines.map(\.text), ["uno\ndos", "tres", "cuatro"])
        XCTAssertEqual(project.songs[1].start, Timecode(hours: 23))
        XCTAssertTrue(project.songs.allSatisfy { $0.problems().isEmpty })
    }

    func testReimportingUpdatesInsteadOfDuplicating() throws {
        let project = try HiWireProject(contentsOf: fixture)
        var library = SongLibrary(directory: directory)
        var plan = library.plan(for: project.songs)
        XCTAssertEqual(plan.new.count, 3)
        for song in plan.new { try library.save(song) }

        plan = library.plan(for: project.songs)
        XCTAssertEqual(plan.new.count + plan.changed.count, 0)
        XCTAssertEqual(plan.unchanged, 3)

        var edited = library.songs[0]
        edited.lines.removeLast()
        try library.save(edited)
        XCTAssertEqual(library.plan(for: project.songs).changed.map(\.id), [edited.id])
    }

    func testASongWithAnotherIdentifierIsMatchedByTitle() throws {
        let project = try HiWireProject(contentsOf: fixture)
        var library = SongLibrary(directory: directory)
        var earlier = project.songs[0]
        earlier.id = UUID()
        try library.save(earlier)
        let plan = library.plan(for: project.songs)
        XCTAssertEqual(plan.unchanged, 1)
        XCTAssertEqual(plan.new.count, 2)
    }

    func testOtherFilesAreRejected() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let text = directory.appendingPathComponent("a.hwp")
        try Data("no".utf8).write(to: text)
        XCTAssertFalse(HiWireProject.isProject(text))
        XCTAssertThrowsError(try HiWireProject(contentsOf: text))
    }
}
