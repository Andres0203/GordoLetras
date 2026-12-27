import Foundation

/// One entry of a song: `text` appears at `time`. An empty text clears the screen.
public struct SongLine: Equatable, Sendable {
    /// Absolute timecode, as carried by the LTC.
    public var time: Timecode
    /// Lines separated by "\n"; empty for a blank.
    public var text: String
    public var style = LineStyle()
    public var isBlank: Bool { text.isEmpty }

    public init(time: Timecode, text: String) {
        self.time = time
        self.text = text
    }
}

/// Why a song cannot be saved or loaded. `line` is the index into `Song.lines`.
public enum SongProblem: Equatable, Sendable {
    case emptyTitle
    case invalidStart
    case invalidTime(line: Int)
    /// Earlier than the start timecode (or 12 hours or more after it).
    case beforeStart(line: Int)
    case notAscending(line: Int)
    case invalidText(line: Int)

    public var line: Int? {
        switch self {
        case .emptyTitle, .invalidStart: return nil
        case .invalidTime(let line), .beforeStart(let line), .notAscending(let line), .invalidText(let line):
            return line
        }
    }

    public var reason: String {
        switch self {
        case .emptyTitle: return "falta el título"
        case .invalidStart: return "TC de inicio no válido"
        case .invalidTime: return "TC no válido para este frame rate"
        case .beforeStart: return "TC anterior al de inicio (o a 12 horas o más de él)"
        case .notAscending: return "TC igual o anterior al de la línea previa"
        case .invalidText: return "texto con líneas vacías, espacios sobrantes o que parecen un TC"
        }
    }
}

public struct Song: Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var rate: FrameRate
    /// Where the song begins. Nothing is shown before it.
    public var start: Timecode
    public var lines: [SongLine]

    public init(id: UUID = UUID(), title: String, rate: FrameRate = .fps25,
                start: Timecode = Timecode(), lines: [SongLine] = []) {
        self.id = id
        self.title = title
        self.rate = rate
        self.start = start
        self.lines = lines
    }

    /// Phrases are limited to half a day after the start so that "before" and
    /// "after" stay unambiguous across midnight.
    static let maximumLength = 43_200.0

    public var startSeconds: Double {
        Double(start.frameNumber(at: rate)) * rate.frameDuration
    }

    private func offset(of time: Timecode) -> Double {
        let frames = time.frameNumber(at: rate) - start.frameNumber(at: rate)
        return Double((frames + rate.framesPerDay) % rate.framesPerDay) * rate.frameDuration
    }

    public func problems() -> [SongProblem] {
        var found: [SongProblem] = []
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.append(.emptyTitle) }
        guard start.isValid(at: rate) else { return found + [.invalidStart] }
        var previous: Double?
        for (index, line) in lines.enumerated() {
            if !SongText.isStorable(line.text) { found.append(.invalidText(line: index)) }
            guard line.time.isValid(at: rate) else {
                found.append(.invalidTime(line: index))
                continue
            }
            let offset = offset(of: line.time)
            if offset >= Self.maximumLength {
                found.append(.beforeStart(line: index))
                continue
            }
            if let previous, offset <= previous { found.append(.notAscending(line: index)) }
            previous = offset
        }
        return found
    }

    /// Positions are relative to `start`. Each phrase lasts until the next line;
    /// the last one stays unless a blank line follows it.
    public func timeline() -> PhraseTimeline {
        let offsets = lines.map { offset(of: $0.time) }
        var phrases: [Phrase] = []
        for (index, line) in lines.enumerated() where !line.text.isEmpty {
            let end = index + 1 < lines.count ? offsets[index + 1] : Self.maximumLength
            var phrase = Phrase(id: phrases.count, start: offsets[index], end: end,
                                text: line.style.uppercase ? line.text.uppercased() : line.text)
            phrase.style = line.style
            phrases.append(phrase)
        }
        return PhraseTimeline(phrases: phrases)
    }

    /// Synthetic rehearsal and measurement song: 900 phrases, one every 4 s.
    public static func synthetic(rate: FrameRate, count: Int = 900) -> Song {
        let timeline = PhraseTimeline.synthetic(count: count)
        let lines = timeline.phrases.flatMap { phrase in
            [SongLine(time: Timecode(seconds: phrase.start, rate: rate), text: phrase.text),
             SongLine(time: Timecode(seconds: phrase.end, rate: rate), text: "")]
        }
        return Song(title: "Canción de prueba (sintética)", rate: rate, lines: lines)
    }
}
