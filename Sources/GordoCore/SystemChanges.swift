import Foundation

/// A wired or wireless interface as seen by the Mac. No addresses are kept:
/// logs get shared.
public struct NetworkInterface: Equatable, Sendable {
    public var name: String
    public var isActive: Bool
    public var megabits: Int
    public var inputErrors: UInt32
    public var outputErrors: UInt32
    public var inputDrops: UInt32

    public init(name: String, isActive: Bool, megabits: Int = 0, inputErrors: UInt32 = 0,
                outputErrors: UInt32 = 0, inputDrops: UInt32 = 0) {
        self.name = name
        self.isActive = isActive
        self.megabits = megabits
        self.inputErrors = inputErrors
        self.outputErrors = outputErrors
        self.inputDrops = inputDrops
    }

    public var summary: String {
        "\(name) \(isActive ? "activa \(megabits) Mb/s" : "inactiva"), errores entrada \(inputErrors) "
            + "salida \(outputErrors), descartes \(inputDrops)"
    }

    /// Link changes, speed changes and new errors since `old`.
    public static func changes(from old: [NetworkInterface], to new: [NetworkInterface]) -> [String] {
        var found: [String] = []
        for now in new {
            guard let before = old.first(where: { $0.name == now.name }) else {
                found.append("aparece \(now.summary)")
                continue
            }
            if before.isActive != now.isActive || (now.isActive && before.megabits != now.megabits) {
                found.append("enlace \(now.summary)")
            }
            for (label, a, b) in [("errores de entrada", before.inputErrors, now.inputErrors),
                                  ("errores de salida", before.outputErrors, now.outputErrors),
                                  ("descartes", before.inputDrops, now.inputDrops)] where b > a {
                found.append("\(now.name): +\(b - a) \(label)")
            }
        }
        for gone in old where !new.contains(where: { $0.name == gone.name }) {
            found.append("desaparece \(gone.name)")
        }
        return found
    }
}

extension InputDeviceInfo {
    public var summary: String {
        "\(name): \(inputChannels) canales, \(Int(sampleRate)) Hz, buffer \(bufferFrames), latencia \(latencyFrames)"
    }

    /// Audio inputs that appeared, vanished or changed format.
    public static func changes(from old: [InputDeviceInfo], to new: [InputDeviceInfo]) -> [String] {
        var found: [String] = []
        for device in new {
            if let before = old.first(where: { $0.uid == device.uid }) {
                if before != device { found.append("cambia \(device.summary)") }
            } else {
                found.append("aparece \(device.summary)")
            }
        }
        for gone in old where !new.contains(where: { $0.uid == gone.uid }) {
            found.append("desaparece \(gone.name)")
        }
        return found
    }
}
