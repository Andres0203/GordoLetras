import AppKit
import GordoCore
import SwiftUI

struct NamedDisplayProfile: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var appearance: DisplayAppearance
    var clock: ClockAppearance?
}

struct DisplayEditorView: View {
    @State private var appearance: DisplayAppearance
    @State private var clock: ClockAppearance
    @State private var sampleMode = StageMode.lyrics
    @State private var black = false
    @State private var profileName = ""
    @State private var namingProfile = false
    let profiles: [NamedDisplayProfile]
    let saveProfile: (String, DisplayAppearance, ClockAppearance?) -> Void
    let discard: () -> Void
    let title: String
    let global: Bool
    let standbyImage: CGImage?
    let save: (DisplayAppearance?, ClockAppearance?) -> Void

    init(appearance: DisplayAppearance, clock: ClockAppearance, title: String, global: Bool,
         standbyImage: CGImage?, profiles: [NamedDisplayProfile],
         saveProfile: @escaping (String, DisplayAppearance, ClockAppearance?) -> Void, discard: @escaping () -> Void,
         save: @escaping (DisplayAppearance?, ClockAppearance?) -> Void) {
        _appearance = State(initialValue: appearance)
        _clock = State(initialValue: clock)
        self.title = title
        self.global = global
        self.standbyImage = standbyImage
        self.save = save
        self.profiles = profiles
        self.saveProfile = saveProfile
        self.discard = discard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Menu("Perfiles") {
                    ForEach(profiles) { profile in
                        Button(profile.name) {
                            appearance = profile.appearance
                            if global, let savedClock = profile.clock { clock = savedClock }
                        }
                    }
                    Divider()
                    Button("Guardar copia del borrador…") { namingProfile = true }
                }
            }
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

                    }
                }
                Spacer()
                Button("Descartar") { discard() }.keyboardShortcut(.cancelAction)
                Button("Aplicar a salida") { save(appearance, global ? clock : nil) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(minWidth: 525, idealWidth: 625)
        .alert("Guardar perfil", isPresented: $namingProfile) {
            TextField("Nombre", text: $profileName)
            Button("Cancelar", role: .cancel) { }
            Button("Guardar") { saveProfile(profileName, appearance, global ? clock : nil); profileName = "" }
        }
    }

    private var preview: some View {
        var state = Self.testFrame
        state.stageMode = sampleMode
        state.fullBlack = black
        state.cueText = "Indicación de prueba"
        state.timecode = "00:00:08:12"
        return ProgramPreview(state: state, appearance: appearance,
                              clockAppearance: clock, clockText: clock.visible ? "00:12:34" : "",
                              standbyImage: standbyImage, showTimecode: false)
            .aspectRatio(16 / 9, contentMode: .fit)
    }

    private static let testFrame: RenderState = {
        var state = ShowController().render(at: 0)
        state.phraseIndex = 0
        state.text = "FRASE DE PRUEBA\nSegunda línea"
        state.previousText = "FRASE ANTERIOR"
        state.nextText = "SIGUIENTE FRASE\nSegunda línea"
        return state
    }()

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
            Toggle("Mostrar frase anterior", isOn: previousPhrase)
            Picker("Animación", selection: animation) {
                ForEach(LyricAnimation.allCases) { Text($0.rawValue).tag($0) }
            }
            Stepper("Duración: \(animationDuration.wrappedValue) ms", value: animationDuration, in: 40...1000, step: 20)
            Picker("Título de entrada", selection: $appearance.rules.title) {
                ForEach(LyricPresentation.Title.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if appearance.rules.title == .fixed {
                Stepper("Título: \(appearance.rules.titleSeconds) s", value: $appearance.rules.titleSeconds, in: 1...30)
            }
            Picker("Fin de letras", selection: $appearance.rules.closing) {
                ForEach(LyricPresentation.Closing.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("Vacíos instrumentales", isOn: $appearance.rules.clearsInstrumentalGaps)
            if appearance.rules.clearsInstrumentalGaps {
                Stepper("Umbral: \(appearance.rules.gapSeconds) s", value: $appearance.rules.gapSeconds, in: 1...60)
                Stepper("Permanencia: \(appearance.rules.holdSeconds) s", value: $appearance.rules.holdSeconds, in: 0...30)
                Stepper("Anticipación: \(appearance.rules.anticipationSeconds) s",
                        value: $appearance.rules.anticipationSeconds, in: 0...10)
            }
            region("Encabezado", settings: $appearance.stageHeader)
            region("Pie", settings: $appearance.stageFooter)
        }
    }

    private var previousPhrase: Binding<Bool> {
        Binding(get: { appearance.type.previousPhrase ?? false }, set: { appearance.type.previousPhrase = $0 })
    }

    private var animation: Binding<LyricAnimation> {
        Binding(get: { appearance.type.transition }, set: { appearance.type.animation = $0 })
    }

    private var animationDuration: Binding<Int> {
        Binding(get: { appearance.type.animationMilliseconds ?? 180 }, set: { appearance.type.animationMilliseconds = $0 })
    }

    private func region(_ title: String, settings: Binding<StageRegion>) -> some View {
        DisclosureGroup(title) {
            Toggle("Visible", isOn: settings.visible)
            TextField("Texto", text: settings.text)
            Stepper("Altura: \(settings.wrappedValue.height) %", value: settings.height, in: 4...20)
            Stepper("Opacidad: \(settings.wrappedValue.opacity) %", value: settings.opacity, in: 0...100, step: 5)
            ColorPicker("Fondo", selection: color(
                get: { settings.wrappedValue.background }, set: { settings.wrappedValue.background = $0 }
            ), supportsOpacity: false)
            ColorPicker("Texto", selection: color(
                get: { settings.wrappedValue.color }, set: { settings.wrappedValue.color = $0 }
            ), supportsOpacity: false)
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
    @ObservedObject var model: AppModel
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
            HStack {
                Text("Imagen de Standby")
                Text(model.standbyImage == nil ? "Sin imagen" : "Cargada").foregroundStyle(.secondary)
                Spacer()
                Button(model.standbyImage == nil ? "Elegir imagen…" : "Cambiar imagen…") { model.chooseStandbyImage() }
            }.padding(.horizontal)
            if !model.message.isEmpty {
                Text(model.message).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            }
            DisplayEditorView(appearance: model.appearance(for: songID), clock: model.clockAppearance,
                              title: songID == nil ? "Perfil global" : "Excepción por canción",
                              global: songID == nil, standbyImage: model.standbyImage,
                              profiles: model.displayProfiles,
                              saveProfile: { model.saveProfile(named: $0, appearance: $1, clock: $2) },
                              discard: { revision = UUID() }) { appearance, clock in
                model.saveDisplayAppearance(appearance, songID: songID, clock: clock)
                revision = UUID()
            }.id(revision)
        }
        .onChange(of: songID) { _ in revision = UUID() }
        .preferredColorScheme(theme.scheme)
        .background(WindowFramePersistence(name: "GordoLetrasDisplayEditor"))
    }
}
