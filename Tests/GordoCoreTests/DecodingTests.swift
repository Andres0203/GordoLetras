import CRTAudio
import XCTest
@testable import GordoCore

final class DecodingTests: XCTestCase {
    private func decode(_ signal: [Float], rate: FrameRate, sampleRate: Double) -> [(Timecode, Int64)] {
        let decoder = LTCAudioDecoder(sampleRate: sampleRate, rate: rate)!
        var out: [(Timecode, Int64)] = []
        var index = 0
        while index < signal.count {
            let count = min(333, signal.count - index)
            signal.withUnsafeBufferPointer {
                decoder.process(UnsafeBufferPointer(rebasing: $0[index..<index + count]),
                                sampleIndex: Int64(index)) { tc, end, _, _ in out.append((tc, end)) }
            }
            index += count
        }
        return out
    }

    func testDecodesBothRatesAtCommonSampleRates() {
        for rate in FrameRate.allCases {
            for sampleRate in [44_100.0, 48_000, 96_000] {
                let start = Timecode(hours: 1, minutes: 2, seconds: 3, frames: 4)
                let frames = decode(ltcSignal(from: start, frames: 50, rate: rate, sampleRate: sampleRate),
                                    rate: rate, sampleRate: sampleRate)
                XCTAssertGreaterThanOrEqual(frames.count, 47, "\(rate) \(sampleRate)")
                let samplesPerFrame = sampleRate / Double(rate.rawValue)
                for (timecode, end) in frames {
                    let n = timecode.frameNumber(at: rate) - start.frameNumber(at: rate)
                    XCTAssertTrue((0..<50).contains(n))
                    // The reported end matches the true frame boundary within 1 ms.
                    XCTAssertEqual(Double(end), Double(n + 1) * samplesPerFrame,
                                   accuracy: sampleRate * 0.001, "\(rate) \(sampleRate) frame \(n)")
                }
            }
        }
    }

    func testDecodesWeakAndInvertedSignals() {
        for amplitude in [Float(0.01), 0.99, -0.5] {
            let signal = ltcSignal(from: Timecode(seconds: 1), frames: 30, rate: .fps25, amplitude: amplitude)
            XCTAssertGreaterThanOrEqual(decode(signal, rate: .fps25, sampleRate: 48_000).count, 27,
                                        "amplitude \(amplitude)")
        }
    }

    func testLevelMeter() {
        let decoder = LTCAudioDecoder(sampleRate: 48_000, rate: .fps25)!
        [Float](repeating: 0.5, count: 1024).withUnsafeBufferPointer {
            decoder.process($0, sampleIndex: 0) { _, _, _, _ in }
        }
        XCTAssertEqual(decoder.level.peakDBFS, -6.02, accuracy: 0.05)
        XCTAssertEqual(decoder.level.rmsDBFS, -6.02, accuracy: 0.05)
    }

    func testRingSelectsChannelKeepsOrderAndCountsOverruns() {
        let ring = gl_ring_create(16, 4)!
        defer { gl_ring_destroy(ring) }
        let interleaved: [Float] = [1, 10, 2, 20, 3, 30, 4, 40, 5, 50, 6, 60]
        var out = [Float](repeating: 0, count: 16)
        var info = gl_block_info()
        interleaved.withUnsafeBufferPointer { p in
            XCTAssertEqual(gl_ring_write(ring, p.baseAddress! + 1, 2, 6, 111), 1)
            XCTAssertEqual(gl_ring_write(ring, p.baseAddress!, 2, 6, 222), 1)
            XCTAssertEqual(gl_ring_write(ring, p.baseAddress!, 2, 6, 333), 0) // full
        }
        XCTAssertEqual(gl_ring_overruns(ring), 1)
        XCTAssertEqual(gl_ring_read(ring, &out, 16, &info), 6)
        XCTAssertEqual(Array(out[0..<6]), [10, 20, 30, 40, 50, 60])
        XCTAssertEqual(info.host_time, 111)
        XCTAssertEqual(gl_ring_read(ring, &out, 16, &info), 6)
        XCTAssertEqual(info.sample_index, 6)
        XCTAssertEqual(gl_ring_read(ring, &out, 16, &info), 0)
        interleaved.withUnsafeBufferPointer { p in
            XCTAssertEqual(gl_ring_write(ring, p.baseAddress!, 2, 6, 444), 1) // wraps
        }
        XCTAssertEqual(gl_ring_read(ring, &out, 16, &info), 6)
        XCTAssertEqual(Array(out[0..<6]), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(info.sample_index, 18, "dropped samples still advance the index")
    }
}
