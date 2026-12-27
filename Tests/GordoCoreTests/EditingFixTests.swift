import XCTest
@testable import GordoCore

final class EditingFixTests: XCTestCase {
    private func song() -> Song {
        Song(title: "A", lines: [
            SongLine(time: Timecode(), text: "uno "),
            SongLine(time: Timecode(seconds: 4), text: "  dos\n\ntres  ")
        ])
    }

    func testStraySpacesNeverBlockEditing() {
        XCTAssertFalse(song().problems().isEmpty)
        XCTAssertTrue(song().normalized().problems().isEmpty)
        XCTAssertEqual(song().normalized().lines.map(\.text), ["uno", "dos\ntres"])

        var moved = song()
        XCTAssertTrue(moved.move([1], by: 2))
        var inserted = song()
        XCTAssertEqual(inserted.insert("nueva", atFrame: 25), 1)
        XCTAssertEqual(inserted.lines.map(\.text), ["uno", "nueva", "dos\ntres"])
        var split = song()
        XCTAssertTrue(split.split(1, at: 3, frame: 150))
        XCTAssertEqual(split.lines.map(\.text), ["uno", "dos", "tres"])
        var joined = song()
        XCTAssertTrue(joined.join(0))
        XCTAssertEqual(joined.lines.map(\.text), ["uno\ndos\ntres"])
    }

    func testInsertOnATakenFrameAndProblemNumbers() {
        var s = song()
        XCTAssertEqual(s.insert("", atFrame: 0), 1)
        XCTAssertEqual(s.frame(1), 50)
        XCTAssertEqual(s.insert("", atFrame: 100), 3)
        XCTAssertEqual(s.frame(3), 150)
        s.lines[2].text = "a\n00:00:01:00"
        XCTAssertNil(s.insert("x", atFrame: 10))
        XCTAssertTrue(s.problemDescriptions().first?.hasPrefix("Frase 3 · ") ?? false)
    }

    func testTypingIsOneUndoStep() {
        var history = EditHistory<String>()
        var text = ""
        var time = 0.0
        for character in "una frase larga" {
            let old = text
            text.append(character)
            history.record(old, key: "text-0", at: time)
            time += 0.2
        }
        XCTAssertEqual(history.previous, [""])
        history.record(text, key: "text-0", at: time + 5) // after a pause
        XCTAssertEqual(history.previous.count, 2)
        history.record(text, key: nil, at: time + 5)
        history.record(text, key: nil, at: time + 5)
        XCTAssertEqual(history.previous.count, 4)
        XCTAssertNotNil(history.undo(from: text))
        history.record("x", key: "text-0", at: time + 5)
        XCTAssertEqual(history.previous.last, "x", "after undo a new step starts")
        XCTAssertNil(history.redo(from: text))
    }

    func testEditKeys() {
        let old = song().lines
        var new = old
        new[0].text = "unos"
        XCTAssertEqual(new.editKey(from: old), "text-0")
        new = old
        new[0].style.rgb = 1
        new[1].style.rgb = 1
        XCTAssertEqual(new.editKey(from: old), "colour-0,1")
        new = old
        new[1].style.size = 40
        XCTAssertEqual(new.editKey(from: old), "size-1")
        new[1].style.bold = false
        XCTAssertNil(new.editKey(from: old))
        new = old
        new[0].time = Timecode(frames: 1)
        XCTAssertNil(new.editKey(from: old))
        XCTAssertNil(Array(old.dropLast()).editKey(from: old))
    }

    func testTextFit() {
        XCTAssertEqual(TextFit.size(requested: 90) { $0 <= 100 }, 90)
        XCTAssertEqual(TextFit.size(requested: 600) { $0 <= 100 }, 100, accuracy: 0.5)
        XCTAssertLessThanOrEqual(TextFit.size(requested: 600) { $0 <= 100 }, 100)
    }
}
