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
    @State private var triggerEditor: TriggerSlot?

    private struct TriggerSlot: Identifiable { let id: Int }

    var body: some View {
        let dark = (theme.scheme ?? systemScheme) == .dark
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Espacio de trabajo", selection: Binding(get: { mode == .focus ? .edit : mode }, set: { mode = $0 })) {
                    Text("Edit").tag(WorkspaceMode.edit)
                    Text("Live").tag(WorkspaceMode.live)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
                if mode == .focus { Text("Focus").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if mode != .live {
                    Menu("Disparadores") {
                        ForEach(model.triggers.indices, id: \.self) { i in
                            Button("\(i + 1) · \(model.triggers[i].name.isEmpty ? "Clip" : model.triggers[i].name)") {
                                triggerEditor = TriggerSlot(id: i)
                            }
                        }
                    }
                }
                Button("Editor de pantalla…") { openWindow(id: "display-editor") }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(dark ? Color(red: 0.137, green: 0.149, blue: 0.176) : .white)
            Divider()
            if mode == .live {
                OperatorView(model: model, library: library, showsSongList: liveSetlistVisible)
            } else {
                LibraryView(model: library, focusMode: mode == .focus,
                            showsSetlist: mode == .focus ? focusSetlistVisible : editSetlistVisible)
            }
        }
        .background(dark ? Color(red: 0.090, green: 0.098, blue: 0.118)
                    : Color(red: 0.945, green: 0.949, blue: 0.961))
        .controlSize(density.controlSize)
        .preferredColorScheme(theme.scheme)
        .sheet(item: $triggerEditor) { slot in
            TriggerEditor(clip: model.triggers[slot.id]) { model.saveTrigger($0, at: slot.id) }
        }
    }
}

struct WorkspaceCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("workspaceMode") private var mode = WorkspaceMode.live
    @AppStorage("workspaceTheme") private var theme = WorkspaceTheme.automatic
    @AppStorage("workspaceDensity") private var density = WorkspaceDensity.standard
    @AppStorage("editSetlistVisible") private var editSetlist = true
    @AppStorage("focusSetlistVisible") private var focusSetlist = false
    @AppStorage("liveSetlistVisible") private var liveSetlist = true

    var body: some Commands {
        CommandGroup(after: .windowArrangement) {
            Button("Edit") { mode = .edit }
            Button("Live") { mode = .live }
            Button("Focus") { mode = .focus }
            Divider()
            Toggle("Mostrar Setlist", isOn: setlist)
            Button("Restaurar distribución") {
                editSetlist = true
                liveSetlist = true
                focusSetlist = false
            }
        }
        CommandMenu("Configuración") {
            Button("Editor de pantalla…") { openWindow(id: "display-editor") }
            Picker("Apariencia", selection: $theme) {
                ForEach(WorkspaceTheme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Densidad", selection: $density) {
                ForEach(WorkspaceDensity.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
    }

    private var setlist: Binding<Bool> {
        switch mode {
        case .edit: return $editSetlist
        case .live: return $liveSetlist
        case .focus: return $focusSetlist
        }
    }
}
