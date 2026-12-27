import CSQLite
import Foundation

/// Reads the songs of a HiWire project (`.hwp`: a Core Data SQLite store).
/// The layout was observed in real files, not documented by HiWire.
public struct HiWireProject {
    public static let untimedSuffix = " (sin tiempos)"
    /// Untimed lyrics are parked where no show reaches them.
    static let untimedStartSeconds = 23 * 3600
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

    public var untimed: Int { songs.count - synced }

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
        guard sqlite3_prepare_v2(handle, "SELECT ZNAME, ZUUID, ZTEXT, ZTIMELINE FROM ZSONG ORDER BY ZNAME, Z_PK",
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
            let name = (text(0) ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let title = name.isEmpty ? "Sin título" : name
            do {
                let lyrics = try blob(2).map(BinaryPlist.archivedString) ?? ""
                let timeline = try blob(3).map(BinaryPlist.archivedString) ?? ""
                add(title: title, id: text(1).flatMap(UUID.init(uuidString:)) ?? UUID(),
                    lyrics: lyrics, timeline: timeline)
            } catch {
                notes.append("«\(title)»: datos no reconocidos; omitida.")
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw Failure.unreadable("el archivo está dañado") }
    }

    private struct Entry {
        var line: Int
        var seconds: Double
    }

    /// "line,type,seconds;…" — the meaning of `type` is unknown and unused.
    private static func entries(_ timeline: String) -> [Entry] {
        timeline.split(separator: ";").compactMap { item in
            let parts = item.split(separator: ",")
            guard parts.count == 3, let line = Int(parts[0]), line >= 0,
                  let seconds = Double(parts[2]), seconds >= 0, seconds < 86_400 else { return nil }
            return Entry(line: line, seconds: seconds)
        }
    }

    private mutating func add(title: String, id: UUID, lyrics: String, timeline: String) {
        let rows = lyrics.replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let entries = Self.entries(timeline)
        let song = entries.count >= 2 ? timed(title, id, rows, entries) : untimedSong(title, id, rows)
        if let problem = song.problems().first {
            notes.append("«\(title)»: \(problem.reason); omitida.")
            return
        }
        if entries.count >= 2 { synced += 1 }
        songs.append(song)
    }

    /// A row that looks like a timecode cannot start a continuation line.
    private static func phrase(_ rows: ArraySlice<String>) -> String {
        rows.filter { !$0.isEmpty }.reduce("") { text, row in
            if text.isEmpty { return row }
            return text + (SongText.looksLikeTimecode(row) ? " " : "\n") + row
        }
    }

    private mutating func timed(_ title: String, _ id: UUID, _ rows: [String], _ entries: [Entry]) -> Song {
        // Times seen so far are multiples of 1/30; pick the rate that fits best.
        let offGrid = { (rate: Double) in
            entries.filter { abs($0.seconds * rate - ($0.seconds * rate).rounded()) > 0.25 }.count
        }
        let rate: FrameRate = offGrid(25) < offGrid(30) ? .fps25 : .fps30
        let frames = entries.map { min(Int(($0.seconds * Double(rate.rawValue)).rounded()), rate.framesPerDay - 1) }
        let start = frames[0] / (60 * rate.rawValue) * 60 * rate.rawValue
        var lines: [SongLine] = []
        var previous = -1
        var dropped = 0
        for (index, entry) in entries.enumerated() {
            let offset = frames[index] - start
            guard offset > previous, offset < rate.framesPerDay / 2 else {
                dropped += 1
                continue
            }
            previous = offset
            // Untimed rows stay with the phrase before them; the first also takes any above it.
            let from = min(index == 0 ? 0 : entry.line, rows.count)
            let to = index + 1 < entries.count ? min(max(entries[index + 1].line, from), rows.count) : rows.count
            lines.append(SongLine(time: Timecode(frameNumber: frames[index], rate: rate),
                                  text: Self.phrase(rows[from..<to])))
        }
        if dropped > 0 { notes.append("«\(title)»: \(dropped) tiempos fuera de orden, omitidos.") }
        return Song(id: id, title: title, rate: rate, start: Timecode(frameNumber: start, rate: rate), lines: lines)
    }

    /// Lyrics only: phrases of up to two rows, one per second from 23:00:00.
    private func untimedSong(_ title: String, _ id: UUID, _ rows: [String]) -> Song {
        var phrases: [String] = []
        var block: [String] = []
        for row in rows + [""] {
            if !row.isEmpty { block.append(row) }
            if !block.isEmpty, row.isEmpty || block.count == 2 {
                phrases.append(Self.phrase(block[...]))
                block = []
            }
        }
        let rate = FrameRate.fps30
        let start = Self.untimedStartSeconds * rate.rawValue
        let lines = phrases.enumerated().map {
            SongLine(time: Timecode(frameNumber: start + $0.offset * rate.rawValue, rate: rate), text: $0.element)
        }
        return Song(id: id, title: title + Self.untimedSuffix, rate: rate,
                    start: Timecode(frameNumber: start, rate: rate), lines: lines)
    }
}
