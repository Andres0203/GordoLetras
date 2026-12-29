import AppKit
import GordoAudio
import GordoCore
import SwiftUI
import UniformTypeIdentifiers

/// Open, Save, Save As and recent sessions. The app keeps working from its own
/// library and preferences; a session file is a copy of all of them.
extension AppModel {
    nonisolated static let sessionKeys = [
        "device", "channel", "screen", "rate", "freewheel", "damagedSignal", "inputTrim", "outputOffset",
        "showTriggers", "namedDisplayProfiles", "displayAppearance", "songAppearances", "clockAppearance",
        "clockMode", "clockHours", "clockMinutes", "clockSeconds", "showSetlists", "selectedSetlist",
        "activeSong", "workspaceMode", "workspaceTheme", "workspaceDensity", "editSetlistVisible",
        "focusSetlistVisible", "liveSetlistVisible", "hiddenWorkspacePanels", "studioGlassIntensity",
        "displayEditorSelectedTab"
    ] + WorkspaceSplit.storageKeys

    nonisolated static let currentSessionKey = "currentSession"
    nonisolated static let recentSessionsKey = "recentSessions"
    private static var sessionType: UTType { UTType(filenameExtension: SessionFile.fileExtension) ?? .data }

    func sessionFile() -> SessionFile {
        var settings: [String: Any] = [:]
        for key in Self.sessionKeys { settings[key] = defaults.object(forKey: key) }
        return SessionFile(songs: library.songs, settings: settings,
                           standbyImage: try? Data(contentsOf: standbyURL))
    }

    /// Replaces songs, setlists, settings and triggers. What was there is saved first.
    func apply(_ session: SessionFile) throws {
        guard !library.live else { return }
        let backups = dataFolder.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let backup = backups.appendingPathComponent(
            "antes-de-abrir-\(formatter.string(from: Date())).\(SessionFile.fileExtension)")
        try sessionFile().encoded().write(to: backup, options: .atomic)

        try library.replaceSongs(with: session.songs)
        if let standby = session.standbyImage {
            try standby.write(to: standbyURL, options: .atomic)
        } else if FileManager.default.fileExists(atPath: standbyURL.path) {
            try FileManager.default.removeItem(at: standbyURL)
        }
        // Only known keys: a file never writes anything else.
        for key in Self.sessionKeys {
            if let value = session.settings[key] { defaults.set(value, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        loadSettings()
        refreshScreens()
        library.reloadSetlists()
        show.activate(nil, at: HostClock.now())
        library.restoreSelection()
        sessionRevision += 1
        NotificationCenter.default.post(name: WorkspaceSplit.reload, object: nil)
    }

    // MARK: Menu

    func saveSession() {
        if let path = defaults.string(forKey: Self.currentSessionKey),
           FileManager.default.fileExists(atPath: path) {
            guard settleDraft() else { return }
            write(to: URL(fileURLWithPath: path))
        } else {
            saveSessionAs()
        }
    }

    func saveSessionAs() {
        guard settleDraft() else { return }
        let panel = NSSavePanel()
        panel.title = "Guardar sesión"
        panel.nameFieldStringValue = defaults.string(forKey: Self.currentSessionKey)
            .map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Show.\(SessionFile.fileExtension)"
        panel.allowedContentTypes = [Self.sessionType]
        // Not modal: the show keeps running behind the panel.
        panel.begin { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                self?.write(to: url)
            }
        }
    }

    func openSession() {
        guard canOpenSession() else { return }
        let panel = NSOpenPanel()
        panel.title = "Abrir sesión"
        panel.allowedContentTypes = [Self.sessionType]
        panel.begin { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                self?.openSession(at: url)
            }
        }
    }

    func openSession(at url: URL) {
        guard canOpenSession() else { return }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= SessionFile.maximumBytes else { throw SessionFile.Failure.tooLarge }
            let session = try SessionFile(data: Data(contentsOf: url))
            var detail = "Se sustituirán las canciones, los setlists, la configuración y los disparadores "
                + "por los de la sesión (\(session.songs.count) canciones). Antes se guarda una copia de lo actual."
            if library.isDirty { detail += " Los cambios de letra sin guardar se perderán." }
            guard confirm("¿Abrir «\(url.deletingPathExtension().lastPathComponent)»?", detail, "Abrir") else { return }
            // The capture or the output may have started while a panel or question was open.
            guard canOpenSession() else { return }
            try apply(session)
            remember(url)
            report("Sesión abierta: \(url.lastPathComponent)")
        } catch {
            if !FileManager.default.fileExists(atPath: url.path) { forget(url) }
            inform("No se pudo abrir la sesión", error.localizedDescription)
        }
    }

