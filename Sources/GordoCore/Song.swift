import Foundation

/// One entry of a song: `text` appears at `time`. An empty text clears the screen.
public struct SongLine: Equatable, Sendable {
    /// Absolute timecode, as carried by the LTC.
    public var time: Timecode
    /// Lines separated by "\n"; empty for a blank.
    public var text: String
    public var style = LineStyle()
    public var disablesAutomaticGap: Bool?
    public var gapEnd: Timecode?
    public var localFormat: [LyricRun]?
    public var pendingTiming: Bool?
    public var isTimed: Bool { pendingTiming != true }
    public var isBlank: Bool { text.isEmpty }

    public init(time: Timecode, text: String) {
        self.time = time
        self.text = text
    }
}

/// Stage direction on a separate track, relative to the song's start.
public struct SongCue: Codable, Equatable, Identifiable, Sendable {
    public struct TextAppearance: Codable, Equatable, Sendable {
        public var font: String?
        public var rgb = 0xffff00
        public var size = 3
        public init() {}
    }

    public static let maximumImageBytes = 500_000
    public var id: UUID
    public var startFrame: Int
    public var endFrame: Int
    public var text: String
    public var image: Data?
    public var appearance: TextAppearance?

    public init(id: UUID = UUID(), startFrame: Int, endFrame: Int, text: String, image: Data? = nil) {
        self.id = id
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.text = text
        self.image = image
    }
}

public struct SongTiming: Codable, Equatable, Sendable {
    public var identificationStart: Timecode?
    public var identificationEnd: Timecode?
    public var lyricsEnd: Timecode?

    public init(identificationStart: Timecode? = nil, identificationEnd: Timecode? = nil,
                lyricsEnd: Timecode? = nil) {
        self.identificationStart = identificationStart
        self.identificationEnd = identificationEnd
        self.lyricsEnd = lyricsEnd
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
    case invalidCue(Int)
    case invalidTiming
    case invalidFormat(line: Int)

    public var line: Int? {
        switch self {
        case .emptyTitle, .invalidStart, .invalidCue, .invalidTiming: return nil
        case .invalidTime(let line), .beforeStart(let line), .notAscending(let line), .invalidText(let line), .invalidFormat(let line):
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
        case .invalidFormat: return "formato de texto fuera de la frase"
        case .invalidTiming: return "revisa el rango de identificación y el TC de fin de letras"
        case .invalidCue(let index): return "indicación \(index + 1) inválida: revisa el intervalo, el texto y el tamaño de las imágenes"
        case .invalidText: return "texto con líneas vacías, espacios sobrantes o que parecen un TC"
        }
    }
}

public struct Song: Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var rate: FrameRate
    /// Explicit song origin, distinct from the time of the first lyric.
    public var startTimecode: Timecode?
    /// For relative coordinates only, a song without an explicit origin can
    /// use its first timed event. This fallback is never stored as its start.
    public var start: Timecode {
        get { startTimecode ?? lines.first(where: \.isTimed)?.time ?? Timecode() }
        set { startTimecode = newValue }
    }
    public var hiWireSource: HiWireSource?

    public var hasLyrics: Bool {
        lines.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public enum LyricTiming: Equatable, Sendable {
        case none, partial, complete
    }

    public var lyricTiming: LyricTiming {
        guard !isLegacyHiWirePlaceholder else { return .none }
        var timed = false
        var pending = false
        for line in lines where !line.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if line.isTimed { timed = true } else { pending = true }
        }
        return timed ? (pending ? .partial : .complete) : .none
    }

    /// Detect only the exact synthetic pattern written by older HiWire imports.
    public var isLegacyHiWirePlaceholder: Bool {
        guard hiWireSource == nil, title.hasSuffix(HiWireProject.untimedSuffix), rate == .fps30,
              startTimecode == Timecode(hours: 23) else { return false }
        let initial = 23 * 3600 * rate.rawValue
        return lines.enumerated().allSatisfy { index, line in
            line.isTimed && !line.isBlank && line.time.frameNumber(at: rate) == initial + index * rate.rawValue
        }
    }
    public var lines: [SongLine]
    public var cues: [SongCue]
    public var timing: SongTiming?

