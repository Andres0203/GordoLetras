import Darwin

public struct InterfaceReading {
    public var name: String
    public var isActive: Bool
    public var megabits: Int
    public var inputErrors: UInt32
    public var outputErrors: UInt32
    public var inputDrops: UInt32
}

public enum NetworkStatus {
    /// Ethernet and Wi-Fi interfaces ("en…") with their link counters.
    public static func interfaces() -> [InterfaceReading] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var found: [InterfaceReading] = []
        var cursor = list
        while let entry = cursor?.pointee {
            cursor = entry.ifa_next
            // Only the link level entry carries the counters.
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  let raw = entry.ifa_data else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let data = raw.assumingMemoryBound(to: if_data.self).pointee
            let active = entry.ifa_flags & UInt32(IFF_UP) != 0 && entry.ifa_flags & UInt32(IFF_RUNNING) != 0
            found.append(InterfaceReading(
                name: name, isActive: active, megabits: Int(data.ifi_baudrate / 1_000_000),
                inputErrors: data.ifi_ierrors, outputErrors: data.ifi_oerrors, inputDrops: data.ifi_iqdrops))
        }
        return found.sorted { $0.name < $1.name }
    }
}
