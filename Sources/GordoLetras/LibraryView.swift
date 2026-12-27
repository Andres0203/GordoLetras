import GordoCore
import SwiftUI

/// Plain management of saved songs; the definitive editor belongs to B05.
struct LibraryView: View {
    @ObservedObject var model: LibraryModel
    /// Selection waiting for the operator to accept losing the draft.
    @State private var pending: Pending?
    @State private var confirmingDelete = false

    private enum Pending {
        case select(UUID?)
        case create(Song)
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading) {
                List(selection: Binding(get: { model.selection }, set: { request(.select($0)) })) {
                    ForEach(model.songs) { song in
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
                    Button("Nueva") { request(.create(Song(title: "Canción nueva"))) }
                    Button("Importar…") { model.importFile() }
                    Button("Exportar todo…") { model.export(all: true) }.disabled(model.songs.isEmpty)
                }
                Menu("Canción de prueba sintética") {
                    ForEach(FrameRate.allCases) { rate in
                        Button("\(rate.rawValue) fps") { request(.create(.synthetic(rate: rate))) }
                    }
                }
            }
            .frame(width: 320)

            editor.frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(12)
        .frame(minWidth: 840, minHeight: 520)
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

    private var hiWireTitle: String {
        guard let pending = model.pendingHiWire else { return "" }
        return "Proyecto HiWire: \(pending.synced) canciones con tiempos y \(pending.untimed) sin tiempos"
    }

    private var hiWireMessage: String {
        guard let plan = model.pendingHiWire?.plan else { return "" }
        return "Nuevas: \(plan.new.count). Distintas de las guardadas: \(plan.changed.count). "
            + "Iguales: \(plan.unchanged). Actualizar sustituye lo que hayas editado aquí en esas canciones."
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
                Text("Una frase por TC: HH:MM:SS:FF texto, con el TC tal como llega por LTC. "
                     + "Las líneas sin TC continúan la frase; un TC solo deja la pantalla en blanco.")
                    .font(.caption).foregroundColor(.secondary)
                TextEditor(text: $model.draft.body)
                    .font(.body.monospaced())
                    .border(Color.secondary.opacity(0.4))
                notices
                HStack {
                    Button("Guardar (⌘S)") { model.save() }
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(!model.isDirty)
                    Button("Descartar") { model.select(model.selection) }.disabled(!model.isDirty)
                    Button(model.selection == model.active?.id ? "Volver a activar" : "Activar") {
                        model.activate()
                    }
                    .disabled(model.isDirty || (model.selection == model.active?.id && !model.activeIsStale))
                    Button("Desactivar") { model.deactivate() }.disabled(model.active == nil)
                    Spacer()
                    Button("Exportar…") { model.export(all: false) }.disabled(model.isDirty)
                    Button("Borrar…", role: .destructive) { confirmingDelete = true }
                        .disabled(model.selection == model.active?.id)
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
