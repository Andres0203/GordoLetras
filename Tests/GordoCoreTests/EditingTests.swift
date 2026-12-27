import XCTest
@testable import GordoCore

final class EditingTests: XCTestCase {
    func testMidnightAndStyle() throws {
        for rate in FrameRate.allCases {
            var s = Song(title: "Test", rate: rate, start: Timecode(frameNumber: -2, rate: rate))
            s.lines = [SongLine(time: s.start, text: "A B"), SongLine(time: s.absolute(8), text: "")]
            s.lines[0].style.bold = false
            s.lines[0].style.italic = true
            s.lines[0].style.rgb = 0x102030
            XCTAssertEqual(s.timeline().phrases.first?.style, s.lines[0].style)
            XCTAssertTrue(s.split(0, at: 1, frame: 3))
            XCTAssertFalse(s.move([0,1], by: 5))
            XCTAssertTrue(s.move([0,1], by: 2))
            XCTAssertEqual(s.frame(1), 5)
            XCTAssertEqual(s.lines[0].time, Timecode())
            XCTAssertTrue(s.join(0))
            XCTAssertEqual(try SongArchive.decode(SongArchive.encode([s])), [s])
            XCTAssertNil(s.timeline().index(at: 8 * rate.frameDuration))
        }
    }

    func testRejectLossyAndInvalidEdits() throws {
        var song = Song(title: "A", lines: [
            SongLine(time: Timecode(), text: "abc"),
            SongLine(time: Timecode(seconds: 1), text: "def")
        ])
        song.lines[1].style.uppercase = true
        let original = song
        XCTAssertFalse(song.join(0))
        XCTAssertFalse(song.move([0], by: -1))
        XCTAssertFalse(song.move([1], by: Int.max))
        XCTAssertFalse(song.split(0, at: 2, frame: 25))
        XCTAssertEqual(song, original)
        let show = ShowController()
        show.activate(song, at: 0)
        show.selectPhrase(1, at: 0)
        XCTAssertEqual(show.render(at: 0).text, "DEF")
        XCTAssertEqual(show.render(at: 0).style, original.lines[1].style)
        XCTAssertEqual(try SongArchive.decode(SongArchive.encode([song])).first, original)
    }

    func testLegacy() throws {
        let json = #"{"format":"gordoletras.songs","version":1,"songs":[{"id":"00000000-0000-0000-0000-000000000001","title":"A","frameRate":25,"start":"01:00:00:00","lines":[{"tc":"01:00:01:00","text":"A"}]}]}"#
        let song = try XCTUnwrap(SongArchive.decode(Data(json.utf8)).first)
        XCTAssertEqual(song.frame(0), 25)
        XCTAssertEqual(song.lines.first?.style, LineStyle())
    }
}
