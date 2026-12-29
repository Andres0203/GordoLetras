import AppKit
import GordoCore
import SwiftUI
import UniformTypeIdentifiers

struct CueEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cues: [SongCue]
    @State private var importingImage = false
    @State private var imageTarget: UUID?
    @State private var imageError: String?
    private let song: Song
    private let cursor: Int
    private let selected: UUID?
    private let apply: ([SongCue]) -> Void

    init(song: Song, cursor: Int, selected: UUID? = nil, apply: @escaping ([SongCue]) -> Void) {
        self.song = song
        self.cursor = cursor
        self.selected = selected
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
                    if selected == nil || selected == cue.id {
                        if selected != nil { fields($cue) }
                        else {
                            DisclosureGroup(cue.text.isEmpty ? "Indicación o imagen" : cue.text) {
                                fields($cue)
                            }
                        }
                    }
                }
            }
            if let problem { Text(problem.reason).foregroundStyle(.red) }
            if let imageError { Text(imageError).foregroundStyle(.red) }
            HStack {
                if selected == nil {
                    Button("Añadir en el cabezal") {
                        let end = min(song.rate.framesPerDay / 2, cursor + song.rate.rawValue * 2)
                        cues.append(SongCue(startFrame: cursor, endFrame: end, text: "Nueva indicación"))
                    }.help("Añadir indicación desde la posición del cabezal")
                }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Aplicar") { apply(candidate.cues) }.disabled(problem != nil)
                Button("Aplicar y cerrar") { apply(candidate.cues); dismiss() }
                    .keyboardShortcut(.defaultAction).disabled(problem != nil)
            }
        }
        .padding()
        .frame(width: 660, height: 350).studioGlass(.auxiliary)
        .fileImporter(isPresented: $importingImage, allowedContentTypes: [.image]) { result in
            defer { imageTarget = nil }
            imageError = nil
            guard let index = cues.firstIndex(where: { $0.id == imageTarget }) else { return }
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                guard let image = CueImage.load(from: url) else {
                    imageError = "No se pudo preparar la imagen de la indicación."
                    return
                }
                cues[index].image = image
            } catch {
                imageError = error.localizedDescription
            }
        }
    }
    private func fields(_ cue: Binding<SongCue>) -> some View {
        let style = Binding(
            get: { cue.wrappedValue.appearance ?? SongCue.TextAppearance() },
            set: { cue.wrappedValue.appearance = $0 }
        )
        let font = Binding(
            get: { style.wrappedValue.font.flatMap(DisplayFont.init(rawValue:)) ?? .system },
            set: { style.wrappedValue.font = $0.rawValue }
        )
        let color = Binding(
            get: { Color(nsColor: DisplayAppearance.color(style.wrappedValue.rgb)) },
            set: { choice in
                guard let rgb = NSColor(choice).usingColorSpace(.sRGB) else { return }
                style.wrappedValue.rgb = Int(rgb.redComponent * 255) << 16
                    | Int(rgb.greenComponent * 255) << 8 | Int(rgb.blueComponent * 255)
            }
        )
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Texto de la indicación", text: cue.text)
            HStack {
                TextField("Inicio", value: cue.startFrame, format: .number)
                TextField("Fin", value: cue.endFrame, format: .number)
            }
            Picker("Tipografía", selection: font) {
                ForEach(DisplayFont.allCases) { Text($0.rawValue).tag($0) }
            }
            HStack {
                ColorPicker("Color de la indicación", selection: color, supportsOpacity: false)
                Spacer()
                Stepper("Tamaño: \(style.wrappedValue.size) %", value: style.size, in: 1...8)
            }
            HStack {
                Button(cue.wrappedValue.image == nil ? "Elegir imagen…" : "Cambiar imagen…") {
                    imageTarget = cue.wrappedValue.id
                    importingImage = true
                }
                if cue.wrappedValue.image != nil { Button("Quitar imagen") { cue.wrappedValue.image = nil } }
                Spacer()
                Button(role: .destructive) {
                    let id = cue.wrappedValue.id
                    cues.removeAll { $0.id == id }
                } label: { Image(systemName: "trash") }
                .accessibilityLabel("Eliminar indicación").help("Eliminar indicación").buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 5)
    }
}
