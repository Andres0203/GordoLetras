import Foundation

/// A whole show in one file: songs, stored settings and the standby image.
/// A binary property list, so that settings keep their types.
public struct SessionFile {
    public static let fileExtension = "gordosesion"
    public static let maximumBytes = 500_000_000
    static let format = "gordoletras.session"
    static let version = 1

    public enum Failure: Error, Equatable, LocalizedError {
        case unrecognized
        case newerVersion(Int)
        case tooLarge

        public var errorDescription: String? {
            switch self {
            case .unrecognized: return "El archivo está dañado o no es una sesión de GordoLetras."
            case .newerVersion(let version): return "La sesión es de una versión más nueva (formato \(version))."
            case .tooLarge: return "El archivo es demasiado grande para ser una sesión."
            }
        }
    }

    public var songs: [Song]
    /// Property list values by settings key.
    public var settings: [String: Any]
    public var standbyImage: Data?

    public init(songs: [Song], settings: [String: Any], standbyImage: Data? = nil) {
        self.songs = songs
        self.settings = settings
        self.standbyImage = standbyImage
    }

    public func encoded() throws -> Data {
        var root: [String: Any] = ["format": Self.format, "version": Self.version,
                                   "songs": try SongArchive.encode(songs), "settings": settings]
        if let standbyImage { root["standby"] = standbyImage }
        return try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
    }

    /// All or nothing: a session with one invalid song is rejected whole.
    public init(data: Data) throws {
        guard data.count <= Self.maximumBytes else { throw Failure.tooLarge }
        guard let root = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil))
                as? [String: Any],
              root["format"] as? String == Self.format,
              let version = root["version"] as? Int else { throw Failure.unrecognized }
        guard version <= Self.version else { throw Failure.newerVersion(version) }
        guard let archive = root["songs"] as? Data,
              let settings = root["settings"] as? [String: Any] else { throw Failure.unrecognized }
        songs = try SongArchive.decode(archive)
        guard Set(songs.map(\.id)).count == songs.count else { throw Failure.unrecognized }
        self.settings = settings
        standbyImage = root["standby"] as? Data
    }
}
