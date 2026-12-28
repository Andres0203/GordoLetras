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
    private var textStyle: Binding<StageTrigger.TextAppearance> {
        Binding(get: { clip.textAppearance ?? StageTrigger.TextAppearance() },
                set: { clip.textAppearance = $0 })
    }

    init(clip: StageTrigger, save: @escaping (StageTrigger) -> Void) {
        _clip = State(initialValue: clip)
        self.save = save
    }

    var body: some View {
        VStack {
            Form {
                TextField("Nombre", text: $clip.name)
                TextField("Texto", text: $clip.text)
                DisclosureGroup("Formato del texto en HDMI") {
                    Stepper("Tamaño: \(textStyle.wrappedValue.size) % de la pantalla", value: textStyle.size, in: 2...24)
                    ColorPicker("Color del texto", selection: color(get: { textStyle.wrappedValue.rgb },
                                                               set: { textStyle.wrappedValue.rgb = $0 }),
                                supportsOpacity: false)
                    Picker("Alineación", selection: textStyle.horizontal) {
                        ForEach(StageTrigger.TextAppearance.Horizontal.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Posición vertical", selection: textStyle.vertical) {
                        ForEach(StageTrigger.TextAppearance.Vertical.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
                ColorPicker("Color del botón en Live", selection: color(get: { clip.padRGB ?? 0x438ec6 },
                                                                    set: { clip.padRGB = $0 }),
                            supportsOpacity: false)
                    .help("Identifica este disparador en la botonera. El fondo de HDMI se configura aparte.")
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
                Button("Aplicar") { save(clip) }.help("Aplicar y mantener abierta la ventana")
                Button("Aplicar y cerrar") { save(clip); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding().frame(width: 510).frame(minHeight: 515).studioGlass(.auxiliary)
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
    private func color(get: @escaping () -> Int, set: @escaping (Int) -> Void) -> Binding<Color> {
        Binding(get: { Color(nsColor: DisplayAppearance.color(get())) }, set: { selected in
            guard let rgb = NSColor(selected).usingColorSpace(.sRGB) else { return }
            set(Int(rgb.redComponent * 255) << 16 | Int(rgb.greenComponent * 255) << 8 | Int(rgb.blueComponent * 255))
        })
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
