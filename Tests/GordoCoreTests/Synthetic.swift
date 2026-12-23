import CLibLTC
import Foundation
@testable import GordoCore

/// Synthetic LTC produced with libltc's encoder.
func ltcSignal(from start: Timecode, frames: Int, rate: FrameRate, sampleRate: Double = 48_000,
               amplitude: Float = 0.5) -> [Float] {
    let standard = rate == .fps25 ? LTC_TV_625_50 : LTC_TV_525_60
    let encoder = ltc_encoder_create(sampleRate, Double(rate.rawValue), standard, 0)!
    defer { ltc_encoder_free(encoder) }
    var output: [Float] = []
    var buffer = [UInt8](repeating: 0, count: Int(ltc_encoder_get_buffersize(encoder)))
    for i in 0..<frames {
        let tc = Timecode(frameNumber: start.frameNumber(at: rate) + i, rate: rate)
        var smpte = SMPTETimecode()
        smpte.hours = UInt8(tc.hours)
        smpte.mins = UInt8(tc.minutes)
        smpte.secs = UInt8(tc.seconds)
        smpte.frame = UInt8(tc.frames)
        ltc_encoder_set_timecode(encoder, &smpte)
        ltc_encoder_encode_frame(encoder)
        let count = Int(ltc_encoder_copy_buffer(encoder, &buffer))
        // Encoder swings 38...218 around 128.
        output += buffer[0..<count].map { (Float($0) - 128) / 90 * amplitude }
    }
    return output
}

/// Plays blocks into a ShowController on a virtual host clock.
struct Player {
    let show: ShowController
    let sampleRate: Double
    let block: Int
    var time: Double
    var sampleIndex: Int64 = 0

    init(show: ShowController, sampleRate: Double = 48_000, block: Int = 256,
         rate: FrameRate = .fps25, start: Double = 1000) {
        self.show = show
        self.sampleRate = sampleRate
        self.block = block
        self.time = start
        show.configure(rate: rate, at: start)
        show.inputStarted(sampleRate: sampleRate, bufferFrames: block, at: start)
    }

    /// `observe` receives the host time at which each block has been processed.
    mutating func play(_ samples: [Float], observe: (Double) -> Void = { _ in }) {
        var offset = 0
        while offset < samples.count {
            let count = min(block, samples.count - offset)
            samples.withUnsafeBufferPointer { all in
                show.process(UnsafeBufferPointer(rebasing: all[offset..<offset + count]),
                             sampleIndex: sampleIndex, time: time)
            }
            offset += count
            sampleIndex += Int64(count)
            time += Double(count) / sampleRate
            show.tick(at: time)
            observe(time)
        }
    }

    mutating func silence(_ seconds: Double, observe: (Double) -> Void = { _ in }) {
        play([Float](repeating: 0, count: Int(seconds * sampleRate)), observe: observe)
    }

    var state: SyncState { show.snapshot(at: time).render.syncState }
}
