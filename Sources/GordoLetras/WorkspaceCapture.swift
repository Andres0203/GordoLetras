import AppKit
import GordoCore
import SwiftUI

/// Runs the real workspace views in native AppKit windows using an isolated fixture.
enum WorkspaceCapture {
    @MainActor
    static func run(to destination: URL) {
        do {
            try capture(to: destination)
        } catch {
            print("Workspace capture failed: \(error)")
            exit(1)
        }
    }

    @MainActor
    private static func capture(to destination: URL) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard NSScreen.main != nil else { throw CocoaError(.featureUnsupported) }
        let session = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(session)
        let defaults = UserDefaults(suiteName: session)!
        defer {
            defaults.removePersistentDomain(forName: session)
            try? FileManager.default.removeItem(at: directory)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let model = AppModel(defaults: defaults, songsDirectory: directory)
        let song = fixture()
        model.library.create(Song(title: "Apertura de prueba"))
        model.library.create(Song(title: "Final de ensayo"))
        model.library.create(song)
        model.show.setRepertoire(model.library.songs)
        model.selectSong(song.id)
        model.show.selectPhrase(2, at: 0)
        model.snapshot = model.show.snapshot(at: 0)
        var clip = StageTrigger()
        clip.name = "Ensayo"
        clip.text = "Preparados"
        clip.key = "q"
        model.saveTrigger(clip, at: 0)
        var second = StageTrigger()
        second.name = "Entrada"
        second.text = "Prueba"
        model.saveTrigger(second, at: 1)
        model.fireTrigger(1)

        try captureAuxiliary(HelpView(), size: CGSize(width: 760, height: 560), theme: .light,
                             to: destination.appendingPathComponent("help.png"))
        var clock = ClockAppearance()
        clock.visible = true
        var message = ClockAppearance.ClockMessage()
        message.text = "Aviso de ensayo"
        clock.message = message
        var display = DisplayAppearance()
        display.type.animation = .timedScroll
        model.saveDisplayAppearance(display, songID: nil, clock: clock)
        model.setQuickClockMessage("Preparados para la siguiente entrada")
        for preset in StudioGlassPreset.allCases {
            defaults.set(preset.rawValue, forKey: StudioGlassPreset.storageKey)
            for (tab, theme, name) in [(1, WorkspaceTheme.dark, "composicion"), (2, .light, "reloj")] {
                defaults.set(theme.rawValue, forKey: "workspaceTheme")
                defaults.set(tab, forKey: "displayEditorSelectedTab")
                let editor = DisplayWindow(model: model, library: model.library)
                    .environment(\.studioOpaqueCapture, false)
                    .defaultAppStorage(defaults)
                try captureAuxiliary(editor, size: CGSize(width: 625, height: 570), theme: theme,
                                     to: destination.appendingPathComponent("editor-\(name)-\(preset.rawValue).png"))
            }
        }

        for mode in [WorkspaceMode.edit, .live] {
            defaults.set(mode.rawValue, forKey: "workspaceMode")
            for preset in StudioGlassPreset.allCases {
                defaults.set(preset.rawValue, forKey: StudioGlassPreset.storageKey)
                for theme in [WorkspaceTheme.light, .dark] {
                    defaults.set(theme.rawValue, forKey: "workspaceTheme")
                    let sizes = preset == .glass ? [CGSize(width: 900, height: 610), CGSize(width: 1400, height: 850)]
                        : [CGSize(width: 1040, height: 675)]
                    for size in sizes {
                        let root = WorkspaceView(model: model, library: model.library)
                            .environment(\.studioOpaqueCapture, false)
                            .defaultAppStorage(defaults)
                        let filename = "\(mode.rawValue.lowercased())-\(theme.rawValue.lowercased())-\(preset.rawValue)-\(Int(size.width)).png"
                        try captureAuxiliary(root, size: size, theme: theme,
                                             to: destination.appendingPathComponent(filename))
                    }
                }
            }
        }
        defaults.set(StudioGlassPreset.glass.rawValue, forKey: StudioGlassPreset.storageKey)
        defaults.set(WorkspaceTheme.dark.rawValue, forKey: "workspaceTheme")
        defaults.set(WorkspaceMode.live.rawValue, forKey: "workspaceMode")
        let opaque = WorkspaceView(model: model, library: model.library)
            .environment(\.studioOpaqueCapture, true)
            .defaultAppStorage(defaults)
        try captureAuxiliary(opaque, size: CGSize(width: 1040, height: 675), theme: .dark,
                             to: destination.appendingPathComponent("live-reducir-transparencia.png"))
        try captureAuxiliary(StudioAppearanceView()
            .environment(\.studioOpaqueCapture, false).defaultAppStorage(defaults),
                             size: CGSize(width: 510, height: 310), theme: .dark,
                             to: destination.appendingPathComponent("apariencia.png"), exactSize: false)
    }

    @MainActor
    private static func captureAuxiliary<Content: View>(_ content: Content, size: CGSize,
                                                       theme: WorkspaceTheme, to url: URL,
                                                       exactSize: Bool = true) throws {
        let host = NSHostingView(rootView: content)
        let window = CaptureWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: theme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(size)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
        host.layoutSubtreeIfNeeded()
        let actual = host.bounds.size
        let matchesSize = abs(actual.width - size.width) < 1 && abs(actual.height - size.height) < 1
        guard (!exactSize || matchesSize), let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
        print("Captured \(url.lastPathComponent): \(Int(host.bounds.width)) × \(Int(host.bounds.height)) points")
        window.close()
    }

    private final class CaptureWindow: NSWindow {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    private static func fixture() -> Song {
        var song = Song(title: "Prueba de escenario", rate: .fps30, start: Timecode(hours: 1, minutes: 12))
        let phrases = [
            "Preparar el escenario",
            "El equipo revisa la señal",
            "Esta frase de prueba ocupa dos líneas\ny permite revisar la alineación del TC",
            "Comienza la segunda prueba",
            "Confirmamos el cambio de escena",
            "Regresamos a la primera señal",
            "El ensayo está por terminar",
            "Fin de la prueba"
        ]
        song.lines = phrases.enumerated().map { index, text in
            SongLine(time: song.absolute(index * 90), text: text)
        }
        song.lines.append(SongLine(time: song.absolute(750), text: ""))
        var pending = SongLine(time: Timecode(), text: "Frase pendiente de sincronizar")
        pending.pendingTiming = true
        song.lines.append(pending)
        song.cues = [SongCue(startFrame: 125, endFrame: 185, text: "Indicación de prueba")]
        return song
    }
}
