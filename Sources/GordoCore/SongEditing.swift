import Foundation

public struct LineStyle: Codable, Equatable, Sendable {
    public var bold = false
    public var italic = false
    public var uppercase = false
    public var size = 28
    public var rgb = 0xffffff
    public init() {}
}

public extension Song {
    func frame(_ index: Int) -> Int {
        let delta = lines[index].time.frameNumber(at: rate) - start.frameNumber(at: rate)
        return (delta + rate.framesPerDay) % rate.framesPerDay
    }

    func absolute(_ frame: Int) -> Timecode {
        Timecode(frameNumber: start.frameNumber(at: rate) + frame, rate: rate)
    }

    // Commit all selected offsets together, never crossing a neighbouring cue.
    mutating func move(_ selection: Set<Int>, by delta: Int) -> Bool {
        let limit = rate.framesPerDay / 2
        guard delta.magnitude < UInt(limit), !selection.isEmpty,
              selection.allSatisfy(lines.indices.contains) else { return false }
        var candidate = self
        for i in selection {
            let target = frame(i) + delta
            guard (0..<limit).contains(target) else { return false }
            candidate.lines[i].time = absolute(target)
        }
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }

    mutating func split(_ i: Int, at character: Int, frame target: Int) -> Bool {
        guard lines.indices.contains(i), character > 0, character < lines[i].text.count,
              (0..<rate.framesPerDay / 2).contains(target) else { return false }
        var candidate = self
        var right = lines[i]
        right.time = absolute(target)
        right.text = String(right.text.dropFirst(character)).trimmingCharacters(in: .whitespacesAndNewlines)
        let left = String(lines[i].text.prefix(character)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !left.isEmpty, !right.isBlank else { return false }
        candidate.lines[i].text = left
        candidate.lines.insert(right, at: i + 1)
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }

    mutating func join(_ i: Int) -> Bool {
        guard lines.indices.contains(i), lines.indices.contains(i + 1),
              !lines[i].isBlank, !lines[i + 1].isBlank,
              lines[i].style == lines[i + 1].style else { return false }
        let combined = lines[i].text + "\n" + lines[i + 1].text
        guard SongText.isStorable(combined) else { return false }
        lines[i].text = combined
        lines.remove(at: i + 1)
        return true
    }
}
