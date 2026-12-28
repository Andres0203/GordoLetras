import GordoCore
import SwiftUI


struct LibraryView: View {
    @ObservedObject var model: LibraryModel
    var focusMode = false
    var showsSetlist = true
    var showsTimeline = true
    var showsPreview = true
    var showsInspector = true
    var triggerControls: AnyView?
    @Environment(\.colorScheme) private var scheme
    private var palette: StudioPalette { StudioPalette(dark: scheme == .dark) }
    @State private var search = ""
    @State private var searching = false
    /// Selection waiting for the operator to accept losing the draft.
    @State private var pending: Pending?
    @State private var songToDelete: Song?
    @State private var cleanup: Cleanup?

    private enum Cleanup {
        case duplicates(Int), all(Int)

        var title: String {
            switch self {
            case .duplicates(let count): return "¿Eliminar \(count) copias idénticas?"
            case .all(let count): return "¿Eliminar las \(count) canciones del Setlist?"
            }
        }

        var message: String {
            switch self {
            case .duplicates: return "Se conservará una canción por cada grupo idéntico. Las versiones con diferencias y los homónimos se mantienen."
            case .all: return "Se eliminarán todas las canciones guardadas y sus copias locales de respaldo."
            }
        }
    }

    private enum Pending {
        case select(UUID?)
        case create(Song)
    }

