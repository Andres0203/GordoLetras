import AppKit
import GordoCore
import UniformTypeIdentifiers

/// What the editor shows, as text, until it is saved.
struct SongDraft: Equatable {
    var title = ""
    var start = ""
    var rate = FrameRate.fps25
    var lines: [SongLine] = []
    var cues: [SongCue] = []
    var timing: SongTiming?

    init() {}

    init(_ song: Song) {
        title = song.title
        start = song.isLegacyHiWirePlaceholder ? "" : song.startTimecode?.description ?? ""
        rate = song.rate
        lines = song.isLegacyHiWirePlaceholder ? song.lines.map { line in
            var unstamped = line
            unstamped.time = Timecode()
            unstamped.pendingTiming = true
            return unstamped
        } : song.lines
        cues = song.cues
        timing = song.timing
    }
}

extension SongDraft {
    mutating func replaceTimedLines(with updated: [SongLine]) {
        var index = 0
        var result: [SongLine] = []
        for line in lines {
            if !line.isTimed {
                result.append(line)
            } else if index < updated.count {
                result.append(updated[index])
                index += 1
            }
        }
        result.append(contentsOf: updated.dropFirst(index))
        lines = result
    }

    func editKey(from old: SongDraft) -> String? {
        if rate != old.rate || cues != old.cues || timing != old.timing { return nil }
        if lines == old.lines {
            if start == old.start { return "title" }
            return title == old.title ? "start" : nil
        }
        return title == old.title && start == old.start ? lines.editKey(from: old.lines) : nil
    }
}

/// Library and active song. The show keeps the version that was activated:
/// saving never changes what is on stage until the operator activates again.
@MainActor
final class LibraryModel: ObservableObject {
    @Published private(set) var songs: [Song] = [] {
        didSet {
            songVersions = SetlistSongRow.versions(in: songs)
            if !publishingToStage { onSongsChanged(songs) }
        }
    }
    private(set) var songVersions: [UUID: String] = [:]
    @Published private(set) var setlists: [ShowSetlist] = []
    @Published private(set) var selectedSetlist: UUID?

    var setlistSongs: [Song] {
        guard let setlist = setlists.first(where: { $0.id == selectedSetlist }) else { return [] }
        return setlist.songs.compactMap { library.song($0) }
    }

    func selectSetlist(_ id: UUID?) {
        selectedSetlist = setlists.contains { $0.id == id } ? id : nil
        defaults.set(selectedSetlist?.uuidString, forKey: "selectedSetlist")
    }

    func saveSetlists(_ values: [ShowSetlist]) {
        guard !live, let data = try? JSONEncoder().encode(values) else { return }
        setlists = values
        defaults.set(data, forKey: "showSetlists")
        selectSetlist(selectedSetlist ?? values.first?.id)
    }

    @Published private(set) var warnings: [String] = []
    @Published private(set) var active: Song?
    @Published private(set) var selection: UUID?
    @Published var live = false
    @Published var revision = UUID()
    @Published private var history = EditHistory<SongDraft>()
    var canUndo: Bool { !history.previous.isEmpty }
    var canRedo: Bool { !history.next.isEmpty }
    private var restoring = false
    @Published var draft = SongDraft() {
        didSet {
            guard !restoring, oldValue != draft else { return }
            history.record(oldValue, key: draft.editKey(from: oldValue),
                           at: ProcessInfo.processInfo.systemUptime)
            errors = []
            message = ""
        }
    }

    func restore(redo: Bool) {
        guard let value = redo ? history.redo(from: draft) : history.undo(from: draft) else { return }
        replaceDraft(value)
        errors = []
        message = ""
    }

    /// Changes the draft without creating an undo step.
    private func replaceDraft(_ value: SongDraft) {
        restoring = true
        draft = value
        restoring = false
    }
    @Published private(set) var savedDraft = SongDraft()
    @Published var errors: [String] = []
    @Published var message = ""

    /// A HiWire project that has been read and awaits the operator's decision.
    struct HiWireImport {
        var plan: SongLibrary.HiWirePlan
        var synced: Int
        var partial: Int
        var untimed: Int
        var notes: [String]
    }
    @Published var pendingHiWire: HiWireImport?

    private var publishingToStage = false
    var onApplyToStage: ([Song], UUID) -> Void = { _, _ in }
    var onSongsChanged: ([Song]) -> Void = { _ in }
    var captureTimecode: (FrameRate) -> Timecode? = { _ in nil }
    var onSelectSong: (UUID?) -> Void = { _ in }

    private var library: SongLibrary
    private let defaults: UserDefaults
    private static let activeKey = "activeSong"

    init(defaults: UserDefaults, songsDirectory: URL? = nil) {
        self.defaults = defaults
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        library = SongLibrary(directory: songsDirectory ?? support.appendingPathComponent("GordoLetras/Songs", isDirectory: true))
        songs = library.songs
        songVersions = SetlistSongRow.versions(in: songs)
        warnings = library.warnings
        reloadSetlists()
    }

