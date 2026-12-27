import Foundation

/// Guards the presentation time reported by the display link. It has been seen
/// reporting instants minutes away from now, which would put the wrong phrase on
/// stage, so implausible values are replaced by "now plus the last good lead".
public struct PresentationClock: Sendable {
    /// A display presents within a few refreshes. A wider window let an early
    /// outlier show the next phrase and then take it back.
    public static let plausibleLead = -0.05...0.1

    private var lastGoodLead = 1.0 / 60
    public private(set) var rejected = 0

    public init() {}

    /// `reported` is nil when the source flags its host time as invalid.
    public mutating func target(reported: Double?, now: Double) -> Double {
        if let reported, Self.plausibleLead.contains(reported - now) {
            lastGoodLead = reported - now
            return reported
        }
        rejected += 1
        return now + lastGoodLead
    }
}