    public init(id: UUID = UUID(), title: String, rate: FrameRate = .fps25,
                start: Timecode? = Timecode(), lines: [SongLine] = [], cues: [SongCue] = [], timing: SongTiming? = nil, hiWireSource: HiWireSource? = nil) {
        self.id = id
        self.title = title
        self.rate = rate
        self.startTimecode = start
        self.hiWireSource = hiWireSource
        self.lines = lines
        self.cues = cues
        self.timing = timing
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
            if let runs = line.localFormat, !runs.allSatisfy({ $0.isValid(in: line.text) }) {
                found.append(.invalidFormat(line: index))
            }
            guard line.isTimed else { continue }
            if let end = line.gapEnd,
               !end.isValid(at: rate) || offset(of: end) >= Self.maximumLength || offset(of: end) < offset(of: line.time) {
                found.append(.invalidTiming)
            }
            if line.localFormat == nil, !SongText.isStorable(line.text) { found.append(.invalidText(line: index)) }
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
        if let timing {
            let bounds = [timing.identificationStart, timing.identificationEnd, timing.lyricsEnd].compactMap { $0 }
            if !bounds.allSatisfy({ $0.isValid(at: rate) }) {
                found.append(.invalidTiming)
            } else if let end = timing.identificationEnd,
                      !Self.validRange(from: timing.identificationStart ?? start, to: end, rate: rate) {
                found.append(.invalidTiming)
            } else if let end = timing.lyricsEnd, offset(of: end) >= Self.maximumLength {
                found.append(.invalidTiming)
            }
        }
        return found + cueProblems
    }

    static func validRange(from start: Timecode, to end: Timecode, rate: FrameRate) -> Bool {
        let distance = (end.frameNumber(at: rate) - start.frameNumber(at: rate) + rate.framesPerDay) % rate.framesPerDay
        return distance > 0 && distance < rate.framesPerDay / 2
    }

    public var cueProblems: [SongProblem] {
        var previousEnd = 0
        var ids = Set<UUID>()
        var imageBytes = 0
        return cues.enumerated().compactMap { index, cue in
            defer { previousEnd = max(previousEnd, cue.endFrame) }
            if let image = cue.image {
                guard (1...SongCue.maximumImageBytes).contains(image.count),
                      imageBytes <= 5_000_000 - image.count else { return .invalidCue(index) }
                imageBytes += image.count
            }
            if let style = cue.appearance,
               !(1...8).contains(style.size) || !(0...0xffffff).contains(style.rgb) {
                return .invalidCue(index)
            }
            guard ids.insert(cue.id).inserted,
                  cue.startFrame >= previousEnd,
                  cue.endFrame > cue.startFrame,
                  cue.endFrame <= rate.framesPerDay / 2,
                  cue.image != nil || !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !cue.text.contains(where: \.isNewline),
                  cue.text.count <= 120 else { return .invalidCue(index) }
            return nil
        }
    }

    /// The image and text may share a block. Remove only the selected track's content.
    @discardableResult
    public mutating func removeCueContent(_ id: UUID, image: Bool) -> Bool {
        guard let index = cues.firstIndex(where: { $0.id == id }) else { return false }
        if image { cues[index].image = nil }
        else {
            cues[index].text = ""
            cues[index].appearance = nil
        }
        if cues[index].image == nil && cues[index].text.isEmpty { cues.remove(at: index) }
        return true
    }

    /// Moves an indication or image as one interval, preserving its duration.
    public mutating func moveCue(_ id: UUID, by frames: Int) -> Bool {
        guard let index = cues.firstIndex(where: { $0.id == id }),
              abs(Double(frames)) <= Double(rate.framesPerDay / 2) else { return false }
        let (start, startOverflow) = cues[index].startFrame.addingReportingOverflow(frames)
        let (end, endOverflow) = cues[index].endFrame.addingReportingOverflow(frames)
        guard !startOverflow, !endOverflow else { return false }
        var moved = cues
        moved[index].startFrame = start
        moved[index].endFrame = end
        moved.sort { $0.startFrame < $1.startFrame }
        var candidate = self
        candidate.cues = moved
        guard candidate.cueProblems.isEmpty else { return false }
        cues = moved
        return true
    }

    public func cue(atFrame frame: Int) -> SongCue? {
        var low = 0
        var high = cues.count
        while low < high {
            let middle = low + (high - low) / 2
            if cues[middle].endFrame <= frame { low = middle + 1 }
            else { high = middle }
        }
        guard low < cues.count, cues[low].startFrame <= frame else { return nil }
        return cues[low]
    }

    /// Positions are relative to `start`. Each phrase lasts until the next line;
    /// the last one stays unless a blank line follows it.
    public func timeline() -> PhraseTimeline {
        let lines = self.lines.filter(\.isTimed)
        let offsets = lines.map { offset(of: $0.time) }
        var phrases: [Phrase] = []
        for (index, line) in lines.enumerated() where !line.text.isEmpty {
            let end = index + 1 < lines.count ? offsets[index + 1] : Self.maximumLength
            var phrase = Phrase(id: phrases.count, start: offsets[index], end: end,
                                text: line.style.uppercase && line.localFormat == nil ? line.text.uppercased() : line.text)
            phrase.style = line.style
            phrase.localFormat = line.localFormat
            phrase.allowsAutomaticGap = line.disablesAutomaticGap != true
            phrase.gapEnd = line.gapEnd.map(offset)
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
