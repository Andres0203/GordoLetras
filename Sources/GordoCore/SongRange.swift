import Foundation

/// The saved timeline declares its exclusive end with a final Blank.
public struct SongRange: Equatable, Sendable {
    public let start: Timecode
    public let end: Timecode
    public let rate: FrameRate
    private let first: Int
    private let last: Int

    public init?(_ song: Song) {
        guard song.lyricTiming == .complete,
              let start = song.timing?.identificationStart ?? song.startTimecode else { return nil }
        let lines = song.lines.filter(\.isTimed)
        let legacyEnd = lines.last.flatMap { $0.isBlank ? $0.time : nil }
        guard let end = song.timing?.identificationEnd ?? legacyEnd,
              lines.contains(where: { !$0.isBlank }),
              song.problems().isEmpty,
              Song.validRange(from: start, to: end, rate: song.rate) else { return nil }
        self.start = start
        self.end = end
        rate = song.rate
        first = start.frameNumber(at: rate)
        self.last = end.frameNumber(at: rate)
    }

    func contains(frame: Int) -> Bool {
        return first < last ? (first..<last).contains(frame) : frame >= first || frame < last
    }
}

/// Independent of the LTC lock state and of the operator's manual selection.
public enum SongMatch: Equatable, Sendable {
    case inactive
    case waiting
    case outsideRanges
    case unique(UUID)
    case ambiguous([UUID])

    var uniqueID: UUID? {
        if case .unique(let id) = self { return id }
        return nil
    }
}
