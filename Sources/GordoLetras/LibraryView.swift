import GordoCore
import SwiftUI


struct LibraryView: View {
    @ObservedObject var model: LibraryModel
    var focusMode = false
    var showsSetlist = true
    var showsTimeline = true
    var showsPreview = true
    var showsInspector = true
    @State private var search = ""
    @State private var searching = false
    /// Selection waiting for the operator to accept losing the draft.
    @State private var pending: Pending?
    @State private var confirmingDelete = false

    private enum Pending {
        case select(UUID?)
        case create(Song)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HSplitView {
                if showsSetlist {
                    sidebar.background(SplitPersistence(key: focusMode ? "split.focus" : "split.edit")
                        .id(focusMode))
                }
                editor.frame(minWidth: 670, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(12)
        .frame(minWidth: showsSetlist ? 1030 : 710, minHeight: 610)
        .overlay(alignment: .top) {
            if model.live { Text("LIVE · HDMI conserva los cambios anteriores hasta aplicar").padding(6).background(.regularMaterial) }
        }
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
            HStack {
                Text("Setlist").font(.headline)
                Spacer()
                Button { request(.create(Song(title: "Canción nueva"))) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Añadir canción").disabled(model.live)
                Button {
                    searching.toggle()
                    if !searching { search = "" }
                } label: { Image(systemName: "magnifyingglass") }
                    .accessibilityLabel("Buscar canciones")
            }
            if searching { TextField("Buscar canciones", text: $search) }
            List(selection: Binding(get: { model.selection }, set: { request(.select($0)) })) {
                ForEach(model.songs.filter { search.isEmpty || $0.title.localizedStandardContains(search) }) { song in
                    HStack {
                        Text(song.title)
                        Spacer()
                        if song.id == model.active?.id {
                            Text("ACTIVA").font(.caption.bold()).foregroundColor(.green)
                        }
                    }
                    .tag(song.id)
                }
            }
            HStack {
                Button("Importar…") { model.importFile() }.disabled(model.live)
                Button("Exportar todo…") { model.export(all: true) }.disabled(model.songs.isEmpty)
            }
            Menu("Canción de prueba sintética") {
                ForEach(FrameRate.allCases) { rate in
                    Button("\(rate.rawValue) fps") { request(.create(.synthetic(rate: rate))) }
                }
            }.disabled(model.live)
        }
        .frame(minWidth: 300, idealWidth: 320, maxWidth: 440)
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
            VStack(alignment: .leading) {
                Text("Selecciona o crea una canción.").foregroundColor(.secondary)
                notices
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    TextField("Título", text: $model.draft.title)
                    HStack {
                        TextField("TC de inicio", text: $model.draft.start)
                            .font(.body.monospaced())
                            .frame(width: 130)
                        Picker("Frame rate", selection: $model.draft.rate) {
                            ForEach(FrameRate.allCases) { Text("\($0.rawValue) fps NDF").tag($0) }
                        }
                        .frame(width: 220)
                    }
                    if let start = SongText.timecode(model.draft.start, rate: model.draft.rate),
                       Song(title: "TC", rate: model.draft.rate, start: start, lines: model.draft.lines.filter(\.isTimed))
                        .problems().allSatisfy({ if case .invalidText = $0 { return true }; return false }) {
                        SongEditor(model: model, showsTimeline: showsTimeline, showsPreview: showsPreview,
                                   showsInspector: showsInspector, workspaceKey: focusMode ? "focus" : "edit").id(model.revision)
                    } else {
                        Text("Revisa el TC inicial y los fps. Se conservan los TC absolutos.")
                        Button("Deshacer") { model.restore(redo: false) }
                    }
                }
                if let song = model.songs.first(where: { $0.id == model.selection }) {
                    if let range = SongRange(song) {
                        Text("Rango automático guardado: \(range.start.description) a \(range.end.description) (fin excluido).")
                            .font(.callout).foregroundColor(.secondary)
                    } else {
                        Text("Solo Manual. Para Auto, guarda un timeline con letras y un Blank final.")
                            .font(.callout).foregroundColor(.secondary)
                    }
                }
                notices
                HStack {
                    Button(model.live ? "Aplicar a salida" : "Guardar (⌘S)") { model.save(applyToStage: model.live) }
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(!model.isDirty)
                    Button("Descartar") { model.select(model.selection) }.disabled(!model.isDirty)
                    Button("Seleccionar en Manual") {
                        model.activate()
                    }
                    .disabled(model.isDirty)
                    Button("Quitar de escena") { model.deactivate() }.disabled(model.active == nil)
                    Spacer()
                    Button("Exportar…") { model.export(all: false) }.disabled(model.isDirty)
                    Button("Borrar…", role: .destructive) { confirmingDelete = true }
                        .disabled(model.live || model.selection == model.active?.id)
                }
            }
            .confirmationDialog("¿Borrar «\(model.savedDraft.title)»? No se puede deshacer.",
                                isPresented: $confirmingDelete) {
                Button("Borrar", role: .destructive) { model.deleteSelected() }
                Button("Cancelar", role: .cancel) {}
            }
        }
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
