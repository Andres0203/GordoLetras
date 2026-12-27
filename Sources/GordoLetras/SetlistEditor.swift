import GordoCore
import SwiftUI

struct ShowSetlist: Codable, Equatable, Identifiable {
    var id = UUID()
    var title = ""
    var songs: [UUID] = []
}

struct SetlistEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var setlists: [ShowSetlist]
    @State private var selection: UUID?
    let songs: [Song]
    let save: ([ShowSetlist]) -> Void

    init(setlists: [ShowSetlist], songs: [Song], save: @escaping ([ShowSetlist]) -> Void) {
        _setlists = State(initialValue: setlists)
        _selection = State(initialValue: setlists.first?.id)
        self.songs = songs
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .top) {
                VStack {
                    List(selection: $selection) {
                        ForEach(setlists) { setlist in
                            Text(setlist.title.isEmpty ? "Nuevo setlist" : setlist.title).tag(setlist.id)
                        }
                    }
                    HStack {
                        Button("Añadir setlist") {
                            let setlist = ShowSetlist()
                            setlists.append(setlist)
                            selection = setlist.id
                        }
                        Button("Eliminar", role: .destructive) {
                            setlists.removeAll { $0.id == selection }
                            selection = setlists.first?.id
                        }.disabled(selection == nil)
                    }
                }.frame(width: 215)
                if let index = setlists.firstIndex(where: { $0.id == selection }) {
                    details(index)
                }
            }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Guardar") {
                    save(setlists.map { setlist in
                        var result = setlist
                        result.title = result.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        return result
                    })
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(setlists.contains { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
        .padding()
        .frame(width: 670, height: 390)
    }

    private func details(_ index: Int) -> some View {
        let members = setlists[index].songs
        let available = songs.filter { !members.contains($0.id) }
        return VStack(alignment: .leading) {
            TextField("Nombre", text: $setlists[index].title)
            List {
                ForEach(members, id: \.self) { id in
                    HStack {
                        Text(songs.first(where: { $0.id == id })?.title ?? "Canción no disponible")
                        Spacer()
                        Button { moveMember(id, in: index, by: -1) } label: { Image(systemName: "chevron.up") }
                            .accessibilityLabel("Subir canción").disabled(members.first == id)
                        Button { moveMember(id, in: index, by: 1) } label: { Image(systemName: "chevron.down") }
                            .accessibilityLabel("Bajar canción").disabled(members.last == id)
                        Button(role: .destructive) {
                            setlists[index].songs.removeAll { $0 == id }
                        } label: { Image(systemName: "minus.circle").accessibilityLabel("Quitar canción") }
                    }.buttonStyle(.borderless)
                }
            }
            Menu("Añadir canción") {
                ForEach(available) { song in
                    Button("\(song.title) · \(song.start.description)") { setlists[index].songs.append(song.id) }
                }
            }.disabled(available.isEmpty)
        }
    }

    private func moveMember(_ id: UUID, in index: Int, by offset: Int) {
        guard let source = setlists[index].songs.firstIndex(of: id),
              setlists[index].songs.indices.contains(source + offset) else { return }
        setlists[index].songs.swapAt(source, source + offset)
    }
}
