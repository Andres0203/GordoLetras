import Foundation

public struct InputDeviceInfo: Equatable, Identifiable, Sendable {
    public var uid: String
    public var name: String
    public var inputChannels: Int
    public var sampleRate: Double
    public var bufferFrames: Int
    /// Device plus stream input latency, in frames.
    public var latencyFrames: Int

    public var id: String { uid }

    public init(uid: String, name: String, inputChannels: Int, sampleRate: Double,
                bufferFrames: Int, latencyFrames: Int) {
        self.uid = uid
        self.name = name
        self.inputChannels = inputChannels
        self.sampleRate = sampleRate
        self.bufferFrames = bufferFrames
        self.latencyFrames = latencyFrames
    }
}

/// Decides when capture must start, stop or restart. The user's choice is kept
/// across disconnections and no other device is ever substituted.
public struct CaptureSupervisor: Sendable {
    public enum Action: Equatable, Sendable {
        case none
        case start(InputDeviceInfo, channel: Int)
        case stop(reason: String)
    }

    public private(set) var selectedUID: String?
    public private(set) var channel = 0
    public private(set) var running: (device: InputDeviceInfo, channel: Int)?
    private var wanted = false

    public init() {}

    public mutating func select(uid: String?, channel: Int) {
        selectedUID = uid
        self.channel = max(0, channel)
    }

    public mutating func setWanted(_ on: Bool) { wanted = on }
    public var isWanted: Bool { wanted }

    /// The backend failed to start: forget it so the next change retries.
    public mutating func startFailed() { running = nil }

    public mutating func reconcile(devices: [InputDeviceInfo]) -> [Action] {
        let target = wanted ? devices.first { $0.uid == selectedUID && channel < $0.inputChannels } : nil
        if let current = running {
            if let target, target == current.device, channel == current.channel { return [.none] }
            running = nil
            var actions: [Action] = []
            if !wanted {
                actions.append(.stop(reason: "stopped by operator"))
            } else if !devices.contains(where: { $0.uid == current.device.uid }) {
                actions.append(.stop(reason: "device disconnected"))
            } else {
                actions.append(.stop(reason: "device or channel changed"))
            }
            if let target {
                running = (target, channel)
                actions.append(.start(target, channel: channel))
            }
            return actions
        }
        guard let target else { return [.none] }
        running = (target, channel)
        return [.start(target, channel: channel)]
    }
}

/// Keeps the HDMI output bound to one display identity.
public struct OutputSupervisor: Equatable, Sendable {
    public enum Status: String, Sendable {
        case closed = "Cerrada"
        case open = "Activa"
        case disconnected = "Pantalla desconectada"
    }

    public enum Action: Equatable, Sendable {
        case none
        case show(String)
        case hide
    }

    public private(set) var status = Status.closed
    public private(set) var targetID: String?

    public init() {}

    public mutating func open(id: String, available: [String]) -> Action {
        targetID = id
        guard available.contains(id) else {
            status = .disconnected
            return .hide
        }
        status = .open
        return .show(id)
    }

    public mutating func close() -> Action {
        status = .closed
        targetID = nil
        return .hide
    }

    /// Hides on loss of the target and restores on its return. Never moves the
    /// output to a different display.
    public mutating func screensChanged(available: [String]) -> Action {
        guard let targetID, status != .closed else { return .none }
        if available.contains(targetID) {
            // Re-apply even when already open: resolution or arrangement may differ.
            status = .open
            return .show(targetID)
        }
        status = .disconnected
        return .hide
    }
}
