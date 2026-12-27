import GordoCore
import SwiftUI

struct CueEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cues: [SongCue]
    private let song: Song
    private let cursor: Int
    private let apply: ([SongCue]) -> Void

    init(song: Song, cursor: Int, apply: @escaping ([SongCue]) -> Void) {
        self.song = song
        self.cursor = cursor
        self.apply = apply
        _cues = State(initialValue: song.cues)
    }

    var body: some View {
        var candidate = song
        candidate.cues = cues.sorted { $0.startFrame < $1.startFrame }
        let problem = candidate.cueProblems.first
        return VStack(alignment: .leading) {
            Text("Indicaciones").font(.headline)
            Text("Intervalos en frames desde el inicio de la canción. El fin es exclusivo.")
                .foregroundStyle(.secondary)
            List {
                ForEach($cues) { $cue in
                    HStack {
                        TextField("Inicio", value: $cue.startFrame, format: .number).frame(width: 80)
                        TextField("Fin", value: $cue.endFrame, format: .number).frame(width: 80)
                        TextField("Indicación", text: $cue.text)
                        Button(role: .destructive) {
                            let id = cue.id
                            cues.removeAll { $0.id == id }
                        } label: { Image(systemName: "trash").accessibilityLabel("Eliminar indicación") }
                        .buttonStyle(.borderless)
                    }
                }
            }
            if let problem { Text(problem.reason).foregroundStyle(.red) }
            HStack {
                Button("Añadir en el cabezal") {
                    let end = min(song.rate.framesPerDay / 2, cursor + song.rate.rawValue * 2)
                    cues.append(SongCue(startFrame: cursor, endFrame: end, text: ""))
                }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Aplicar") { apply(candidate.cues); dismiss() }
                    .keyboardShortcut(.defaultAction).disabled(problem != nil)
            }
        }
        .padding()
        .frame(width: 560, height: 350)
    }
}
