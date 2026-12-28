import AppKit
import GordoCore
import SwiftUI

struct DisplayEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var appearance: DisplayAppearance
    @State private var clock: ClockAppearance
    @State private var sampleMode = StageMode.lyrics
    @State private var black = false
    let title: String
    let global: Bool
    let standbyImage: CGImage?
    let save: (DisplayAppearance?, ClockAppearance?) -> Void

    init(appearance: DisplayAppearance, clock: ClockAppearance, title: String, global: Bool,
         standbyImage: CGImage?, save: @escaping (DisplayAppearance?, ClockAppearance?) -> Void) {
        _appearance = State(initialValue: appearance)
        _clock = State(initialValue: clock)
        self.title = title
        self.global = global
        self.standbyImage = standbyImage
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            preview
            HStack {
                Picker("Prueba de salida", selection: $sampleMode) {
                    Text("Letras").tag(StageMode.lyrics)
                    Text("Blank Lyrics Only").tag(StageMode.blankLyrics)
                    Text("Standby").tag(StageMode.standby)
                }.pickerStyle(.segmented)
                Toggle("Full Black", isOn: $black).toggleStyle(.button)
            }
            TabView {
                textSettings.tabItem { Text("Letras") }
                layoutSettings.tabItem { Text("Composición") }
                if global { clockSettings.tabItem { Text("Reloj") } }
            }
            .frame(height: 265)
            HStack {
                Button(global ? "Restablecer" : "Usar perfil global") {
                    if global {
                        appearance = DisplayAppearance()
                        clock = ClockAppearance()
                    } else {
                        save(nil, nil)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Aplicar a salida") { save(appearance, global ? clock : nil) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 625)
    }

    private var preview: some View {
        let lyrics = !black && sampleMode == .lyrics
        let normalBackground = !black && sampleMode != .standby
        let direction = normalBackground && appearance.showsDirections ? "Indicación de prueba" : ""
        return StagePreview(text: lyrics ? "FRASE DE PRUEBA\nSegunda línea" : "",
                            style: LineStyle(), cueText: direction,
                            appearance: normalBackground ? appearance : DisplayAppearance(),
                            nextText: lyrics ? "SIGUIENTE FRASE\nSegunda línea" : "")
            .equatable()
            .overlay {
                if !black, sampleMode == .standby, let standbyImage {
                    Image(decorative: standbyImage, scale: 1).resizable().scaledToFit()
                } else if normalBackground && clock.visible {
                    ClockPreview(text: "00:12:34", appearance: clock)
                }
            }
            .overlay(alignment: .bottom) {
                if !direction.isEmpty {
                    Text(direction).foregroundStyle(.yellow).padding(.bottom, 10)
                }
            }
    }

    private var textSettings: some View {
        Form {
            Picker("Tipografía", selection: $appearance.type.font) {
                ForEach(DisplayFont.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Alineación", selection: $appearance.type.alignment) {
                ForEach(DisplayAlignment.allCases) { Text($0.rawValue).tag($0) }
            }
            Stepper("Tamaño de letras: \(appearance.scale) %", value: $appearance.scale, in: 50...200, step: 5)
            Stepper("Espaciado: \(appearance.type.spacing) %", value: $appearance.type.spacing, in: 0...60, step: 5)
            Toggle("Conservar el color de cada frase", isOn: Binding(
                get: { appearance.type.activeRGB == nil },
                set: { appearance.type.activeRGB = $0 ? nil : 0xffffff }
            ))
            if appearance.type.activeRGB != nil {
                ColorPicker("Frase activa", selection: color(
                    get: { appearance.type.activeRGB ?? 0xffffff }, set: { appearance.type.activeRGB = $0 }
                ), supportsOpacity: false)
            }
            Stepper("Líneas de la frase siguiente: \(appearance.type.secondaryLines)",
                    value: $appearance.type.secondaryLines, in: 0...4)
            if appearance.type.secondaryLines > 0 {
                ColorPicker("Frase siguiente", selection: color(
                    get: { appearance.type.secondaryRGB }, set: { appearance.type.secondaryRGB = $0 }
                ), supportsOpacity: false)
                Stepper("Opacidad secundaria: \(appearance.type.secondaryOpacity) %",
                        value: $appearance.type.secondaryOpacity, in: 10...100, step: 5)
            }
        }
    }

    private var layoutSettings: some View {
        Form {
            Stepper("Margen lateral: \(appearance.margin) %", value: $appearance.margin, in: 0...25)
            ColorPicker("Fondo", selection: color(
                get: { appearance.backgroundRGB }, set: { appearance.backgroundRGB = $0 }
            ), supportsOpacity: false)
            Toggle("Mostrar indicaciones", isOn: $appearance.showsDirections)
            Picker("Desplazamiento", selection: $appearance.type.smoothScroll) {
                Text("Por frases").tag(false)
                Text("Fluido").tag(true)
            }
            Picker("Transición", selection: $appearance.type.fade) {
                Text("Corte").tag(false)
                Text("Fundido").tag(true)
            }.disabled(appearance.type.smoothScroll)
        }
    }

    private var clockSettings: some View {
        Form {
            Toggle("Mostrar reloj del show en HDMI", isOn: $clock.visible)
            ColorPicker("Color del reloj", selection: color(
                get: { clock.rgb }, set: { clock.rgb = $0 }
            ), supportsOpacity: false)
            Stepper("Tamaño: \(clock.size) % de la altura", value: $clock.size, in: 2...8)
            Picker("Posición vertical", selection: $clock.top) {
                Text("Arriba").tag(true)
                Text("Abajo").tag(false)
            }
            Picker("Posición horizontal", selection: $clock.right) {
                Text("Derecha").tag(true)
                Text("Izquierda").tag(false)
            }
        }
    }

    private func color(get: @escaping () -> Int, set: @escaping (Int) -> Void) -> Binding<Color> {
        Binding(get: { Color(nsColor: DisplayAppearance.color(get())) }, set: { value in
            guard let rgb = NSColor(value).usingColorSpace(.sRGB) else { return }
            let red = Int((rgb.redComponent * 255).rounded())
            let green = Int((rgb.greenComponent * 255).rounded())
            let blue = Int((rgb.blueComponent * 255).rounded())
            set((red << 16) | (green << 8) | blue)
        })
    }
}

/// An independent native window. The local form is a draft until explicitly applied.
struct DisplayWindow: View {
    let model: AppModel
    @ObservedObject var library: LibraryModel
    @State private var songID: UUID?
    @State private var revision = UUID()
    @AppStorage("workspaceTheme") private var theme = WorkspaceTheme.automatic

    var body: some View {
        VStack {
            Picker("Ámbito", selection: $songID) {
                Text("Perfil global").tag(UUID?.none)
                ForEach(library.songs) { song in
                    Text("Excepción: \(song.title)").tag(Optional(song.id))
                }
            }.padding(.horizontal)
            DisplayEditorView(appearance: model.appearance(for: songID), clock: model.clockAppearance,
                              title: songID == nil ? "Perfil global" : "Excepción por canción",
                              global: songID == nil, standbyImage: model.standbyImage) { appearance, clock in
                model.saveDisplayAppearance(appearance, songID: songID, clock: clock)
                revision = UUID()
            }.id(revision)
        }
        .onChange(of: songID) { _ in revision = UUID() }
        .preferredColorScheme(theme.scheme)
    }
}
