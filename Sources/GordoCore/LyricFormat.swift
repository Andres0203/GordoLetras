import Foundation

/// Optional attributes explicitly assigned to a UTF-16 selection.
public struct LyricAttributes: Codable, Equatable, Sendable {
    public var font: String?
    public var size: Int?
    public var bold: Bool?
    public var italic: Bool?
    public var underline: Bool?
    public var rgb: Int?
    public var alignment: Int?
    public init() {}
}

public struct LyricRun: Codable, Equatable, Sendable {
    public var location: Int
    public var length: Int
    public var attributes: LyricAttributes

    public init(location: Int, length: Int, attributes: LyricAttributes) {
        self.location = location
        self.length = length
        self.attributes = attributes
    }

    public func isValid(in text: String) -> Bool {
        guard location >= 0, length > 0, location <= text.utf16.count,
              length <= text.utf16.count - location,
              Range(NSRange(location: location, length: length), in: text) != nil,
              attributes.size.map({ (8...200).contains($0) }) ?? true,
              attributes.rgb.map({ (0...0xffffff).contains($0) }) ?? true,
              attributes.alignment.map({ (0...2).contains($0) }) ?? true else { return false }
        return true
    }
}
