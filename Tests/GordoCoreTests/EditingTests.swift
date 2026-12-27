import XCTest
@testable import GordoCore

final class EditingTests: XCTestCase {
    func testMidnightAndStyle() throws {
        for rate in FrameRate.allCases {
            var s = Song(title: "Test", rate: rate, start: Timecode(frameNumber: -2, rate: rate))
            s.lines = [SongLine(time: s.start, text: "A B"), SongLine(time: s.absolute(8), text: "")]
            s.lines[0].style.bold = true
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

    func testLegacy() throws {
        let json = #"{"format":"gordoletras.songs","version":1,"songs":[{"id":"00000000-0000-0000-0000-000000000001","title":"A","frameRate":25,"start":"01:00:00:00","lines":[{"tc":"01:00:01:00","text":"A"}]}]}"#
        let song = try XCTUnwrap(SongArchive.decode(Data(json.utf8)).first)
        XCTAssertEqual(song.frame(0), 25)
        XCTAssertEqual(song.lines.first?.style, LineStyle())
    }
}
