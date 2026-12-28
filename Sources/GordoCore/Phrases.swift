import Foundation

public struct Phrase: Equatable, Identifiable, Sendable {
    public var id: Int
    /// Seconds from the timeline origin.
    public var start: Double
    public var end: Double
    public var text: String
    public var style = LineStyle()
    public var allowsAutomaticGap = true
    public var gapEnd: Double?
    public var localFormat: [LyricRun]?

    public init(id: Int, start: Double, end: Double, text: String) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
    }
}

public struct PhraseTimeline: Equatable, Sendable {
    public private(set) var phrases: [Phrase]

    public init(phrases: [Phrase]) {
        self.phrases = phrases.sorted { $0.start < $1.start }
    }

    /// Index of the phrase covering `position` (start inclusive, end exclusive).
    public func index(at position: Double) -> Int? {
        guard let i = lastStarted(at: position), position + 1e-9 < phrases[i].end else { return nil }
        return i
    }

    /// Last phrase whose start is at or before `position`.
    public func lastStarted(at position: Double) -> Int? {
        var low = 0, high = phrases.count
        while low < high {
            let mid = (low + high) / 2
            if phrases[mid].start <= position + 1e-9 { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? low - 1 : nil
    }

    /// Synthetic content only: the repository must never contain real lyrics.
    public static func synthetic(count: Int = 900, spacing: Double = 4, duration: Double = 3.5,
                                 lead: Double = 2) -> PhraseTimeline {
        PhraseTimeline(phrases: (0..<count).map { i in
            let start = lead + Double(i) * spacing
            return Phrase(id: i, start: start, end: start + duration,
                          text: String(format: "FRASE DE PRUEBA %03d\nlínea sintética", i + 1))
        })
    }
}
