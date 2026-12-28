import Foundation

public struct LyricPresentation: Codable, Equatable, Sendable {
    public enum Title: String, Codable, CaseIterable, Sendable {
        case firstPhrase = "Hasta primera frase"
        case fixed = "Duración fija"
    }
    public enum Closing: String, Codable, CaseIterable, Sendable {
        case hold = "Última frase"
        case hide = "Ocultar letras"
        case line = "Línea de cierre"
    }

    public var title = Title.firstPhrase
    public var titleSeconds = 3
    public var closing = Closing.hold
    public var clearsInstrumentalGaps = false
    public var gapSeconds = 8
    public var holdSeconds = 2
    public var anticipationSeconds = 0
    public var fixedColorPage: Bool?

    public func page(for index: Int, in phrases: [Phrase]) -> [Phrase] {
        guard fixedColorPage == true, phrases.indices.contains(index) else { return [] }
        let first = index / 3 * 3
        return Array(phrases[first..<min(first + 3, phrases.count)])
    }
    public init() {}

    public func isInstrumental(position: Double, phrase: Phrase, next: Phrase?) -> Bool {
        guard clearsInstrumentalGaps, phrase.allowsAutomaticGap, let next,
              next.start - phrase.start >= Double(max(1, gapSeconds)) else { return false }
        let hideAt = phrase.gapEnd ?? phrase.start + Double(max(0, holdSeconds))
        // An upcoming phrase can reappear as secondary, without changing its activation.
        return position >= hideAt && position < next.start
    }
}

public enum StageLyricState: String, Equatable, Sendable {
    case normal
    case title
    case instrumental
    case closingLine
    case hidden
    case lastPhrase
}
