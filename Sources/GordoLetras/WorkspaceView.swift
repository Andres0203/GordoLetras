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
    private struct DisplayScope: Identifiable {
        var songID: UUID?
        var id: UUID? { songID }
    }
    @State private var displayScope: DisplayScope?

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
                    Menu("Editor de pantalla") {
                        Button("Perfil global…") { displayScope = DisplayScope() }
                        if let selection = library.selection,
                           let song = library.songs.first(where: { $0.id == selection }) {
                            Button("Excepción para «\(song.title)»…") {
                                displayScope = DisplayScope(songID: selection)
                            }
                        }
                    }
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
        .onChange(of: library.live) { if $0 { displayScope = nil } }
        .sheet(item: $displayScope) { scope in
            let title = library.songs.first(where: { $0.id == scope.songID })?.title ?? "Perfil global"
            DisplayEditorView(appearance: model.appearance(for: scope.songID),
                              clock: model.clockAppearance, title: title,
                              global: scope.songID == nil, standbyImage: model.standbyImage) { appearance, clock in
                model.saveDisplayAppearance(appearance, songID: scope.songID, clock: clock)
            }
        }
    }
}
