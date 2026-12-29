import GordoCore
import SwiftUI

struct SongTimingEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var song: Song
    let apply: (Song) -> Void
    @State private var identificationStart: String
    @State private var identificationEnd: String
    @State private var lyricsEnd: String
    @State private var shift = ""
    @State private var error = ""

    init(song: Song, apply: @escaping (Song) -> Void) {
        _song = State(initialValue: song)
        self.apply = apply
        _identificationStart = State(initialValue: song.timing?.identificationStart?.description ?? "")
        _identificationEnd = State(initialValue: song.timing?.identificationEnd?.description ?? "")
        _lyricsEnd = State(initialValue: song.timing?.lyricsEnd?.description ?? "")
    }

    var body: some View {
        VStack(alignment: .leading) {
            Form {
                TextField("Inicio de identificación", text: $identificationStart)
                TextField("Fin de identificación", text: $identificationEnd)
                TextField("Fin de letras", text: $lyricsEnd)
                TextField("Compensación de eventos ±HH:MM:SS:FF", text: $shift)
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            HStack {
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Aplicar") { commit(close: false) }.help("Aplicar al borrador y continuar")
                Button("Aplicar y cerrar") { commit(close: true) }.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(width: 490).studioGlass(.auxiliary)
    }

    private func commit(close: Bool) {
        let fields = [identificationStart, identificationEnd, lyricsEnd]
        let codes = fields.map { Timecode($0, rate: song.rate) }
        guard zip(fields, codes).allSatisfy({ $0.0.isEmpty || $0.1 != nil }) else {
            error = "Usa HH:MM:SS:FF para los límites."
            return
        }
        var updated = song
        updated.timing = fields.allSatisfy(\.isEmpty) ? nil : SongTiming(
            identificationStart: codes[0], identificationEnd: codes[1], lyricsEnd: codes[2]
        )
        if !shift.isEmpty {
            let signed = shift.first == "-" || shift.first == "+"
            let value = signed ? String(shift.dropFirst()) : shift
            guard let tc = Timecode(value, rate: song.rate),
                  updated.offsetEvents(by: tc.frameNumber(at: song.rate) * (shift.first == "-" ? -1 : 1)) else {
                error = "La compensación queda fuera de los límites."
                return
            }
        }
        if let problem = updated.problems().first {
            error = problem.reason
            return
        }
        apply(updated)
        song = updated
        shift = ""
        error = ""
        if close { dismiss() }
    }
}
