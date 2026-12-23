import CoreAudio
import Foundation

public struct HALError: Error, CustomStringConvertible {
    public let operation: String
    public let status: OSStatus
    public var description: String { "\(operation) falló (OSStatus \(status))" }
}

public struct HALDevice: Equatable {
    public var id: AudioDeviceID
    public var uid: String
    public var name: String
    public var inputChannels: Int
    public var sampleRate: Double
    public var bufferFrames: Int
    public var latencyFrames: Int
}

enum HALProperty {
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                         default initial: T) -> T {
        var address = address(selector, scope)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : initial
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
        guard status == noErr, let value else { return "" }
        return value.takeRetainedValue() as String
    }

    static func ids(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var address = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    static func inputChannels(_ device: AudioDeviceID) -> Int {
        var address = address(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr,
              size >= UInt32(MemoryLayout<AudioBufferList>.size) else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size),
                                                   alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}

public enum HAL {
    public static func inputDevices() -> [HALDevice] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        return HALProperty.ids(system, kAudioHardwarePropertyDevices).compactMap { id in
            let channels = HALProperty.inputChannels(id)
            guard channels > 0, HALProperty.value(id, kAudioDevicePropertyDeviceIsAlive, default: UInt32(1)) != 0
            else { return nil }
            let input = kAudioObjectPropertyScopeInput
            let deviceLatency = HALProperty.value(id, kAudioDevicePropertyLatency, input, default: UInt32(0))
            let streamLatency = HALProperty.ids(id, kAudioDevicePropertyStreams, input).first.map {
                HALProperty.value($0, kAudioStreamPropertyLatency, default: UInt32(0))
            } ?? 0
            return HALDevice(
                id: id,
                uid: HALProperty.string(id, kAudioDevicePropertyDeviceUID),
                name: HALProperty.string(id, kAudioObjectPropertyName),
                inputChannels: channels,
                sampleRate: HALProperty.value(id, kAudioDevicePropertyNominalSampleRate, default: 0.0),
                bufferFrames: Int(HALProperty.value(id, kAudioDevicePropertyBufferFrameSize, default: UInt32(0))),
                latencyFrames: Int(deviceLatency + streamLatency))
        }
    }

    /// The IOProc copies 32 bit float samples; refuse anything else.
    static func deliversFloat(_ device: AudioDeviceID) -> Bool {
        HALProperty.ids(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).allSatisfy {
            let format = HALProperty.value($0, kAudioStreamPropertyVirtualFormat,
                                           default: AudioStreamBasicDescription())
            return format.mFormatID == kAudioFormatLinearPCM
                && format.mFormatFlags & kAudioFormatFlagIsFloat != 0 && format.mBitsPerChannel == 32
        }
    }
}

/// Block based property listener removed on deinit.
public final class HALListener {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let queue: DispatchQueue
    private let block: AudioObjectPropertyListenerBlock

    public init(object: AudioObjectID = AudioObjectID(kAudioObjectSystemObject),
                selector: AudioObjectPropertySelector,
                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                queue: DispatchQueue = .main, handler: @escaping () -> Void) {
        self.object = object
        self.address = HALProperty.address(selector, scope)
        self.queue = queue
        self.block = { _, _ in handler() }
        AudioObjectAddPropertyListenerBlock(object, &address, queue, block)
    }

    deinit { AudioObjectRemovePropertyListenerBlock(object, &address, queue, block) }

    public static func devices(_ handler: @escaping () -> Void) -> HALListener {
        HALListener(selector: kAudioHardwarePropertyDevices, handler: handler)
    }

    /// Everything about one device that requires restarting or flagging capture.
    public static func changes(of device: AudioDeviceID, changed: @escaping () -> Void,
                               overload: @escaping () -> Void) -> [HALListener] {
        [kAudioDevicePropertyDeviceIsAlive, kAudioDevicePropertyNominalSampleRate,
         kAudioDevicePropertyBufferFrameSize].map {
            HALListener(object: device, selector: $0, handler: changed)
        } + [
            HALListener(object: device, selector: kAudioDevicePropertyStreamConfiguration,
                        scope: kAudioObjectPropertyScopeInput, handler: changed),
            HALListener(object: device, selector: kAudioDeviceProcessorOverload, handler: overload)
        ]
    }
}
