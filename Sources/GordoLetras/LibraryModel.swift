import AppKit
import GordoCore
import UniformTypeIdentifiers

/// What the editor shows, as text, until it is saved.
struct SongDraft: Equatable {
    var title = ""
    var start = ""
    var rate = FrameRate.fps25
    var body = ""

    init() {}

    init(_ song: Song) {
        title = song.title
        start = song.start.description
        rate = song.rate
        body = SongText.format(song.lines)
    }
}

/// Library and active song. The show keeps the version that was activated:
/// saving never changes what is on stage until the operator activates again.
@MainActor
final class LibraryModel: ObservableObject {
    @Published private(set) var songs: [Song] = []
    @Published private(set) var warnings: [String] = []
    @Published private(set) var active: Song?
    @Published private(set) var selection: UUID?
    @Published var draft = SongDraft()
    @Published private(set) var savedDraft = SongDraft()
    @Published var errors: [String] = []
    @Published var message = ""

    /// A HiWire project that has been read and awaits the operator's decision.
    struct HiWireImport {
        var plan: SongLibrary.Plan
        var synced: Int
        var untimed: Int
        var notes: [String]
    }
    @Published var pendingHiWire: HiWireImport?

    var onActivate: (Song?) -> Void = { _ in }

    private var library: SongLibrary
    private let defaults: UserDefaults
    private static let activeKey = "activeSong"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        library = SongLibrary(directory: support.appendingPathComponent("GordoLetras/Songs", isDirectory: true))
        songs = library.songs
        warnings = library.warnings
    }

    var isDirty: Bool { draft != savedDraft }
    /// The active song was saved with changes that are not on stage yet.
    var activeIsStale: Bool {
        guard let active, let stored = library.song(active.id) else { return false }
        return stored != active
    }

    /// The song activated in the previous session.
    func restoreActive() {
        guard let text = defaults.string(forKey: Self.activeKey), let id = UUID(uuidString: text) else { return }
        guard let song = library.song(id) else {
            warnings.append("La canción que estaba activa no se ha podido cargar.")
            return
        }
        setActive(song)
        select(id)
    }

    /// Discards the draft: the view asks first when it is dirty.
    func select(_ id: UUID?) {
        selection = id
        savedDraft = id.flatMap { library.song($0) }.map(SongDraft.init) ?? SongDraft()
        draft = savedDraft
        errors = []
        message = ""
    }

    func create(_ song: Song) {
        do {
            try library.save(song)
            songs = library.songs
            select(song.id)
        } catch {
            message = error.localizedDescription
        }
    }

    func save() {
        guard let id = selection, library.song(id) != nil else { return }
        guard let start = SongText.timecode(draft.start.trimmingCharacters(in: .whitespaces), rate: draft.rate)
        else {
            errors = ["TC de inicio no válido: se espera HH:MM:SS:FF."]
            return
        }
        let header = Song(id: id, title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                          rate: draft.rate, start: start)
        do {
            let song = try SongText.parse(draft.body, into: header)
            try library.save(song)
            songs = library.songs
            select(id)
            message = activeIsStale && active?.id == id
                ? "Guardada. La salida sigue con la versión anterior hasta que la vuelvas a activar."
                : "Guardada."
        } catch let failure as SongText.Failure {
            errors = failure.problems.map { "Línea \($0.line): \($0.reason)" }
        } catch {
            errors = [error.localizedDescription]
        }
    }

    func activate() {
        guard !isDirty, let id = selection, let song = library.song(id) else { return }
        setActive(song)
        message = "Activada."
    }

    func deactivate() {
        setActive(nil)
        message = ""
    }

    private func setActive(_ song: Song?) {
        active = song
        defaults.set(song?.id.uuidString, forKey: Self.activeKey)
        onActivate(song)
    }

    func deleteSelected() {
        guard let id = selection, id != active?.id else { return }
        do {
            try library.delete(id)
            songs = library.songs
            select(nil)
        } catch {
            message = error.localizedDescription
        }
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

    func importFile() {
        let panel = NSOpenPanel()
        // No type filter: it greyed out valid files. The content is validated instead.
        panel.allowsMultipleSelection = true
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK else { return }
                self.importFiles(panel.urls)
            }
        }
    }

    /// Each file is imported whole or not at all; a bad one does not stop the rest.
    private func importFiles(_ urls: [URL]) {
        var added = 0
        var failures: [String] = []
        for url in urls {
            do {
                if HiWireProject.isProject(url) {
                    let project = try HiWireProject(contentsOf: url)
                    pendingHiWire = HiWireImport(plan: library.plan(for: project.songs), synced: project.synced,
                                                 untimed: project.untimed, notes: project.notes)
                    continue
                }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= SongLibrary.maximumImportBytes else { throw SongLibrary.Failure.tooLarge }
                added += try library.importSongs(from: Data(contentsOf: url)).count
            } catch {
                failures.append("\(url.lastPathComponent) no se ha importado: \(error.localizedDescription)")
            }
        }
        songs = library.songs
        errors = failures
        message = "Importadas: \(added). La canción activa no cambia."
    }

    /// Saving keeps the previous version of each replaced song as its backup.
    func applyHiWire(updatingExisting: Bool) {
        guard let pending = pendingHiWire else { return }
        pendingHiWire = nil
        var added = 0, updated = 0
        var failures = pending.notes
        for (song, isNew) in pending.plan.new.map({ ($0, true) })
            + (updatingExisting ? pending.plan.changed.map { ($0, false) } : []) {
            do {
                try library.save(song)
                if isNew { added += 1 } else { updated += 1 }
            } catch {
                failures.append("«\(song.title)»: \(error.localizedDescription)")
            }
        }
        songs = library.songs
        // Never under an unsaved draft.
        if !isDirty { select(selection) }
        errors = failures
        message = "HiWire: \(added) nuevas, \(updated) actualizadas. La canción activa no cambia hasta que la vuelvas a activar."
    }

    private static var contentTypes: [UTType] {
        [UTType(filenameExtension: SongArchive.fileExtension), .json].compactMap { $0 }
    }
}
