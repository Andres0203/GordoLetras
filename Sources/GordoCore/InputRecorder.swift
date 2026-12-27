import Foundation

/// The LTC channel around a failure, sample for sample, so that it can be replayed.
public struct InputCapture: Sendable {
    public struct Block: Sendable {
        public var sampleIndex: Int64
        public var time: Double
        public var state: SyncState
        public var samples: [Float]
    }

    public var sampleRate: Double
    public var blocks: [Block]

    public var sampleCount: Int { blocks.reduce(0) { $0 + $1.samples.count } }

    /// Mono 32 bit float WAV.
    public func wav() -> Data {
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func u16(_ value: Int) { withUnsafeBytes(of: UInt16(value).littleEndian) { data.append(contentsOf: $0) } }
        func u32(_ value: Int) { withUnsafeBytes(of: UInt32(value).littleEndian) { data.append(contentsOf: $0) } }
        let bytes = sampleCount * 4
        data.reserveCapacity(bytes + 44)
        text("RIFF"); u32(36 + bytes); text("WAVE")
        text("fmt "); u32(16); u16(3); u16(1)
        u32(Int(sampleRate)); u32(Int(sampleRate) * 4); u16(4); u16(32)
        text("data"); u32(bytes)
        for block in blocks {
            for sample in block.samples {
                withUnsafeBytes(of: sample.bitPattern.littleEndian) { data.append(contentsOf: $0) }
            }
        }
        return data
    }

    /// How the samples of the WAV arrived: one line per audio block.
    public func blockList() -> String {
        var out = "sample_index,frames,time_s,state\n"
        for block in blocks {
            out += "\(block.sampleIndex),\(block.samples.count),"
                + String(format: "%.6f", block.time) + ",\(block.state.rawValue)\n"
        }
        return out
    }
}

/// Keeps the last seconds of input and hands them out when no lock is regained
/// although audio keeps arriving. A stopped or silent source does not count.
struct InputRecorder {
    static let secondsBefore = 5.0
    static let secondsAfter = 15.0
    static let stuckLimit = 1.5
    static let maximumCaptures = 10

    private var blocks: [InputCapture.Block] = []
    private var sampleRate = 48_000.0
    private var stuck = 0.0
    private var failureStart: Double?
    /// Set once a failure has been recorded, until the lock returns.
    private var waitingForLock = false
    private var captures = 0

    mutating func add(_ samples: UnsafeBufferPointer<Float>, sampleIndex: Int64, time: Double,
                      sampleRate: Double, state: SyncState, hasSignal: Bool) -> InputCapture? {
        self.sampleRate = sampleRate
        blocks.append(.init(sampleIndex: sampleIndex, time: time, state: state, samples: Array(samples)))
        if state == .locked {
            stuck = 0
            waitingForLock = false
        } else if state != .waiting, hasSignal {
            // Freewheel too: the show may be coasting over a damaged signal.
            stuck += Double(samples.count) / sampleRate
        }
        if failureStart == nil, !waitingForLock, stuck >= Self.stuckLimit, captures < Self.maximumCaptures {
            failureStart = time - stuck
        }
        if let start = failureStart {
            return time - start >= Self.secondsAfter ? finish() : nil
        }
        let oldest = time - Self.secondsBefore - Self.stuckLimit
        if let keep = blocks.firstIndex(where: { $0.time >= oldest }), keep > 0 { blocks.removeFirst(keep) }
        return nil
    }

    /// The capture in progress, if any. Call also when the input stops.
    mutating func finish() -> InputCapture? {
        guard failureStart != nil else { return nil }
        let capture = InputCapture(sampleRate: sampleRate, blocks: blocks)
        failureStart = nil
        waitingForLock = true
        stuck = 0
        captures += 1
        blocks = []
        return capture
    }

    /// The input (re)started: old audio no longer belongs to anything.
    mutating func restart() {
        blocks = []
        stuck = 0
        failureStart = nil
        waitingForLock = false
    }
}
