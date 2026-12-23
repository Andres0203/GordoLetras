import CoreAudio
import CRTAudio
import Foundation

/// Input capture on one HAL device. The IOProc is C (CRTAudio); this class only
/// owns its lifetime and drains the ring on a normal priority-boosted queue.
public final class Capture {
    public typealias Block = (UnsafeBufferPointer<Float>, _ sampleIndex: Int64, _ hostSeconds: Double) -> Void

    private let device: AudioDeviceID
    private let ring: OpaquePointer
    private let context: UnsafeMutablePointer<gl_capture>
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "gordoletras.decode", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private let capacity = 65_536
    private let scratch: UnsafeMutablePointer<Float>

    public init(device: AudioDeviceID, channel: Int, onBlock: @escaping Block,
                onIdle: @escaping () -> Void) throws {
        guard HAL.deliversFloat(device) else {
            throw HALError(operation: "Formato de entrada no es Float32", status: -1)
        }
        // About 2.7 s at 96 kHz.
        guard let ring = gl_ring_create(262_144, 4_096) else {
            throw HALError(operation: "Reserva de memoria", status: -1)
        }
        self.device = device
        self.ring = ring
        context = .allocate(capacity: 1)
        context.initialize(to: gl_capture(ring: ring, channel: UInt32(channel)))
        scratch = .allocate(capacity: capacity)
        scratch.initialize(repeating: 0, count: capacity)

        // A throw from here on runs deinit, which releases the buffers.
        var status = AudioDeviceCreateIOProcID(device, gl_capture_ioproc, context, &procID)
        guard status == noErr, let procID else {
            throw HALError(operation: "AudioDeviceCreateIOProcID", status: status)
        }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(4), leeway: .milliseconds(1))
        timer.setEventHandler { [unowned self] in
            var info = gl_block_info()
            while true {
                let frames = gl_ring_read(self.ring, self.scratch, UInt32(self.capacity), &info)
                if frames == 0 { break }
                if frames < 0 { continue }
                onBlock(UnsafeBufferPointer(start: self.scratch, count: Int(frames)),
                        info.sample_index, HostClock.seconds(info.host_time))
            }
            onIdle()
        }
        self.timer = timer
        timer.resume()

        status = AudioDeviceStart(device, procID)
        if status != noErr {
            throw HALError(operation: "AudioDeviceStart", status: status)
        }
    }

    public var overruns: UInt64 { gl_ring_overruns(ring) }

    /// Must be called from outside the capture queue. Safe to call twice.
    public func stop() {
        if let procID {
            // Returns once the IOProc is no longer running.
            AudioDeviceStop(device, procID)
            AudioDeviceDestroyIOProcID(device, procID)
            self.procID = nil
        }
        if let timer {
            timer.cancel()
            queue.sync {}
            self.timer = nil
        }
    }

    deinit {
        stop()
        context.deallocate()
        scratch.deallocate()
        gl_ring_destroy(ring)
    }
}

public enum HostClock {
    private static let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1e9
    }()

    public static func seconds(_ hostTime: UInt64) -> Double { Double(hostTime) * secondsPerTick }
    public static func now() -> Double { seconds(mach_absolute_time()) }
}
