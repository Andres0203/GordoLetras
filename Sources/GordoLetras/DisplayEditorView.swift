import AppKit
import GordoCore
import SwiftUI

struct DisplayEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var appearance: DisplayAppearance
    let save: (DisplayAppearance) -> Void

    init(appearance: DisplayAppearance, save: @escaping (DisplayAppearance) -> Void) {
        _appearance = State(initialValue: appearance)
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StagePreview(text: "FRASE DE PRUEBA\nSegunda línea", style: LineStyle(), appearance: appearance)
                .equatable()
                .overlay(alignment: .bottom) {
                    if appearance.showsDirections {
                        Text("Indicación de prueba").foregroundStyle(.yellow).padding(.bottom, 10)
                    }
                }
            Form {
                Stepper("Tamaño global: \(appearance.scale) %", value: $appearance.scale, in: 50...200, step: 5)
                Stepper("Margen lateral: \(appearance.margin) %", value: $appearance.margin, in: 0...25)
                ColorPicker("Fondo", selection: background, supportsOpacity: false)
                Toggle("Mostrar indicaciones", isOn: $appearance.showsDirections)
            }
            HStack {
                Button("Restablecer") { appearance = DisplayAppearance() }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Guardar") { save(appearance); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 580)
    }

    private var background: Binding<Color> {
        Binding(get: { appearance.background }, set: { value in
            guard let color = NSColor(value).usingColorSpace(.sRGB) else { return }
            let red = Int((color.redComponent * 255).rounded())
            let green = Int((color.greenComponent * 255).rounded())
            let blue = Int((color.blueComponent * 255).rounded())
            appearance.backgroundRGB = (red << 16) | (green << 8) | blue
        })
    }
}