    func reloadSetlists() {
        setlists = []
        selectedSetlist = nil
        if let data = defaults.data(forKey: "showSetlists") {
            do { setlists = try JSONDecoder().decode([ShowSetlist].self, from: data) }
            catch { warnings.append("No se pudieron cargar los setlists guardados.") }
        }
        if let raw = defaults.string(forKey: "selectedSetlist"), let id = UUID(uuidString: raw),
           setlists.contains(where: { $0.id == id }) {
            selectedSetlist = id
        }
    }

    /// Opening a session. Takes the song off stage and discards the editor.
    func replaceSongs(with replacement: [Song]) throws {
        guard !live else { return }
        deactivate()
        select(nil)
        defer { songs = library.songs }
        try library.replaceAll(replacement)
    }

    var isDirty: Bool { draft != savedDraft }
    /// The active song was saved with changes that are not on stage yet.
    var activeIsStale: Bool {
        guard let active, let stored = library.song(active.id) else { return false }
        return stored != active
    }

    /// Reopen the last manually selected song in the editor while the show starts in Auto.
    func restoreSelection() {
        guard let text = defaults.string(forKey: Self.activeKey), let id = UUID(uuidString: text) else { return }
        guard library.song(id) != nil else {
            warnings.append("La canción que estaba activa no se ha podido cargar.")
            return
        }
        select(id)
    }

    /// Discards the draft: the view asks first when it is dirty.
    func select(_ id: UUID?) {
        selection = id
        savedDraft = id.flatMap { library.song($0) }.map(SongDraft.init) ?? SongDraft()
        draft = savedDraft
        history = EditHistory()
        revision = UUID()
        errors = []
        message = ""
    }

    func create(_ song: Song) {
        guard !live else { return }
        do {
            try library.save(song)
            songs = library.songs
            select(song.id)
        } catch {
            message = error.localizedDescription
        }
    }

    func save(applyToStage: Bool = false) {
        guard !live || applyToStage else { return }
        guard let id = selection, let existing = library.song(id) else { return }
        let startInput = draft.start.trimmingCharacters(in: .whitespaces)
        let start = SongText.timecode(startInput, rate: draft.rate)
        guard startInput.isEmpty || start != nil else {
            errors = ["TC de inicio no válido: se espera HH:MM:SS:FF."]
            return
        }
        let song = Song(id: id, title: draft.title, rate: draft.rate, start: start, lines: draft.lines,
                        cues: draft.cues, timing: draft.timing, hiWireSource: existing.hiWireSource).normalized()
        do {
            errors = song.problemDescriptions()
            guard errors.isEmpty else { return }
            try library.save(song)
            if applyToStage { publishSongs(for: song.id) }
            else { songs = library.songs }
            // Show exactly what was stored.
            var stored = draft
            stored.title = song.title
            stored.start = song.startTimecode?.description ?? ""
            stored.lines = song.lines
            replaceDraft(stored)
            savedDraft = stored
            history.breakGroup()
            message = applyToStage ? "Cambios aplicados a salida." : activeIsStale && active?.id == id
                ? "Guardada. La salida sigue con la versión anterior hasta que la vuelvas a activar."
                : "Guardada."
        } catch {
            errors = [error.localizedDescription]
        }
    }

    var selectionIsOnStage: Bool { selection != nil && active?.id == selection }

    /// One action to make the edited lyrics effective on stage, saving first if needed.
    func applyToStage() {
        guard let id = selection, library.song(id) != nil else { return }
        if isDirty {
            save(applyToStage: true)
            guard !isDirty else { return }
        } else {
            // Publishing without saving keeps the previous version as backup.
            publishSongs(for: id)
        }
        message = selectionIsOnStage ? "Cambios aplicados a salida."
            : "Guardada. Actívala para verla en la salida."
    }

    func applyTimeline(_ updated: Song, replacing original: Song) -> Bool {
        guard active?.id == original.id, library.song(original.id) == original,
              // Without an explicit origin, `start` is the first phrase. Cues count from it,
              // so it may only move when there are none to drag along.
              updated.start == original.start || updated.cues.isEmpty,
              updated.id == original.id, updated.startTimecode == original.startTimecode, updated.rate == original.rate,
              SongRange(updated) == SongRange(original), updated.problems().isEmpty,
              selection != original.id || !isDirty else { return false }
        do {
            try library.save(updated)
            publishSongs(for: updated.id)
            if selection == updated.id { select(updated.id) }
            return true
        } catch {
            return false
        }
    }

    private func publishSongs(for id: UUID) {
        publishingToStage = true
        songs = library.songs
        publishingToStage = false
        onApplyToStage(songs, id)
    }

    func activate() {
        guard !isDirty, let id = selection, library.song(id) != nil else { return }
        onSelectSong(id)
        message = "Seleccionada en Manual."
    }

    func deactivate() {
        onSelectSong(nil)
        message = ""
    }

    func setOnStage(_ song: Song?) { active = song }

    func rememberSelection(_ id: UUID?) {
        defaults.set(id?.uuidString, forKey: Self.activeKey)
    }

