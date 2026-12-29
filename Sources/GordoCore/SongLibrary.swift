import Foundation

/// Songs on disk, one file each plus a backup, so that damage to one file never
/// affects the others:
///
///     <id>.json      current version
///     <id>.json.bak  previous version (a copy of the current one for a new song)
///
/// Every write goes to a temporary file, is synced and then renamed into place.
public struct SongLibrary {
    public static let maximumImportBytes = 10_000_000

    public enum Failure: Error, LocalizedError {
        case invalid(SongProblem)
        case tooLarge
        case write(String)

        public var errorDescription: String? {
            switch self {
            case .invalid(let problem): return "No se puede guardar: \(problem.reason)."
            case .tooLarge: return "El archivo es demasiado grande para ser una biblioteca."
            case .write(let detail): return "No se pudo escribir en disco: \(detail)"
            }
        }
    }

    public let directory: URL
    public private(set) var songs: [Song] = []
    /// What had to be recovered or skipped while opening.
    public private(set) var warnings: [String] = []

    private enum Stored {
        case valid(Song, Data)
        case missing
        case damaged
        /// Unreadable or written by a newer version: must be left untouched.
        case preserved(String)
    }

    /// Never fails: problems are reported in `warnings`.
    public init(directory: URL) {
        self.directory = directory
        let files = FileManager.default
        let names: [String]
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            names = try files.contentsOfDirectory(atPath: directory.path)
        } catch {
            warnings.append("No se puede abrir la biblioteca: \(error.localizedDescription)")
            return
        }
        let ids = Set(names.compactMap { name -> UUID? in
            for suffix in [".json", ".json.bak"] where name.hasSuffix(suffix) {
                return UUID(uuidString: String(name.dropLast(suffix.count)))
            }
            return nil
        })
        for id in ids.sorted(by: { $0.uuidString < $1.uuidString }) { load(id) }
        sort()
    }

    public func song(_ id: UUID) -> Song? { songs.first { $0.id == id } }

    public mutating func save(_ song: Song) throws {
        if let problem = song.problems().first { throw Failure.invalid(problem) }
        let data = try SongArchive.encode([song])
        let primary = url(song.id), backup = backupURL(song.id)
        // The backup is only replaced by something known to be good.
        if case .valid(_, let previous) = read(primary, id: song.id) {
            try write(previous, to: backup)
        } else if case .valid = read(backup, id: song.id) {
            // Keep it.
        } else {
            try write(data, to: backup)
        }
        try write(data, to: primary)
        songs.removeAll { $0.id == song.id }
        songs.append(song)
        sort()
    }

    public mutating func delete(_ id: UUID) throws {
        // Backup first: an interrupted deletion leaves the song, never a ghost.
        for file in [backupURL(id), url(id)] where FileManager.default.fileExists(atPath: file.path) {
            do { try FileManager.default.removeItem(at: file) }
            catch { throw Failure.write(error.localizedDescription) }
        }
        songs.removeAll { $0.id == id }
    }

    /// Exact copies only. A shared title never suffices to remove a song.
    public func duplicates(keeping preferred: [UUID]) -> [UUID: UUID] {
        var replacements: [UUID: UUID] = [:]
        for group in Dictionary(grouping: songs, by: \.title).values where group.count > 1 {
            var keepers: [Song] = []
            let ordered = preferred.compactMap { id in group.first { $0.id == id } }
                + group.filter { !preferred.contains($0.id) }
            for song in ordered {
                if let match = keepers.first(where: { Self.sameRepertoireEntry($0, song) }) {
                    replacements[song.id] = match.id
                } else {
                    keepers.append(song)
                }
            }
        }
        return replacements
    }

    private static func sameRepertoireEntry(_ lhs: Song, _ rhs: Song) -> Bool {
        guard lhs.title == rhs.title, lhs.rate == rhs.rate, lhs.startTimecode == rhs.startTimecode,
              lhs.timing == rhs.timing, lhs.lines == rhs.lines, lhs.cues.count == rhs.cues.count else { return false }
        return zip(lhs.cues, rhs.cues).allSatisfy { original, copy in
            var compared = copy
            compared.id = original.id
            return original == compared
        }
    }

    public func export(_ ids: [UUID]) throws -> Data {
        try SongArchive.encode(songs.filter { ids.contains($0.id) })
    }

    /// Adds every song in the document or none. Existing songs are never
    /// overwritten: a clashing identifier gets a new one.
    @discardableResult
    public mutating func importSongs(from data: Data) throws -> [Song] {
        guard data.count <= Self.maximumImportBytes else { throw Failure.tooLarge }
        var added: [Song] = []
        do {
            for var song in try SongArchive.decode(data) {
                if FileManager.default.fileExists(atPath: url(song.id).path)
                    || FileManager.default.fileExists(atPath: backupURL(song.id).path) {
                    song.id = UUID()
                }
                added.append(song)
                try save(song)
            }
        } catch {
            for song in added { try? delete(song.id) }
            throw error
        }
        return added
    }

    /// Leaves the library holding exactly `replacement`, keeping identifiers so
    /// that setlists still match. Songs are written before any is removed.
    public mutating func replaceAll(_ replacement: [Song]) throws {
        for song in replacement {
            if let problem = song.problems().first { throw Failure.invalid(problem) }
        }
        let previous = songs.map(\.id)
        for song in replacement { try save(song) }
        let kept = Set(replacement.map(\.id))
        for id in previous where !kept.contains(id) { try delete(id) }
    }

    public struct HiWirePlan {
        public var new: [Song] = []
        public var unchanged = 0
        public var protectedLegacy = 0
    }

    /// Compare source records, not edited lyrics or titles. New source versions
    /// become separate songs. Older imports with a matching UUID are protected.
    public func planHiWire(for incoming: [Song]) -> HiWirePlan {
        var sources = Set(songs.compactMap(\.hiWireSource))
        let legacy = Set(songs.filter { $0.hiWireSource == nil }.map(\.id))
        var occupied = Set(songs.map(\.id))
        var plan = HiWirePlan()
        for var song in incoming {
            guard let source = song.hiWireSource else { continue }
            if !sources.insert(source).inserted {
                plan.unchanged += 1
                continue
            }
            if let id = source.sourceID, legacy.contains(id) {
                plan.protectedLegacy += 1
                continue
            }
            while occupied.contains(song.id) { song.id = UUID() }
            occupied.insert(song.id)
            plan.new.append(song)
        }
        return plan
    }

    // MARK: Files

    private func url(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).json") }
    private func backupURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).json.bak") }

    private mutating func sort() {
        songs.sort {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
    }

    private func read(_ file: URL, id: UUID) -> Stored {
        guard FileManager.default.fileExists(atPath: file.path) else { return .missing }
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch { return .preserved("no se puede leer (\(error.localizedDescription))") }
        do {
            let found = try SongArchive.decode(data)
            guard found.count == 1, found[0].id == id else { return .damaged }
            return .valid(found[0], data)
        } catch SongArchive.Failure.newerVersion(let version) {
            return .preserved("es de una versión más nueva (formato \(version))")
        } catch {
            return .damaged
        }
    }

    private mutating func load(_ id: UUID) {
        let primary = url(id)
        let name = primary.lastPathComponent
        let state = read(primary, id: id)
        switch state {
        case .valid(let song, _):
            songs.append(song)
        case .preserved(let reason):
            warnings.append("\(name) \(reason); no se ha tocado.")
        case .missing, .damaged:
            guard case .valid(let song, let data) = read(backupURL(id), id: id) else {
                warnings.append("\(name) está dañado y no hay respaldo válido; no se ha tocado.")
                return
            }
            songs.append(song)
            do {
                if case .damaged = state { try setAside(primary) }
                try write(data, to: primary)
                warnings.append("«\(song.title)» recuperada del respaldo: revisa los últimos cambios.")
            } catch {
                warnings.append("«\(song.title)» leída del respaldo, pero no se pudo reparar: "
                                + error.localizedDescription)
            }
        }
    }

    /// Keeps the damaged file for inspection, never replacing an earlier one.
    private func setAside(_ file: URL) throws {
        var number = 1
        var target = file.appendingPathExtension("damaged")
        while FileManager.default.fileExists(atPath: target.path) {
            number += 1
            target = file.appendingPathExtension("damaged\(number)")
        }
        try FileManager.default.moveItem(at: file, to: target)
    }

    private func write(_ data: Data, to file: URL) throws {
        let temporary = file.appendingPathExtension("tmp")
        do {
            try data.write(to: temporary)
            let handle = try FileHandle(forWritingTo: temporary)
            defer { try? handle.close() }
            try handle.synchronize()
            guard rename(temporary.path, file.path) == 0 else {
                throw Failure.write(String(cString: strerror(errno)))
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.write(error.localizedDescription)
        }
    }
}
