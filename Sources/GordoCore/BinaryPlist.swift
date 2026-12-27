import Foundation

/// Minimal reader for `bplist00`, enough for keyed archives. It builds plain
/// values only and never instantiates classes named by the file.
struct BinaryPlist {
    indirect enum Value {
        case null, bool(Bool), int(Int), real(Double), string(String), data(Data)
        case uid(Int), array([Int]), dictionary([Int], [Int])
    }

    struct Malformed: Error {}

    private let bytes: [UInt8]
    private var offsets: [Int] = []
    private var referenceSize = 0
    private(set) var top = 0

    init(_ data: Data) throws {
        bytes = [UInt8](data)
        guard bytes.count > 40, bytes.starts(with: Array("bplist00".utf8)) else { throw Malformed() }
        let trailer = bytes.count - 32
        let offsetSize = Int(bytes[trailer + 6])
        referenceSize = Int(bytes[trailer + 7])
        let count = try integer(at: trailer + 8, size: 8)
        top = try integer(at: trailer + 16, size: 8)
        let table = try integer(at: trailer + 24, size: 8)
        guard count > 0, count <= bytes.count, top < count, offsetSize > 0, referenceSize > 0 else { throw Malformed() }
        offsets = try (0..<count).map { try integer(at: table + $0 * offsetSize, size: offsetSize) }
    }

    private func integer(at position: Int, size: Int) throws -> Int {
        guard size > 0, size <= 8, position >= 0, position <= bytes.count - size else { throw Malformed() }
        var value: UInt64 = 0
        for byte in bytes[position..<position + size] { value = value << 8 | UInt64(byte) }
        guard value <= UInt64(Int.max) else { throw Malformed() }
        return Int(value)
    }

    func value(_ index: Int) throws -> Value {
        guard offsets.indices.contains(index) else { throw Malformed() }
        var position = offsets[index]
        guard position >= 0, position < bytes.count else { throw Malformed() }
        let marker = bytes[position]
        let kind = marker >> 4
        var length = Int(marker & 0x0F)
        position += 1
        switch kind {
        case 0x0: return marker == 0x08 ? .bool(false) : marker == 0x09 ? .bool(true) : .null
        case 0x1: return .int(try integer(at: position, size: min(8, 1 << length)))
        case 0x2, 0x3:
            let size = 1 << length
            let raw = UInt64(bitPattern: Int64(truncatingIfNeeded: try bits(at: position, size: size)))
            return .real(size == 4 ? Double(Float(bitPattern: UInt32(truncatingIfNeeded: raw))) : Double(bitPattern: raw))
        case 0x8: return .uid(try integer(at: position, size: length + 1))
        default: break
        }
        if length == 0x0F {
            guard position < bytes.count, bytes[position] >> 4 == 0x1 else { throw Malformed() }
            let size = 1 << Int(bytes[position] & 0x0F)
            length = try integer(at: position + 1, size: size)
            position += 1 + size
        }
        guard length <= bytes.count else { throw Malformed() }
        func slice(_ count: Int) throws -> ArraySlice<UInt8> {
            guard count <= bytes.count - position else { throw Malformed() }
            return bytes[position..<position + count]
        }
        func references(_ start: Int) throws -> [Int] {
            try (0..<length).map { try integer(at: start + $0 * referenceSize, size: referenceSize) }
        }
        switch kind {
        case 0x4: return .data(Data(try slice(length)))
        case 0x5, 0x7: return .string(String(decoding: try slice(length), as: UTF8.self))
        case 0x6:
            let raw = try slice(length * 2)
            let units = stride(from: raw.startIndex, to: raw.endIndex, by: 2).map {
                UInt16(raw[$0]) << 8 | UInt16(raw[$0 + 1])
            }
            return .string(String(decoding: units, as: UTF16.self))
        case 0xA, 0xC: return .array(try references(position))
        case 0xD: return .dictionary(try references(position), try references(position + length * referenceSize))
        default: throw Malformed()
        }
    }

    private func bits(at position: Int, size: Int) throws -> Int64 {
        guard size == 4 || size == 8, position <= bytes.count - size else { throw Malformed() }
        var value: UInt64 = 0
        for byte in bytes[position..<position + size] { value = value << 8 | UInt64(byte) }
        return Int64(bitPattern: value)
    }

    /// The text of an `NSKeyedArchiver` root that is a string or attributed string.
    static func archivedString(_ data: Data) throws -> String {
        let plist = try BinaryPlist(data)
        func entries(_ index: Int) throws -> [String: Int] {
            guard case .dictionary(let keys, let values) = try plist.value(index) else { throw Malformed() }
            var result: [String: Int] = [:]
            for (key, value) in zip(keys, values) {
                if case .string(let name) = try plist.value(key) { result[name] = value }
            }
            return result
        }
        let file = try entries(plist.top)
        guard let objectsIndex = file["$objects"], case .array(let objects) = try plist.value(objectsIndex),
              let topIndex = file["$top"], let root = try entries(topIndex)["root"] else { throw Malformed() }

        func resolve(_ index: Int, depth: Int) throws -> String {
            guard depth < 8 else { throw Malformed() }
            switch try plist.value(index) {
            case .uid(let uid):
                guard objects.indices.contains(uid) else { throw Malformed() }
                return try resolve(objects[uid], depth: depth + 1)
            case .string(let text):
                return text == "$null" ? "" : text
            case .dictionary:
                let fields = try entries(index)
                guard let inner = fields["NS.string"] ?? fields["NSString"] else { throw Malformed() }
                return try resolve(inner, depth: depth + 1)
            default:
                throw Malformed()
            }
        }
        return try resolve(root, depth: 0)
    }
}
