import CLibLTC
import Foundation

public struct SignalLevel: Equatable, Sendable {
    public var peakDBFS: Double = -120
    public var rmsDBFS: Double = -120
    public var clippedSamples = 0

    public static func decibels(_ linear: Double) -> Double {
        linear > 1e-6 ? 20 * log10(linear) : -120
    }
}

/// libltc wrapper. Runs on the processing queue, never on the audio callback.
public final class LTCAudioDecoder {
    private static let chunk = 512
    private let decoder: OpaquePointer
    private var scaled = [Float](repeating: 0, count: LTCAudioDecoder.chunk)
    private var envelope: Float = 0
    private let decay: Float

    public let sampleRate: Double
    public let rate: FrameRate
    public private(set) var level = SignalLevel()

    public init?(sampleRate: Double, rate: FrameRate) {
        guard sampleRate >= 8_000, sampleRate <= 384_000,
              let decoder = ltc_decoder_create(Int32(sampleRate / Double(rate.rawValue)), 64)
        else { return nil }
        self.decoder = decoder
        self.sampleRate = sampleRate
        self.rate = rate
        // Envelope falls about 60 dB per second.
        self.decay = Float(pow(0.001, Double(Self.chunk) / sampleRate))
    }

    deinit { ltc_decoder_free(decoder) }

    /// Feeds a block whose first sample has running index `sampleIndex` and calls
    /// `onFrame` with each frame and the index of the sample following it.
    public func process(_ samples: UnsafeBufferPointer<Float>, sampleIndex: Int64,
                        onFrame: (Timecode, Int64, _ dropFrame: Bool, _ reverse: Bool) -> Void) {
        var peak: Float = 0
        var sum = 0.0
        var offset = 0
        while offset < samples.count {
            let count = min(Self.chunk, samples.count - offset)
            var chunkPeak: Float = 0
            for i in 0..<count {
                var value = samples[offset + i]
                if !value.isFinite { value = 0 }
                let magnitude = abs(value)
                chunkPeak = max(chunkPeak, magnitude)
                if magnitude >= 0.999 { level.clippedSamples += 1 }
                sum += Double(value) * Double(value)
                scaled[i] = value
            }
            peak = max(peak, chunkPeak)
            // libltc works on 8 bit samples: normalise so weak signals keep resolution.
            envelope = max(chunkPeak, envelope * decay)
            let gain = envelope > 0.002 ? min(0.8 / envelope, 200) : 1
            for i in 0..<count { scaled[i] = min(max(scaled[i] * gain, -1), 1) }

            scaled.withUnsafeMutableBufferPointer { buffer in
                ltc_decoder_write_float(decoder, buffer.baseAddress, count,
                                        ltc_off_t(sampleIndex) + ltc_off_t(offset))
            }
            var frame = LTCFrameExt()
            while ltc_decoder_read(decoder, &frame) == 1 {
                var time = SMPTETimecode()
                ltc_frame_to_time(&time, &frame.ltc, 0)
                onFrame(Timecode(hours: Int(time.hours), minutes: Int(time.mins),
                                 seconds: Int(time.secs), frames: Int(time.frame)),
                        Int64(frame.off_end) + 1, frame.ltc.dfbit != 0, frame.reverse != 0)
            }
            offset += count
        }
        if !samples.isEmpty {
            level.peakDBFS = SignalLevel.decibels(Double(peak))
            level.rmsDBFS = SignalLevel.decibels((sum / Double(samples.count)).squareRoot())
        }
    }
}
