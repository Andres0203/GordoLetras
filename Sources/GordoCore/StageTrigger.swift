import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct StageTrigger: Codable, Equatable, Sendable {
    public enum Placement: String, Codable, CaseIterable, Sendable {
        case full = "Pantalla completa"
        case footer = "Pie"
        case header = "Encabezado"
        case up = "Desplazar arriba"
        case down = "Desplazar abajo"
        case left = "Desplazar izquierda"
        case right = "Desplazar derecha"
    }

    public var name = ""
    public var text = ""
    public var image: Data?
    public var placement = Placement.full
    public var durationSeconds = 0
    public var survivesSongChange = false
    public var percentage = 25
    public var backgroundRGB = 0
    public var opacity = 100

    public init() {}

    public var hasContent: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || image != nil }

    /// Coordinates have their origin at the bottom left, like the output layers.
    public func layout(in bounds: CGRect) -> (lyrics: CGRect, clip: CGRect) {
        let fraction = CGFloat(max(10, min(60, percentage))) / 100
        var lyrics = bounds
        var clip = bounds
        switch placement {
        case .full:
            lyrics = .zero
        case .footer, .up:
            clip.size.height *= fraction
            lyrics.origin.y += clip.height
            lyrics.size.height -= clip.height
        case .header, .down:
            clip.size.height *= fraction
            clip.origin.y = bounds.maxY - clip.height
            lyrics.size.height -= clip.height
        case .left:
            clip.size.width *= fraction
            clip.origin.x = bounds.maxX - clip.width
            lyrics.size.width -= clip.width
        case .right:
            clip.size.width *= fraction
            lyrics.origin.x += clip.width
            lyrics.size.width -= clip.width
        }
        return (lyrics, clip)
    }
}

public struct TriggerPlayback: Equatable, Sendable {
    public private(set) var slot: Int?
    public private(set) var clip: StageTrigger?
    private var expiresAt: Double?
    private var songID: UUID?

    public init() {}

    public mutating func toggle(_ slot: Int, clip: StageTrigger, at time: Double, songID: UUID?) {
        guard (0..<8).contains(slot), clip.hasContent else { return }
        if self.slot == slot, visible(at: time, songID: songID) != nil { self = Self(); return }
        self.slot = slot
        self.clip = clip
        self.songID = songID
        expiresAt = clip.durationSeconds > 0 ? time + Double(clip.durationSeconds) : nil
    }

    public func visible(at time: Double, songID: UUID?) -> StageTrigger? {
        guard let clip, clip.survivesSongChange || songID == nil || self.songID == songID,
              expiresAt.map({ time < $0 }) ?? true else { return nil }
        return clip
    }

    public mutating func advance(to time: Double, songID: UUID?) {
        if visible(at: time, songID: songID) == nil { self = Self() }
    }
}
