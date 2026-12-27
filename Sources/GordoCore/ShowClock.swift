import Foundation

/// Independent of songs and timecode. Callers supply monotonic host time.
public struct ShowClock {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case elapsed = "Elapsed"
        case remain = "Remain"

        public var id: Self { self }
    }

    public private(set) var mode: Mode = .elapsed
    private var accumulated: Double = 0
    private var started: Double?
    private var duration = 0

    public init() {}

    public var isRunning: Bool { started != nil }

    public mutating func reset(mode: Mode, seconds: Int) {
        self.mode = mode
        duration = min(359_999, max(0, seconds))
        accumulated = 0
        started = nil
    }

    public mutating func toggle(at now: Double) {
        if let started {
            accumulated += max(0, now - started)
            self.started = nil
        } else if mode == .elapsed || seconds(at: now) > 0 {
            started = now
        }
    }

    public mutating func stopAtEnd(at now: Double) {
        if isRunning, mode == .remain, seconds(at: now) == 0 {
            accumulated = Double(duration)
            started = nil
        }
    }

    public func seconds(at now: Double) -> Int {
        let elapsed = accumulated + (started.map { max(0, now - $0) } ?? 0)
        let seconds = Int(min(359_999, elapsed.rounded(.down)))
        return mode == .remain ? max(0, duration - seconds) : seconds
    }

    public static func label(_ seconds: Int) -> String {
        String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}
