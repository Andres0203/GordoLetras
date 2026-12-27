import Foundation

/// Bounded log for physical tests. A four hour run keeps memory constant.
public struct DiagnosticsLog: Sendable {
    public struct Entry: Equatable, Sendable {
        public var time: Double
        public var kind: String
        public var state: String
        public var timecode: String
        public var errorMilliseconds: Double?
        public var detail: String
    }

    public let capacity: Int
    private var storage: [Entry] = []
    private var next = 0
    public private(set) var discarded = 0

    // 0.5 ms bins up to 500 ms, so percentiles cover the whole run.
    private var histogram = [Int](repeating: 0, count: 1001)
    public private(set) var errorSamples = 0
    public private(set) var maximumErrorMilliseconds = 0.0

    public init(capacity: Int = 50_000) {
        self.capacity = max(1, capacity)
    }

    public var entries: [Entry] {
        Array(storage[next...]) + Array(storage[..<next])
    }

    public mutating func append(_ entry: Entry) {
        if let error = entry.errorMilliseconds {
            let magnitude = abs(error)
            histogram[min(1000, Int(magnitude * 2))] += 1
            errorSamples += 1
            maximumErrorMilliseconds = max(maximumErrorMilliseconds, magnitude)
        }
        if storage.count < capacity {
            storage.append(entry)
        } else {
            storage[next] = entry
            next = (next + 1) % capacity
            discarded += 1
        }
    }

    /// Upper bound of the histogram bin holding the requested percentile.
    public func percentileError(_ percentile: Double) -> Double? {
        guard errorSamples > 0 else { return nil }
        let rank = max(1, Int((percentile * Double(errorSamples)).rounded(.up)))
        var seen = 0
        for (bin, count) in histogram.enumerated() {
            seen += count
            if seen >= rank { return Double(bin + 1) / 2 }
        }
        return nil
    }

    public func csv(summary: [(String, String)], clock: ((Double) -> String)? = nil) -> String {
        var out = summary.map { "# \($0.0): \($0.1)" }.joined(separator: "\n")
        out += "\ntime_s,kind,state,timecode,error_ms,detail" + (clock == nil ? "" : ",clock") + "\n"
        for e in entries {
            let error = e.errorMilliseconds.map { String(format: "%.3f", $0) } ?? ""
            let detail = e.detail.replacingOccurrences(of: "\"", with: "\"\"")
            out += String(format: "%.6f", e.time)
            out += ",\(e.kind),\(e.state),\(e.timecode),\(error),\"\(detail)\""
            if let clock { out += ",\(clock(e.time))" }
            out += "\n"
        }
        return out
    }
}
