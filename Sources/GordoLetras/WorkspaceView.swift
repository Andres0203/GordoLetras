import AppKit
import SwiftUI

enum WorkspaceMode: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case live = "Live"
    case focus = "Focus"

    var id: Self { self }
}

enum WorkspaceTheme: String, CaseIterable {
    case automatic = "Automático", light = "Claro", dark = "Oscuro"

    var scheme: ColorScheme? {
        switch self {
        case .automatic: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum WorkspaceDensity: String, CaseIterable {
    case compact = "Compacta", standard = "Estándar", comfortable = "Cómoda"

    var controlSize: ControlSize {
        switch self {
        case .compact: return .small
        case .standard: return .regular
        case .comfortable: return .large
        }
    }
}

enum WorkspacePanel: String, CaseIterable {
    case inspector = "Inspector", lyrics = "Control de letras", timeline = "Song Timeline"
    case triggers = "Disparadores", preview = "Preview HDMI"
}

struct WorkspaceView: View {
    let model: AppModel
    @ObservedObject var library: LibraryModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage("workspaceMode") private var mode = WorkspaceMode.live
    @AppStorage("workspaceTheme") private var theme = WorkspaceTheme.automatic
    @AppStorage("workspaceDensity") private var density = WorkspaceDensity.standard
    @AppStorage("editSetlistVisible") private var editSetlistVisible = true
    @AppStorage("focusSetlistVisible") private var focusSetlistVisible = false
    @AppStorage("liveSetlistVisible") private var liveSetlistVisible = true
    @AppStorage("hiddenWorkspacePanels") private var hiddenPanels = ""
    @State private var triggerEditor: TriggerSlot?

    private struct TriggerSlot: Identifiable { let id: Int }

    var body: some View {
        let dark = (theme.scheme ?? systemScheme) == .dark
        VStack(spacing: 0) {
            if mode == .live {
                OperatorView(model: model, library: library, showsSongList: liveSetlistVisible,
                             showsLyrics: visible(.lyrics), showsTimeline: visible(.timeline),
                             showsTriggers: visible(.triggers), showsPreview: visible(.preview),
                             showsInspector: visible(.inspector), workspaceControls: AnyView(workspaceControls),
                             openDisplayEditor: { openWindow(id: "display-editor") })
            } else {
                HStack {
                    workspaceControls
                    Spacer()
                    Button { openWindow(id: "help") } label: { Image(systemName: "questionmark.circle") }
                        .buttonStyle(StudioButtonStyle()).accessibilityLabel("Ayuda").help("Ayuda de GordoLetras")
                    Button { openWindow(id: "display-editor") } label: {
                        Label("Pantalla", systemImage: "display")
                    }.buttonStyle(StudioButtonStyle()).help("Abrir Editor de pantalla")
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.bar)
                Divider()
                LibraryView(model: library, focusMode: mode == .focus,
                            showsSetlist: mode == .focus ? focusSetlistVisible : editSetlistVisible,
                            showsTimeline: visible(.timeline), showsPreview: visible(.preview),
                            showsInspector: visible(.inspector),
                            triggerControls: visible(.triggers) ? AnyView(triggerMenu) : nil)
            }
        }
        .background(StudioPalette(dark: dark).canvas)
        .controlSize(density.controlSize)
        .preferredColorScheme(theme.scheme)
        .sheet(item: $triggerEditor) { slot in
            TriggerEditor(clip: model.triggers[slot.id]) { model.saveTrigger($0, at: slot.id) }
        }
    }

    private var workspaceControls: some View {
        HStack(spacing: 4) {
            Text("GordoLetras").font(.callout.weight(.semibold)).padding(.trailing, 6)
            Button("Edit") { mode = .edit }.buttonStyle(StudioButtonStyle(selected: mode != .live)).help("Edit · editar canciones y perfiles")
            Button("Live") { mode = .live }.buttonStyle(StudioButtonStyle(selected: mode == .live)).help("Live · operar el show")
            if mode == .focus { Text("Focus").font(.caption).foregroundStyle(.secondary) }
        }
        .fixedSize()
    }

    private var triggerMenu: some View {
        Menu {
            ForEach(model.triggers.indices, id: \.self) { i in
                Button("\(i + 1) · \(model.triggers[i].name.isEmpty ? "Clip" : model.triggers[i].name)") {
                    triggerEditor = TriggerSlot(id: i)
                }
            }
        } label: { Label("Disparadores", systemImage: "bolt") }
        .fixedSize()
        .help("Configurar los ocho disparadores")
    }

    private func visible(_ panel: WorkspacePanel) -> Bool {
        !hiddenPanels.split(separator: "|").contains(Substring(mode.rawValue + ":" + panel.rawValue))
    }

}

struct WorkspaceCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage("workspaceMode") private var mode = WorkspaceMode.live
    @AppStorage("workspaceTheme") private var theme = WorkspaceTheme.automatic
    @AppStorage("workspaceDensity") private var density = WorkspaceDensity.standard
    @AppStorage("editSetlistVisible") private var editSetlist = true
    @AppStorage("focusSetlistVisible") private var focusSetlist = false
    @AppStorage("liveSetlistVisible") private var liveSetlist = true
    @AppStorage("hiddenWorkspacePanels") private var hiddenPanels = ""

    var body: some Commands {
        CommandGroup(after: .windowArrangement) {
            Button("Edit") { mode = .edit }
            Button("Live") { mode = .live }
            Button("Focus") { mode = .focus }
            Divider()
            Toggle("Mostrar Setlist", isOn: setlist)
            ForEach(WorkspacePanel.allCases, id: \.self) { panel in
                Toggle("Mostrar \(panel.rawValue)", isOn: visibility(panel))
            }
            Button("Restaurar distribución") {
                editSetlist = true
                liveSetlist = true
                focusSetlist = false
                hiddenPanels = ""
                for key in ["split.edit", "split.focus", "split.live.main", "split.live.timeline",
                            "studio.edit.columns", "studio.focus.columns", "studio.edit.timeline",
                            "studio.focus.timeline", "studio.live.columns", "studio.live.timeline",
                            "split.edit.editor", "split.focus.editor", "split.edit.preview", "split.focus.preview",
                            "split.edit.inspector", "split.focus.inspector"] {
                    UserDefaults.standard.removeObject(forKey: key)
                }
                NotificationCenter.default.post(name: SplitPersistence.Probe.reset, object: nil)
            }
        }
        CommandGroup(after: .importExport) {
            Button("Importar HiWire o canciones…") { model.library.importFile() }
            Button("Importar todo…") { model.library.importFile(includingFolders: true) }
            Button("Exportar canciones…") { model.library.export(all: true) }
        }
        CommandGroup(after: .textEditing) {
            Button("Buscar o reemplazar…") {
                let item = NSMenuItem()
                item.tag = NSTextFinder.Action.showFindInterface.rawValue
                NSApp.sendAction(NSSelectorFromString("performTextFinderAction:"), to: nil, from: item)
            }.keyboardShortcut("f")
        }
        CommandMenu("Canción") {
            Button("Abrir Setlist") { openWindow(id: "library") }.keyboardShortcut("l")
            Button("Seleccionar en Manual") { model.library.activate() }
            Button("Quitar de escena") { model.library.deactivate() }
        }
        CommandMenu("Show") {
            Button("Resincronizar con LTC") { model.resync() }
            Button("Letras") { model.showLyrics() }
            Button("Standby") { model.toggleStageMode(.standby) }
            Button("Blank Lyrics Only") { model.toggleStageMode(.blankLyrics) }
            Button("Full Black") { model.toggleBlack() }
            Button("Iniciar o pausar reloj") { model.toggleClock() }
        }
        CommandGroup(replacing: .help) {
            Button("Ayuda de GordoLetras") { openWindow(id: "help") }.keyboardShortcut("?")
        }
        CommandMenu("Configuración") {
            Button("Imagen de Standby…") { model.chooseStandbyImage() }
            Button("Editor de pantalla…") { openWindow(id: "display-editor") }
            Picker("Apariencia", selection: $theme) {
                ForEach(WorkspaceTheme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Densidad", selection: $density) {
                ForEach(WorkspaceDensity.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
    }

    private func visibility(_ panel: WorkspacePanel) -> Binding<Bool> {
        let key = mode.rawValue + ":" + panel.rawValue
        return Binding(get: { !hiddenPanels.split(separator: "|").contains(Substring(key)) }, set: { visible in
            var entries = Set(hiddenPanels.split(separator: "|").map(String.init))
            if visible { entries.remove(key) } else { entries.insert(key) }
            hiddenPanels = entries.sorted().joined(separator: "|")
        })
    }

    private var setlist: Binding<Bool> {
        switch mode {
        case .edit: return $editSetlist
        case .live: return $liveSetlist
        case .focus: return $focusSetlist
        }
    }
}
