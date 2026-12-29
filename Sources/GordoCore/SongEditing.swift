import Foundation

public struct LineStyle: Codable, Equatable, Sendable {
    public var bold = true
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

    /// Trims what a text field leaves behind (outer spaces, empty rows) so that
    /// it never blocks saving or editing. The number of lines does not change.
    func normalized() -> Song {
        var song = self
        song.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        song.lines.removeAll { !$0.isTimed && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        for i in song.lines.indices where song.lines[i].localFormat == nil {
            song.lines[i].text = song.lines[i].text
                .replacingOccurrences(of: "\u{FEFF}", with: "")
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }
        return song
    }

    /// Problems worded with the number of the phrase that causes them.
    func problemDescriptions() -> [String] {
        problems().map { problem in
            (problem.line.map { "Frase \($0 + 1) · " } ?? "") + problem.reason
        }
    }

    /// Compensates song events while retaining an existing identification range.
    mutating func offsetEvents(by delta: Int) -> Bool {
        let limit = rate.framesPerDay / 2
        guard delta.magnitude < UInt(limit) else { return false }
        var candidate = self
        if let range = SongRange(self) {
            var boundaries = timing ?? SongTiming()
            boundaries.identificationStart = range.start
            boundaries.identificationEnd = range.end
            candidate.timing = boundaries
        }
        for i in lines.indices where lines[i].isTimed {
            let target = frame(i) + delta
            guard (0..<limit).contains(target) else { return false }
            candidate.lines[i].time = absolute(target)
            if let end = lines[i].gapEnd {
                let frame = (end.frameNumber(at: rate) - start.frameNumber(at: rate) + rate.framesPerDay)
                    % rate.framesPerDay + delta
                guard (0..<limit).contains(frame) else { return false }
                candidate.lines[i].gapEnd = absolute(frame)
            }
        }
        for i in cues.indices {
            let start = cues[i].startFrame + delta
            let end = cues[i].endFrame + delta
            guard start >= 0, end <= limit else { return false }
            candidate.cues[i].startFrame = start
            candidate.cues[i].endFrame = end
        }
        if let end = timing?.lyricsEnd {
            let relative = (end.frameNumber(at: rate) - start.frameNumber(at: rate) + rate.framesPerDay)
                % rate.framesPerDay + delta
            guard (0..<limit).contains(relative) else { return false }
            candidate.timing?.lyricsEnd = absolute(relative)
        }
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }

    /// Inserts at `cursor`, or halfway to the next line when that frame is taken
    /// (two seconds later after the last one). Returns the new index.
    mutating func insert(_ text: String, atFrame cursor: Int) -> Int? {
        var candidate = normalized()
        let position = candidate.lines.indices.first { candidate.frame($0) > cursor } ?? candidate.lines.count
        var target = cursor
        if position > 0, candidate.frame(position - 1) == cursor {
            target = position == candidate.lines.count
                ? cursor + rate.rawValue * 2 : (cursor + candidate.frame(position)) / 2
        }
        guard (0..<rate.framesPerDay / 2).contains(target) else { return nil }
        candidate.lines.insert(SongLine(time: candidate.absolute(target), text: text), at: position)
        guard candidate.problems().isEmpty else { return nil }
        self = candidate
        return position
    }

    // Commit all selected offsets together, never crossing a neighbouring cue.
    mutating func move(_ selection: Set<Int>, by delta: Int) -> Bool {
        let limit = rate.framesPerDay / 2
        guard delta.magnitude < UInt(limit), !selection.isEmpty,
              selection.allSatisfy(lines.indices.contains) else { return false }
        var candidate = normalized()
        for i in selection {
            let target = frame(i) + delta
            guard (0..<limit).contains(target) else { return false }
            candidate.lines[i].time = absolute(target)
            if let end = lines[i].gapEnd {
                let frame = (end.frameNumber(at: rate) - start.frameNumber(at: rate) + rate.framesPerDay)
                    % rate.framesPerDay + delta
                guard (0..<limit).contains(frame) else { return false }
                candidate.lines[i].gapEnd = absolute(frame)
            }
        }
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }

    mutating func split(_ i: Int, at character: Int, frame target: Int) -> Bool {
        var candidate = normalized()
        guard candidate.lines.indices.contains(i), character > 0,
              character < candidate.lines[i].text.count,
              (0..<rate.framesPerDay / 2).contains(target) else { return false }
        let text = candidate.lines[i].text
        let local = candidate.lines[i].localFormat ?? []
        let leftRaw = String(text.prefix(character))
        let rightRaw = String(text.dropFirst(character))
        var right = candidate.lines[i]
        right.time = absolute(target)
        right.gapEnd = nil
        right.text = local.isEmpty ? rightRaw.trimmingCharacters(in: .whitespacesAndNewlines) : rightRaw
        let left = local.isEmpty ? leftRaw.trimmingCharacters(in: .whitespacesAndNewlines) : leftRaw
        guard !left.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !right.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if !local.isEmpty {
            let split = leftRaw.utf16.count
            let first = local.compactMap { run -> LyricRun? in
                guard run.location < split else { return nil }
                return LyricRun(location: run.location, length: min(run.length, split - run.location),
                                attributes: run.attributes)
            }
            let second = local.compactMap { run -> LyricRun? in
                let end = run.location + run.length
                guard end > split else { return nil }
                let start = max(run.location, split)
                return LyricRun(location: start - split, length: end - start, attributes: run.attributes)
            }
            candidate.lines[i].localFormat = first.isEmpty ? nil : first
            right.localFormat = second.isEmpty ? nil : second
        }
        candidate.lines[i].text = left
        candidate.lines.insert(right, at: i + 1)
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }

    mutating func join(_ i: Int) -> Bool {
        var candidate = normalized()
        guard candidate.lines.indices.contains(i), candidate.lines.indices.contains(i + 1),
              !candidate.lines[i].isBlank, !candidate.lines[i + 1].isBlank,
              candidate.lines[i].style == candidate.lines[i + 1].style else { return false }
        let first = candidate.lines[i]
        let second = candidate.lines[i + 1]
        let offset = first.text.utf16.count + 1
        let joined = (first.localFormat ?? []) + (second.localFormat ?? []).map {
            LyricRun(location: $0.location + offset, length: $0.length, attributes: $0.attributes)
        }
        candidate.lines[i].text += "\n" + second.text
        candidate.lines[i].localFormat = joined.isEmpty ? nil : joined
        candidate.lines[i].gapEnd = second.gapEnd ?? first.gapEnd
        candidate.lines.remove(at: i + 1)
        guard candidate.problems().isEmpty else { return false }
        self = candidate
        return true
    }
}
