import Foundation

/// The paste format: `HH:MM:SS:FF text`. Lines without a timecode continue the
/// previous phrase; a timecode alone clears the screen; empty lines are ignored.
public enum SongText {
    public struct Problem: Equatable, Sendable {
        /// 1 based line of the pasted text.
        public var line: Int
        public var reason: String

        public init(line: Int, reason: String) {
            self.line = line
            self.reason = reason
        }
    }

    public struct Failure: Error, Equatable {
        public var problems: [Problem]
    }

    /// Parses the body of `song`, whose title, rate and start are already set.
    public static func parse(_ text: String, into song: Song) throws -> Song {
        var lines: [SongLine] = []
        var sources: [Int] = []
        var problems: [Problem] = []
        // After a bad timecode its continuation lines are not reported again.
        var skipping = false

        let rows = text.replacingOccurrences(of: "\u{FEFF}", with: "")
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, row) in rows.enumerated() {
            let number = index + 1
            let content = row.trimmingCharacters(in: .whitespaces)
            if content.isEmpty { continue }
            if looksLikeTimecode(content) {
                let token = content.prefix { !$0.isWhitespace }
                guard let time = timecode(String(token), rate: song.rate) else {
                    problems.append(Problem(line: number, reason: "TC no válido «\(token)»: se espera "
                        + "HH:MM:SS:FF a \(song.rate.rawValue) fps NDF"))
                    skipping = true
                    continue
                }
                skipping = false
                let rest = content.dropFirst(token.count).trimmingCharacters(in: .whitespaces)
                lines.append(SongLine(time: time, text: rest))
                sources.append(number)
            } else if skipping {
                continue
            } else if lines.isEmpty {
                problems.append(Problem(line: number, reason: "texto antes del primer TC"))
                skipping = true
            } else {
                let previous = lines[lines.count - 1].text
                lines[lines.count - 1].text = previous.isEmpty ? content : previous + "\n" + content
            }
        }

        var result = song
        result.lines = lines
        for problem in result.problems() {
            if let line = problem.line { problems.append(Problem(line: sources[line], reason: problem.reason)) }
        }
        guard problems.isEmpty else { throw Failure(problems: problems.sorted { $0.line < $1.line }) }
        return result
    }

    public static func format(_ lines: [SongLine]) -> String {
        lines.map { $0.text.isEmpty ? $0.time.description : "\($0.time.description) \($0.text)" }
            .joined(separator: "\n")
    }

    /// "H:MM:SS:FF" or "HH:MM:SS:FF" within range. Drop frame (";") is rejected.
    public static func timecode(_ text: String, rate: FrameRate) -> Timecode? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              (1...2).contains(parts[0].count), parts.dropFirst().allSatisfy({ $0.count == 2 })
        else { return nil }
        return Timecode(text, rate: rate)
    }

    /// A mistyped timecode must be reported, never shown on stage as lyrics.
    static func looksLikeTimecode(_ line: String) -> Bool {
        line.range(of: #"^([0-9]+ ?[:;] ?[0-9]|[0-9]+\.[0-9]+\.[0-9]+)"#, options: .regularExpression) != nil
    }

    /// Text that survives `format` followed by `parse` unchanged.
    static func isStorable(_ text: String) -> Bool {
        if text.isEmpty { return true }
        let rows = text.split(separator: "\n", omittingEmptySubsequences: false)
        return rows.enumerated().allSatisfy { index, row in
            !row.isEmpty && row.trimmingCharacters(in: .whitespaces) == row
                && !row.contains { $0.isNewline || $0 == "\u{FEFF}" }
                // The first row follows the timecode, so it cannot be taken for one.
                && (index == 0 || !looksLikeTimecode(String(row)))
        }
    }
}