    func clearRecentSessions() { defaults.removeObject(forKey: Self.recentSessionsKey) }

    private func write(to url: URL) {
        do {
            try sessionFile().encoded().write(to: url, options: .atomic)
            remember(url)
            report("Sesión guardada: \(url.lastPathComponent)")
        } catch {
            inform("No se pudo guardar la sesión", error.localizedDescription)
        }
    }

    private func recentPaths() -> [String] {
        (defaults.string(forKey: Self.recentSessionsKey) ?? "").split(separator: "\n").map(String.init)
    }

    private func remember(_ url: URL) {
        defaults.set(url.path, forKey: Self.currentSessionKey)
        let paths = [url.path] + recentPaths().filter { $0 != url.path }
        defaults.set(paths.prefix(10).joined(separator: "\n"), forKey: Self.recentSessionsKey)
    }

    private func forget(_ url: URL) {
        defaults.set(recentPaths().filter { $0 != url.path }.joined(separator: "\n"), forKey: Self.recentSessionsKey)
    }

    private func report(_ text: String) {
        message = text
        library.message = text
    }

    private func canOpenSession() -> Bool {
        if library.live {
            inform("No se puede abrir una sesión durante el show", "Detén la captura y cierra la salida.")
            return false
        }
        if NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
            inform("Hay una ventana de edición abierta", "Ciérrala antes de abrir una sesión.")
            return false
        }
        return true
    }

    /// A session holds saved songs only: settle the lyric draft before saving one.
    private func settleDraft() -> Bool {
        guard library.isDirty else { return true }
        if library.live {
            return confirm("Hay cambios de letra sin aplicar",
                           "La sesión se guardará sin ellos.", "Guardar sin ellos")
        }
        guard confirm("Hay cambios de letra sin guardar",
                      "Para incluirlos en la sesión hay que guardar la canción.", "Guardar canción y sesión")
        else { return false }
        library.save()
        return !library.isDirty
    }

    private func confirm(_ title: String, _ detail: String, _ action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancelar")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func inform(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}

/// Shared by the File menu and the toolbar.
struct SessionMenuItems: View {
    let model: AppModel
    var shortcuts = true
    @AppStorage(AppModel.recentSessionsKey) private var recent = ""

    var body: some View {
        Button("Abrir sesión…") { model.openSession() }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("o") : nil)
        Menu("Abrir reciente") {
            ForEach(recent.split(separator: "\n").map(String.init), id: \.self) { path in
                Button(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent) {
                    model.openSession(at: URL(fileURLWithPath: path))
                }
            }
            Divider()
            Button("Vaciar lista") { model.clearRecentSessions() }.disabled(recent.isEmpty)
        }
        Divider()
        Button("Guardar sesión") { model.saveSession() }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("s", modifiers: [.command, .option]) : nil)
        Button("Guardar sesión como…") { model.saveSessionAs() }
            .keyboardShortcut(shortcuts ? KeyboardShortcut("s", modifiers: [.command, .shift]) : nil)
    }
}

struct SessionMenu: View {
    let model: AppModel
    @AppStorage(AppModel.currentSessionKey) private var current = ""

    var body: some View {
        Menu {
            if !current.isEmpty {
                Text("Sesión: \(URL(fileURLWithPath: current).deletingPathExtension().lastPathComponent)")
                Divider()
            }
            SessionMenuItems(model: model, shortcuts: false)
        } label: { Image(systemName: "folder") }
        .menuStyle(.borderlessButton).fixedSize()
        .padding(4).studioGlass(.floating)
        .accessibilityLabel("Sesión")
        .help("Abrir, guardar y sesiones recientes")
    }
}
