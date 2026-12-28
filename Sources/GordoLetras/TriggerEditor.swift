import AppKit
import GordoCore
import SwiftUI
import UniformTypeIdentifiers

struct TriggerEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var clip: StageTrigger
    @State private var choosingImage = false
    @State private var imageError = false
    let save: (StageTrigger) -> Void

    init(clip: StageTrigger, save: @escaping (StageTrigger) -> Void) {
        _clip = State(initialValue: clip)
        self.save = save
    }

    var body: some View {
        VStack {
            Form {
                TextField("Nombre", text: $clip.name)
                TextField("Texto", text: $clip.text)
                TextField("Tecla (letra o número)", text: Binding(
                    get: { clip.key?.uppercased() ?? "" },
                    set: { clip.key = StageTrigger.normalizedKey($0) }
                )).help("Dispara este clip en Live. Si otra casilla usa la tecla, la pierde al guardar.")
                HStack {
                    Button(clip.image == nil ? "Adjuntar imagen…" : "Cambiar imagen…") { choosingImage = true }
                    if clip.image != nil { Button("Quitar imagen") { clip.image = nil } }
                    if imageError { Text("No se pudo leer la imagen.").foregroundStyle(.red) }
                }
                Picker("Composición", selection: $clip.placement) {
                    ForEach(StageTrigger.Placement.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Stepper("Región: \(clip.percentage) %", value: $clip.percentage, in: 10...60, step: 5)
                    .disabled(clip.placement == .full)
                ColorPicker("Fondo", selection: Binding(get: {
                    Color(nsColor: DisplayAppearance.color(clip.backgroundRGB))
                }, set: { color in
                    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                    clip.backgroundRGB = Int(rgb.redComponent * 255) << 16
                        | Int(rgb.greenComponent * 255) << 8 | Int(rgb.blueComponent * 255)
                }), supportsOpacity: false)
                Stepper("Opacidad: \(clip.opacity) %", value: $clip.opacity, in: 0...100, step: 5)
                Stepper(clip.durationSeconds == 0 ? "Duración manual" : "Duración: \(clip.durationSeconds) s",
                        value: $clip.durationSeconds, in: 0...3600)
                Toggle("Mantener al cambiar de canción", isOn: $clip.survivesSongChange)
            }
            HStack {
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Guardar") { save(clip); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding().frame(width: 430)
        .fileImporter(isPresented: $choosingImage, allowedContentTypes: [.image]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let image = CueImage.load(from: url) {
                clip.image = image
                imageError = false
            } else { imageError = true }
        }
    }
}

struct TriggerPreview: View, Equatable {
    let clip: StageTrigger

    var body: some View {
        ZStack {
            Color(nsColor: DisplayAppearance.color(clip.backgroundRGB))
            if let image = clip.image { CueImagePreview(data: image, dimmed: !clip.text.isEmpty).equatable() }
            Text(clip.text).foregroundStyle(.white).font(.title2).multilineTextAlignment(.center).padding(8)
        }.opacity(Double(clip.opacity) / 100)
    }
}