    func deleteSong(_ id: UUID) {
        guard !live, let song = library.song(id) else { return }
        do {
            try library.delete(id)
            if active?.id == id { deactivate() }
            if selection == id { select(nil) }
            updateSetlists(removed: [id], replacements: [:])
            songs = library.songs
            message = "Eliminada: «\(song.title)»."
        } catch {
            message = error.localizedDescription
        }
    }

    var duplicateSongs: [UUID: UUID] {
        library.duplicates(keeping: [active?.id, selection].compactMap { $0 }.reduce(into: [UUID]()) {
            if !$0.contains($1) { $0.append($1) }
        })
    }

    func cleanSetlist(all: Bool) {
        guard !live, !isDirty else { return }
        let replacements = all ? [:] : duplicateSongs
        let ids = all ? songs.map(\.id) : Array(replacements.keys)
        guard !ids.isEmpty else { return }
        var removed = Set<UUID>()
        var failures: [String] = []
        for id in ids {
            let title = library.song(id)?.title ?? id.uuidString
            do {
                try library.delete(id)
                removed.insert(id)
            } catch {
                failures.append("«\(title)»: \(error.localizedDescription)")
            }
        }
        if let active, removed.contains(active.id) { deactivate() }
        if let selection, removed.contains(selection) { select(replacements[selection]) }
        updateSetlists(removed: removed, replacements: replacements)
        songs = library.songs
        errors = failures
        message = "Canciones eliminadas: \(removed.count)."
    }

    private func updateSetlists(removed: Set<UUID>, replacements: [UUID: UUID]) {
        saveSetlists(setlists.map { list in
            var updated = list
            var seen = Set<UUID>()
            updated.songs = list.songs.compactMap { id in
                guard removed.contains(id) else { return id }
                return replacements[id]
            }.filter { seen.insert($0).inserted }
            return updated
        })
    }

    // MARK: Files. Panels are not modal so the show keeps running behind them.

    func export(all: Bool) {
        let ids = all ? songs.map(\.id) : [selection].compactMap { $0 }
        guard !ids.isEmpty else { return }
        let panel = NSSavePanel()
        let name = all ? "biblioteca" : library.song(ids[0])?.title ?? "cancion"
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-")
        panel.allowedContentTypes = Self.contentTypes
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                do {
                    try self.library.export(ids).write(to: url, options: .atomic)
                    self.message = "Exportada: \(url.lastPathComponent)"
                } catch {
                    self.message = "No se pudo exportar: \(error.localizedDescription)"
                }
            }
        }
    }

    func importFile(includingFolders: Bool = false) {
        guard !live else { return }
        let panel = NSOpenPanel()
        // No type filter: it greyed out valid files. The content is validated instead.
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = includingFolders
        if includingFolders { panel.prompt = "Importar todo" }
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK else { return }
                self.importFiles(panel.urls)
            }
        }
    }

    /// Each file is imported whole or not at all; a bad one does not stop the rest.
    private func importFiles(_ urls: [URL]) {
        guard !live else { return }
        var added = 0
        var failures: [String] = []
        var projects: [HiWireProject] = []
        let input = urls.flatMap { url -> [URL] in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return [url] }
            do {
                return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                                   options: [.skipsHiddenFiles])
                    .filter { file in
                        ["hwp", "gordoletras", "json"].contains(file.pathExtension.lowercased())
                            && (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                    }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                return []
            }
        }
        for url in input {
            do {
                if HiWireProject.isProject(url) {
                    projects.append(try HiWireProject(contentsOf: url))
                    continue
                }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= SongLibrary.maximumImportBytes else { throw SongLibrary.Failure.tooLarge }
                added += try library.importSongs(from: Data(contentsOf: url)).count
            } catch {
                failures.append("\(url.lastPathComponent) no se ha importado: \(error.localizedDescription)")
            }
        }
        if !projects.isEmpty {
            pendingHiWire = HiWireImport(plan: library.planHiWire(for: projects.flatMap(\.songs)),
                                         synced: projects.reduce(0) { $0 + $1.synced },
                                         partial: projects.reduce(0) { $0 + $1.partial },
                                         untimed: projects.reduce(0) { $0 + $1.untimed },
                                         notes: failures + projects.flatMap(\.notes))
        }
        songs = library.songs
        errors = failures
        message = "Importadas: \(added). Las canciones guardadas están disponibles en el operador."
    }

    func applyHiWire() {
        guard !live, let pending = pendingHiWire else { return }
        pendingHiWire = nil
        var added = 0
        var failures = pending.notes
        // Other imports or saves may have occurred while the confirmation was open.
        for song in library.planHiWire(for: pending.plan.new).new {
            do {
                try library.save(song)
                added += 1
            } catch {
                failures.append("«\(song.title)»: \(error.localizedDescription)")
            }
        }
        songs = library.songs
        errors = failures
        message = "HiWire: \(added) importadas, \(pending.plan.unchanged) ya importadas, \(pending.plan.protectedLegacy) conservadas."
    }

    private static var contentTypes: [UTType] {
        [UTType(filenameExtension: SongArchive.fileExtension), .json].compactMap { $0 }
    }
}
