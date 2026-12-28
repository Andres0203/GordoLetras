import Foundation

/// SMPTE frame rates supported by this delivery (non drop frame only).
public enum FrameRate: Int, CaseIterable, Identifiable, Sendable {
    case fps25 = 25
    case fps30 = 30

    public var id: Int { rawValue }
    public var frameDuration: Double { 1.0 / Double(rawValue) }
    public var framesPerDay: Int { 86_400 * rawValue }
}

public struct Timecode: Codable, Equatable, Sendable {
    public var hours, minutes, seconds, frames: Int

    public init(hours: Int = 0, minutes: Int = 0, seconds: Int = 0, frames: Int = 0) {
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
        self.frames = frames
    }

    public func isValid(at rate: FrameRate) -> Bool {
        (0..<24).contains(hours) && (0..<60).contains(minutes)
            && (0..<60).contains(seconds) && (0..<rate.rawValue).contains(frames)
    }

    public func frameNumber(at rate: FrameRate) -> Int {
        ((hours * 60 + minutes) * 60 + seconds) * rate.rawValue + frames
    }

    public init(frameNumber: Int, rate: FrameRate) {
        let day = rate.framesPerDay
        let n = ((frameNumber % day) + day) % day
        let total = n / rate.rawValue
        self.init(hours: total / 3600, minutes: total / 60 % 60, seconds: total % 60,
                  frames: n % rate.rawValue)
    }

    /// Timecode shown for a position expressed in seconds since 00:00:00:00.
    public init(seconds position: Double, rate: FrameRate) {
        self.init(frameNumber: Int((position * Double(rate.rawValue) + 1e-6).rounded(.down)), rate: rate)
    }

    /// Parses "HH:MM:SS:FF".
    public init?(_ text: String, rate: FrameRate) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 4, let h = parts[0], let m = parts[1], let s = parts[2], let f = parts[3]
        else { return nil }
        self.init(hours: h, minutes: m, seconds: s, frames: f)
        guard isValid(at: rate) else { return nil }
    }

    public var description: String {
        String(format: "%02d:%02d:%02d:%02d", hours, minutes, seconds, frames)
    }
}