    var body: some View {
        editor
        .frame(minWidth: showsSetlist ? 780 : 570, minHeight: 530)
        .background(StudioBackdrop(palette: palette))
        .confirmationDialog(hiWireTitle,
                            isPresented: Binding(get: { model.pendingHiWire != nil },
                                                 set: { if !$0 { model.pendingHiWire = nil } })) {
            if let plan = model.pendingHiWire?.plan {
                if !plan.changed.isEmpty {
                    Button("Importar \(plan.new.count) nuevas y actualizar \(plan.changed.count)") {
                        model.applyHiWire(updatingExisting: true)
                    }
                }
                if !plan.new.isEmpty {
                    Button("Importar solo las \(plan.new.count) nuevas") { model.applyHiWire(updatingExisting: false) }
                }
            }
            Button("Cancelar", role: .cancel) { model.pendingHiWire = nil }
        } message: {
            Text(hiWireMessage)
        }
        .confirmationDialog("¿Eliminar «\(songToDelete?.title ?? "")»?",
                            isPresented: Binding(get: { songToDelete != nil },
                                                 set: { if !$0 { songToDelete = nil } }),
                            presenting: songToDelete) { song in
            Button("Eliminar canción", role: .destructive) { model.deleteSong(song.id) }
            Button("Cancelar", role: .cancel) {}
        } message: { song in
            Text(song.id == model.selection && model.isDirty
                 ? "También se perderán sus cambios sin guardar."
                 : "Se quitará esta canción de la biblioteca y de las listas guardadas.")
        }
        .alert(cleanup?.title ?? "Eliminar canciones", isPresented: Binding(
            get: { cleanup != nil }, set: { if !$0 { cleanup = nil } }
        ), presenting: cleanup) { action in
            Button("Eliminar", role: .destructive) {
                switch action {
                case .duplicates: model.cleanSetlist(all: false)
                case .all: model.cleanSetlist(all: true)
                }
                cleanup = nil
            }
            Button("Cancelar", role: .cancel) { cleanup = nil }
        } message: { action in
            Text(action.message)
        }
        .confirmationDialog("Hay cambios sin guardar",
                            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Descartar cambios", role: .destructive) {
                if let pending { apply(pending) }
                pending = nil
            }
            Button("Seguir editando", role: .cancel) { pending = nil }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 5) {
                Text("Setlist").font(.headline)
                Spacer()
                Button { request(.create(Song(title: "Canción nueva"))) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Añadir canción").help("Añadir canción").disabled(model.live)
                Button {
                    searching.toggle()
                    if !searching { search = "" }
                } label: { Image(systemName: "magnifyingglass") }
                    .accessibilityLabel("Buscar canciones").help("Buscar canciones")
            }.buttonStyle(StudioButtonStyle()).padding(3).studioGlass(.floating)
            if searching { TextField("Buscar canciones", text: $search) }
            List(selection: Binding(get: { model.selection }, set: { request(.select($0)) })) {
                ForEach(model.songs.filter { search.isEmpty || $0.title.localizedStandardContains(search) }) { song in
                    SetlistSongRow(song: song, isActive: song.id == model.active?.id,
                                   version: model.songVersions[song.id], isSelected: model.selection == song.id)
                    .listRowSeparator(.hidden)
                    .tag(song.id)
                }
            }.listStyle(.plain).scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: UUID.self) { ids in
                Button("Activar en Manual") { activate(ids.first) }
                Button("Eliminar canción…", role: .destructive) {
                    requestDelete(ids.first)
                }.disabled(model.live || ids.count != 1)
            } primaryAction: { ids in activate(ids.first) }
            Menu {
                Button("Importar…") { model.importFile() }.disabled(model.live)
                Button("Importar todo…") { model.importFile(includingFolders: true) }.disabled(model.live)
                Button("Exportar todo…") { model.export(all: true) }.disabled(model.songs.isEmpty)
                Divider()
                Button("Eliminar duplicados…", role: .destructive) {
                    let count = model.duplicateSongs.count
                    if count == 0 { model.message = "No hay copias idénticas en el Setlist." }
                    else { cleanup = .duplicates(count) }
                }.disabled(model.live || model.isDirty || model.songs.isEmpty)
                Button("Eliminar todo…", role: .destructive) { cleanup = .all(model.songs.count) }
                    .disabled(model.live || model.isDirty || model.songs.isEmpty)
                Divider()
                Menu("Canción de prueba sintética") {
                    ForEach(FrameRate.allCases) { rate in
                        Button("\(rate.rawValue) fps") { request(.create(.synthetic(rate: rate))) }
                    }
                }.disabled(model.live)
            } label: { Label("Acciones del Setlist", systemImage: "ellipsis.circle") }
            .menuStyle(.borderlessButton).fixedSize().padding(4).studioGlass(.floating).help("Acciones del Setlist")
        }
        .padding(8)
        .frame(minWidth: 158, idealWidth: 215, maxWidth: 350)
        .studioGlass(.setlist)
    }

    private var hiWireTitle: String {
        guard let pending = model.pendingHiWire else { return "" }
        return "Proyecto HiWire: \(pending.synced) canciones con tiempos y \(pending.untimed) sin tiempos"
    }

    private var hiWireMessage: String {
        guard let plan = model.pendingHiWire?.plan else { return "" }
        return "Nuevas: \(plan.new.count). Distintas de las guardadas: \(plan.changed.count). "
            + "Iguales: \(plan.unchanged). HiWire se lee como texto plano sin atributos. Actualizar reemplaza texto, tiempos, estilos e indicaciones de las canciones distintas."
    }

    /// Double click: put the song on stage. An unsaved draft is never discarded by it.
    private func activate(_ id: UUID?) {
        guard let id else { return }
        if id != model.selection { request(.select(id)) }
        if model.selection == id, !model.isDirty { model.activate() }
    }

    private func request(_ action: Pending) {
        if case .select(let id) = action, id == model.selection { return }
        if model.isDirty { pending = action } else { apply(action) }
    }

    private func apply(_ action: Pending) {
        switch action {
        case .select(let id): model.select(id)
        case .create(let song): model.create(song)
        }
    }

    @ViewBuilder private var editor: some View {
        if model.selection == nil {
            HSplitView {
                if showsSetlist { sidebar }
                VStack(alignment: .leading) {
                    Text("Selecciona o crea una canción.").foregroundStyle(.secondary)
                    notices
                    Spacer()
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            SongEditor(model: model, showsTimeline: showsTimeline, showsPreview: showsPreview,
                       showsInspector: showsInspector, workspaceKey: focusMode ? "focus" : "edit",
                       setlist: showsSetlist ? AnyView(sidebar) : nil,
                       songHeader: AnyView(songHeader), triggerControls: triggerControls,
                       footer: AnyView(VStack(alignment: .leading, spacing: 4) {
                           notices
                           editorActions
                       }))
                .id(model.revision)

        }
    }

    private var songHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Título de la canción", text: $model.draft.title).font(.headline)
            HStack(spacing: 6) {
                TextField("TC de inicio", text: $model.draft.start)
                    .font(.callout.monospacedDigit()).frame(width: 114)
                Picker("FPS", selection: $model.draft.rate) {
                    ForEach(FrameRate.allCases) { Text("\($0.rawValue) fps").tag($0) }
                }.fixedSize()
                Spacer(minLength: 0)
                if let song = model.songs.first(where: { $0.id == model.selection }),
                   let range = SongRange(song) {
                    Image(systemName: "clock.badge.checkmark")
                        .help("Rango Auto: \(range.start.description)–\(range.end.description)")
                        .accessibilityLabel("Rango Auto guardado")
                }
                if model.live {
                    Text("LIVE").font(.caption2.bold()).foregroundStyle(palette.warning)
                        .help("HDMI conserva su versión hasta Aplicar a salida")
                }
            }
        }
    }

    /// One row when the labels fit, two in a narrow column; they never wrap.
    private var editorActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                draftActions
                stageActions
                Spacer(minLength: 0)
                songMenu
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) { draftActions }
                HStack(spacing: 6) {
                    stageActions
                    Spacer(minLength: 0)
                    songMenu
                }
            }
        }
        .buttonStyle(StudioButtonStyle())
    }

    private var draftActions: some View {
        Group {
            Button("Guardar") { model.save() }
                .keyboardShortcut(model.live ? nil : KeyboardShortcut("s")).help("Guardar sin cambiar la salida (⌘S)")
                .disabled(!model.isDirty || model.live)
            Button("Aplicar a salida") { model.applyToStage() }
                .buttonStyle(StudioButtonStyle(selected: true))
                .keyboardShortcut(model.live ? KeyboardShortcut("s") : KeyboardShortcut(.return))
                .help(model.live ? "Guarda y publica en la salida (⌘S)" : "Guarda y publica en la salida (⌘↩)")
                .disabled(!model.isDirty && !(model.selectionIsOnStage && model.activeIsStale))
            Button("Descartar") { model.select(model.selection) }.disabled(!model.isDirty)
        }
        .fixedSize()
    }

    private var stageActions: some View {
        Group {
            Button("Activar en Manual") { model.activate() }.disabled(model.isDirty)
            Button { model.deactivate() } label: { Image(systemName: "eject") }
                .accessibilityLabel("Quitar de escena").help("Quitar de escena")
                .disabled(model.active == nil)
        }
        .fixedSize()
    }

    private var songMenu: some View {
            Menu {
                Button("Exportar…") { model.export(all: false) }.disabled(model.isDirty)
                Button("Eliminar canción…", role: .destructive) { requestDelete(model.selection) }
                    .disabled(model.live || model.selection == nil)
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Acciones de la canción")
    }

    private func requestDelete(_ id: UUID?) {
        guard !model.live, let id else { return }
        songToDelete = model.songs.first { $0.id == id }
    }

    private var notices: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(model.warnings, id: \.self) { Text($0).foregroundColor(.orange) }
            ForEach(model.errors.prefix(8), id: \.self) { Text($0).foregroundColor(.red) }
            if model.errors.count > 8 { Text("… y \(model.errors.count - 8) más").foregroundColor(.red) }
            if !model.message.isEmpty { Text(model.message).foregroundColor(.secondary) }
        }
        .font(.callout)
    }
}
