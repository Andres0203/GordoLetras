import XCTest
@testable import GordoCore

final class SessionFileTests: XCTestCase {
    private func song(_ title: String) -> Song {
        Song(title: title, lines: [SongLine(time: Timecode(seconds: 1, rate: .fps25), text: "Frase sintética")])
    }

    func testRoundTripKeepsIdentifiersAndSettingTypes() throws {
        let songs = [song("Uno"), song("Dos")]
        let session = SessionFile(songs: songs, settings: ["channel": 3, "freewheel": 250.0, "visible": true,
                                                           "showTriggers": Data([1, 2, 3]), "name": "Ensayo"],
                                  standbyImage: Data([9]))
        let read = try SessionFile(data: session.encoded())
        XCTAssertEqual(read.songs, songs)
        XCTAssertEqual(read.settings["channel"] as? Int, 3)
        XCTAssertEqual(read.settings["freewheel"] as? Double, 250)
        XCTAssertEqual(read.settings["visible"] as? Bool, true)
        XCTAssertEqual(read.settings["showTriggers"] as? Data, Data([1, 2, 3]))
        XCTAssertEqual(read.settings["name"] as? String, "Ensayo")
        XCTAssertEqual(read.standbyImage, Data([9]))
    }

    func testOtherFilesAndNewerVersionsAreRefused() throws {
        XCTAssertThrowsError(try SessionFile(data: Data("no es una sesión".utf8)))
        let newer = try PropertyListSerialization.data(
            fromPropertyList: ["format": "gordoletras.session", "version": 2], format: .binary, options: 0)
        XCTAssertThrowsError(try SessionFile(data: newer)) {
            XCTAssertEqual($0 as? SessionFile.Failure, .newerVersion(2))
        }
    }

    func testReplacingTheLibraryKeepsIdentifiersAndRemovesTheRest() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var library = SongLibrary(directory: directory)
        let old = song("Anterior")
        var kept = song("Se queda")
        try library.save(old)
        try library.save(kept)
        kept.title = "Cambiada"
        let added = song("Nueva")
        try library.replaceAll([kept, added])
        XCTAssertEqual(Set(library.songs.map(\.id)), [kept.id, added.id])
        let reopened = SongLibrary(directory: directory)
        XCTAssertEqual(Set(reopened.songs.map(\.title)), ["Cambiada", "Nueva"])
        XCTAssertTrue(reopened.warnings.isEmpty)
    }
}
