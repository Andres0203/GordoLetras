import SwiftUI

private enum WorkspaceMode: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case live = "Live"
    case focus = "Focus"

    var id: Self { self }
}

struct WorkspaceView: View {
    let model: AppModel
    @ObservedObject var library: LibraryModel
    @State private var mode = WorkspaceMode.live
    @State private var editingDisplay = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Espacio de trabajo", selection: $mode) {
                    ForEach(WorkspaceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)
                Spacer()
                if library.live {
                    Text("Edición bloqueada").foregroundStyle(.secondary)
                } else {
                    Button("Editor de pantalla…") { editingDisplay = true }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()
            if mode == .live {
                OperatorView(model: model, library: library)
            } else {
                LibraryView(model: library, focusMode: mode == .focus)
            }
        }
        .onChange(of: library.live) { if $0 { editingDisplay = false } }
        .sheet(isPresented: $editingDisplay) {
            DisplayEditorView(appearance: model.displayAppearance, save: model.saveDisplayAppearance)
        }
    }
}
