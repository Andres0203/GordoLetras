import Foundation

/// GordoLetras' own JSON format, used both by the library files and by export.
public enum SongArchive {
    public static let fileExtension = "gordoletras"
    static let format = "gordoletras.songs"
    static let version = 5

    public enum Failure: Error, Equatable, LocalizedError {
        case unrecognized
        case newerVersion(Int)
        case invalidSong(String)

        public var errorDescription: String? {
            switch self {
            case .unrecognized: return "El archivo está dañado o no es de GordoLetras."
            case .newerVersion(let version): return "El archivo es de una versión más nueva (formato \(version))."
            case .invalidSong(let detail): return "Canción no válida: \(detail)."
            }
        }
    }

    private struct Header: Codable {
        var format: String
        var version: Int
    }

    private struct Document: Codable {
        var format: String
        var version: Int
        var songs: [Record]
    }

    private struct Record: Codable {
        var id: UUID
        var title: String
        var frameRate: Int
        var start: String
        var lines: [Line]
        var cues: [SongCue]?
        var timing: SongTiming?
    }

    private struct Line: Codable {
        var tc: String
        var text: String
        var style: LineStyle?
        var disablesAutomaticGap: Bool?
        var gapEnd: Timecode?
        var localFormat: [LyricRun]?
        var pendingTiming: Bool?
    }

    public static func encode(_ songs: [Song]) throws -> Data {
        let records = songs.map { song in
            Record(id: song.id, title: song.title, frameRate: song.rate.rawValue,
                   start: song.start.description,
                   lines: song.lines.map { Line(tc: $0.time.description, text: $0.text, style: $0.style,
                                               disablesAutomaticGap: $0.disablesAutomaticGap, gapEnd: $0.gapEnd,
                                               localFormat: $0.localFormat, pendingTiming: $0.pendingTiming) },
                   cues: song.cues.isEmpty ? nil : song.cues, timing: song.timing)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let needsSongTimingOrLyricFormat = records.contains {
            $0.timing != nil || $0.lines.contains { $0.disablesAutomaticGap != nil || $0.gapEnd != nil || $0.localFormat != nil || $0.pendingTiming != nil }
        }
        let hasCueAppearance = records.contains { $0.cues?.contains { $0.appearance != nil } == true }
        let archiveVersion = hasCueAppearance ? version : needsSongTimingOrLyricFormat ? 4
            : records.contains { $0.cues != nil } ? 3 : 2
        return try encoder.encode(Document(format: format, version: archiveVersion, songs: records))
    }

    /// All or nothing: one invalid song rejects the whole document.
    public static func decode(_ data: Data) throws -> [Song] {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.format == format
        else { throw Failure.unrecognized }
        guard header.version <= version else { throw Failure.newerVersion(header.version) }
        guard header.version >= 1, let document = try? decoder.decode(Document.self, from: data) else { throw Failure.unrecognized }
        return try document.songs.map { record in
            guard let rate = FrameRate(rawValue: record.frameRate),
                  let start = SongText.timecode(record.start, rate: rate)
            else { throw Failure.invalidSong("«\(record.title)»: frame rate o TC de inicio") }
            let lines = try record.lines.map { line -> SongLine in
                guard let time = SongText.timecode(line.tc, rate: rate)
                else { throw Failure.invalidSong("«\(record.title)»: TC «\(line.tc)»") }
                var result = SongLine(time: time, text: line.text)
                result.style = line.style ?? LineStyle()
                result.disablesAutomaticGap = line.disablesAutomaticGap
                result.gapEnd = line.gapEnd
                result.localFormat = line.localFormat
                result.pendingTiming = line.pendingTiming
                guard (8...200).contains(result.style.size), (0...0xffffff).contains(result.style.rgb) else { throw Failure.invalidSong("Estilo no válido") }
                return result
            }
            let song = Song(id: record.id, title: record.title, rate: rate, start: start, lines: lines, cues: record.cues ?? [], timing: record.timing)
            if let problem = song.problems().first {
                throw Failure.invalidSong("«\(record.title)»: \(problem.reason)")
            }
            return song
        }
    }
}
