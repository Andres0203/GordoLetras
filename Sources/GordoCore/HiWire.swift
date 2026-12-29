import CSQLite
import Foundation

/// Preserve the original records, including attributed text and unpaired timing
/// marks. This snapshot also identifies a reimport independently of local edits.
public struct HiWireSource: Codable, Hashable, Sendable {
    public let sourceID: UUID?
    public let row: Int64?
    public let title: String
    public let textArchive: Data?
    public let timelineArchive: Data?
    public let containsTimecodes: Bool
}

/// Reads the songs of a HiWire project (`.hwp`: a Core Data SQLite store).
/// The layout was observed in real files, not documented by HiWire.
public struct HiWireProject {
    public static let untimedSuffix = " (sin tiempos)"
    static let maximumBytes = 200_000_000

    public enum Failure: Error, LocalizedError {
        case unreadable(String)
        case notHiWire

        public var errorDescription: String? {
            switch self {
            case .unreadable(let detail): return "No se puede leer el proyecto de HiWire: \(detail)"
            case .notHiWire: return "El archivo no es un proyecto de HiWire reconocido."
            }
        }
    }

    public private(set) var songs: [Song] = []
    /// Songs with a time for each phrase; the rest are untimed.
    public private(set) var synced = 0
    public private(set) var notes: [String] = []

    public private(set) var partial = 0
    public var untimed: Int { songs.count - synced - partial }

    public static func isProject(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) == Data("SQLite format 3\0".utf8)
    }

    /// Works on a temporary copy, so the original is never touched.
    public init(contentsOf file: URL) throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("hiwire-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("project.sqlite")
        do {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= Self.maximumBytes else { throw Failure.unreadable("es demasiado grande") }
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.copyItem(at: file, to: copy)
            // Recent changes may still be in the write ahead log.
            let log = URL(fileURLWithPath: file.path + "-wal")
            if files.fileExists(atPath: log.path) {
                try files.copyItem(at: log, to: URL(fileURLWithPath: copy.path + "-wal"))
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.unreadable(error.localizedDescription)
        }
        try read(copy)
    }

    private mutating func read(_ database: URL) throws {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK
        else { throw Failure.unreadable("SQLite no lo abre") }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(handle, "SELECT ZNAME, ZUUID, ZTEXT, ZTIMELINE, Z_PK FROM ZSONG ORDER BY ZNAME, Z_PK",
                                 -1, &statement, nil) == SQLITE_OK
        else { throw Failure.notHiWire }

        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        func blob(_ column: Int32) -> Data? {
            guard let bytes = sqlite3_column_blob(statement, column) else { return nil }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }

        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            let rawTitle = text(0) ?? ""
            let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayTitle = title.isEmpty ? "Sin título" : title
            let id = text(1).flatMap(UUID.init(uuidString:))
            let textArchive = blob(2)
            let timelineArchive = blob(3)
            let lyrics = sqlite3_column_type(statement, 2) == SQLITE_TEXT
                ? (text(2) ?? "") : decode(textArchive, kind: "letra", title: displayTitle)
            let timeline = sqlite3_column_type(statement, 3) == SQLITE_TEXT
                ? (text(3) ?? "") : decode(timelineArchive, kind: "timeline", title: displayTitle)
            let entries = Self.entries(timeline)
            let source = HiWireSource(sourceID: id, row: id == nil ? sqlite3_column_int64(statement, 4) : nil,
                                      title: rawTitle, textArchive: textArchive, timelineArchive: timelineArchive,
                                      containsTimecodes: !entries.isEmpty)
            add(title: displayTitle, id: id ?? UUID(), lyrics: lyrics, entries: entries, source: source)
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw Failure.unreadable("el archivo está dañado") }
    }

    private mutating func decode(_ archive: Data?, kind: String, title: String) -> String {
        guard let archive else { return "" }
        do { return try BinaryPlist.archivedString(archive) }
        catch {
            notes.append("«\(title)»: \(kind) sin decodificar; se conserva el registro original.")
            return ""
        }
    }

    private struct Entry {
        let line: Int
        let seconds: Double
    }

    /// The singleton 0,0,0 is HiWire's empty timeline marker.
    private static func entries(_ timeline: String) -> [Entry] {
        let marks = timeline.split(separator: ";")
        if marks.count == 1 {
            let values = marks[0].split(separator: ",")
            if values.count == 3, Int(values[0]) == 0, Int(values[1]) == 0, Double(values[2]) == 0 {
                return []
            }
        }
        return marks.compactMap { item in
            let parts = item.split(separator: ",")
            guard parts.count == 3, let line = Int(parts[0]), line >= 0,
                  let seconds = Double(parts[2]), seconds >= 0, seconds < 86_400 else { return nil }
            return Entry(line: line, seconds: seconds)
        }
    }

    private mutating func add(title: String, id: UUID, lyrics: String, entries: [Entry], source: HiWireSource) {
        let rows = lyrics.replacingOccurrences(of: "\r\n", with: "\n")
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let offGrid = { (rate: Double) in
            entries.filter { abs($0.seconds * rate - ($0.seconds * rate).rounded()) > 0.25 }.count
        }
        let rate: FrameRate = offGrid(25) < offGrid(30) ? .fps25 : .fps30
        let byRow = Dictionary(grouping: entries, by: \.line)
        var firstFrame: Int?
        var lastOffset = -1
        var accepted = 0
        var lines: [SongLine] = []
        for (index, row) in rows.enumerated() {
            var text = row.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
            text = text.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            let marks = byRow[index] ?? []
            var line = SongLine(time: Timecode(), text: text)
            line.pendingTiming = true
            if marks.count == 1 {
                let frame = min(Int((marks[0].seconds * Double(rate.rawValue)).rounded()), rate.framesPerDay - 1)
                let offset = (frame - (firstFrame ?? frame) + rate.framesPerDay) % rate.framesPerDay
                if offset > lastOffset, offset < rate.framesPerDay / 2 {
                    firstFrame = firstFrame ?? frame
                    lastOffset = offset
                    line.time = Timecode(frameNumber: frame, rate: rate)
                    line.pendingTiming = nil
                    accepted += 1
                }
            }
            lines.append(line)
        }
        let song = Song(id: id, title: title, rate: rate, start: nil, lines: lines, hiWireSource: source)
        if accepted > 0 {
            if accepted == lines.count { synced += 1 } else { partial += 1 }
        }
        if entries.count > accepted {
            notes.append("«\(title)»: \(entries.count - accepted) marcas sin frase asignable; se conservan en el original HiWire.")
        }
        songs.append(song)
    }
}
