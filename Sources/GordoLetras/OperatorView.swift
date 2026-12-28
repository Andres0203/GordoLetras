import AppKit
import GordoCore
import SwiftUI

/// Live workspace. Browsing and timing drafts stay separate from program output.
struct OperatorView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var library: LibraryModel
    var showsSongList = true
    var showsLyrics = true
    var showsTimeline = true
    var showsTriggers = true
    var showsPreview = true
    var showsInspector = true
    @State private var seek = 0.0
    @State private var editingSetlists = false
    @State private var clockOpen = false
    @State private var consultedSong: UUID?
    @State private var songSearch = ""
    @State private var searchingSongs = false
    @State private var connectionsOpen = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 4) {
            VSplitView {
                mainPanels.background(SplitPersistence(key: "split.live.timeline"))
                if showsTimeline, let song = library.songs.first(where: { $0.id == consultedSong }) ?? model.snapshot.song {
                    LiveTimeline(song: song, timecode: model.snapshot.render.timecode,
                                 canEdit: song.id == model.snapshot.song?.id,
                                 apply: library.applyTimeline)
                        .frame(minHeight: 150, idealHeight: 195)
                }
            }
            if showsTriggers {
                HStack {
                    ForEach(model.triggers.indices, id: \.self) { i in
                        let clip = model.triggers[i]
                        let active = model.snapshot.render.triggerSlot == i
                        Button { model.fireTrigger(i) } label: {
                            VStack(spacing: 2) {
                                if let image = clip.image {
                                    CueImagePreview(data: image, dimmed: false).equatable()
                                        .frame(width: 35, height: 18)
                                } else {
                                    Image(systemName: active ? "play.fill" : "bolt")
                                }
                                Text("\(i + 1) · \(clip.name.isEmpty ? "Clip" : clip.name)").lineLimit(1)
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(active ? .blue : .gray)
                        .accessibilityAddTraits(active ? [.isSelected] : [])
                        .disabled(!clip.hasContent || model.snapshot.render.fullBlack || model.snapshot.render.showsStandby)
                    }
                }.controlSize(.small).padding(6)
            }
        }
        .frame(minWidth: 1120, minHeight: 670)
    }

    private var mainPanels: some View {
        HSplitView {
            if showsSongList {
                liveSetlist.frame(minWidth: 220, idealWidth: 275, maxWidth: 420)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        status
                        Spacer()
                        Button { connectionsOpen.toggle() } label: { Label("Conexiones", systemImage: "cable.connector") }
                            .popover(isPresented: $connectionsOpen) {
                                Form { inputSection; timingSection; outputSection }
                                    .formStyle(.grouped).frame(width: 420, height: 545)
                            }
                        Button { clockOpen.toggle() } label: { Label("Reloj", systemImage: "clock") }
                            .popover(isPresented: $clockOpen) { clockControls.padding().frame(width: 420) }
                    }
                    if showsPreview { preview }
                    controls
                    HStack {
                        Button(model.snapshot.render.stageMode == .standby ? "Salir de Standby" : "Standby") {
                            model.toggleStageMode(.standby)
                        }
                        Button(model.snapshot.render.stageMode == .blankLyrics ? "Mostrar letras" : "Blank Lyrics Only") {
                            model.toggleStageMode(.blankLyrics)
                        }
                    }
                    if showsInspector { diagnostics }
                    if !model.message.isEmpty {
                        Text(model.message).foregroundColor(.orange)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 440)
            .background(SplitPersistence(key: "split.live.main"))

            if showsLyrics {
              let snapshot = model.snapshot
              PhraseListView(phrases: snapshot.phrases, current: snapshot.render.phraseIndex,
                           song: snapshot.song, revision: snapshot.render.contentRevision, mode: snapshot.render.mode,
                           select: { model.select(phrase: $0, revision: snapshot.render.contentRevision) })
                .equatable()
                .frame(minWidth: 280)
            }
        }
        .padding(12)
        .frame(minHeight: 430)
        .onChange(of: library.live) { if $0 { editingSetlists = false } }
        .sheet(isPresented: $editingSetlists) {
            SetlistEditor(setlists: library.setlists, songs: library.songs, save: library.saveSetlists)
        }
    }

    private var liveSetlist: some View {
        let members = library.selectedSetlist == nil ? library.songs : library.setlistSongs
        let visible = members.filter { songSearch.isEmpty || $0.title.localizedStandardContains(songSearch) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Setlist").font(.headline)
                Spacer()
                Button { openWindow(id: "library") } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Abrir el editor de canciones")
                Button {
                    searchingSongs.toggle()
                    if !searchingSongs { songSearch = "" }
                } label: { Image(systemName: "magnifyingglass") }.accessibilityLabel("Buscar canciones")
                Menu {
                    Button("Todas las canciones") { library.selectSetlist(nil) }
                    ForEach(library.setlists) { list in Button(list.title) { library.selectSetlist(list.id) } }
                    Divider()
                    Button("Editar listas guardadas…") { editingSetlists = true }.disabled(library.live)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Opciones del Setlist")
            }
            if searchingSongs { TextField("Buscar canciones", text: $songSearch) }
            List(selection: $consultedSong) {
                ForEach(visible) { song in
                    HStack {
                        Image(systemName: "play.fill").opacity(model.snapshot.song?.id == song.id ? 1 : 0)
                        VStack(alignment: .leading) {
                            Text(song.title).lineLimit(1)
                            Text(song.start.description).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }.tag(song.id)
                    .simultaneousGesture(TapGesture(count: 2).onEnded { activate(song.id) })
                }
            }.listStyle(.plain)
            if case .ambiguous = model.snapshot.songMatch {
                Text("Rangos LTC superpuestos. Selecciona la canción correcta.").font(.caption).foregroundStyle(.orange)
            }
            Button("Activar canción") { if let consultedSong { activate(consultedSong) } }
                .disabled(consultedSong == nil)
        }.padding(8)
    }

    private func activate(_ id: UUID) {
        model.selectSong(id)
        consultedSong = nil
    }

    private func songLabel(_ song: Song) -> String {
        "\(song.title) · \(song.start.description) · \(song.rate.rawValue) fps"
    }

    private var inputSection: some View {
        Section("Entrada LTC") {
            Picker("Dispositivo", selection: $model.deviceUID) {
                Text("—").tag("")
                ForEach(model.devices) { Text($0.name).tag($0.uid) }
                if !model.deviceUID.isEmpty && model.selectedDevice == nil {
                    Text("(desconectado)").tag(model.deviceUID)
                }
            }
            .disabled(library.live)
            Picker("Canal", selection: $model.channel) {
                let count = max(model.selectedDevice?.inputChannels ?? 1, model.channel + 1)
                ForEach(0..<count, id: \.self) { Text("\($0 + 1)").tag($0) }
            }
            .disabled(library.live)
            if let device = model.selectedDevice {
                LabeledContent("Muestreo / buffer",
                               value: "\(Int(device.sampleRate)) Hz / \(device.bufferFrames)")
                LabeledContent("Latencia declarada", value: "\(device.latencyFrames) muestras")
            }
            HStack {
                Button(model.captureRequested ? "Detener captura" : "Iniciar captura") {
                    model.captureRequested ? model.stopCapture() : model.startCapture()
                }
                .disabled(model.deviceUID.isEmpty && !model.captureRequested)
                Text(model.capturing ? "Capturando" : "Parada").foregroundColor(.secondary)
            }
            LabeledContent("Nivel pico / RMS",
                           value: String(format: "%.1f / %.1f dBFS", model.snapshot.level.peakDBFS,
                                         model.snapshot.level.rmsDBFS))
            ProgressView(value: min(max((model.snapshot.level.peakDBFS + 60) / 60, 0), 1))
        }
    }

    private var timingSection: some View {
        Section("Tiempo") {
            Picker("Fuente", selection: $model.source) {
                ForEach(TimeSource.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .disabled(library.live)
            Picker("Frame rate", selection: $model.rate) {
                ForEach(FrameRate.allCases) { Text("\($0.rawValue) fps NDF").tag($0) }
            }
            .disabled(library.live)
            Stepper("Freewheel: \(Int(model.freewheelMs)) ms", value: $model.freewheelMs,
                    in: 0...2000, step: 50)
                .disabled(library.live)
            Stepper("Aguante con señal dañada: \(Int(model.damagedSeconds)) s", value: $model.damagedSeconds,
                    in: 0...20, step: 1)
                .disabled(library.live)
            Stepper("Ajuste de entrada: \(Int(model.inputTrimMs)) ms", value: $model.inputTrimMs,
                    in: -200...200, step: 1)
                .disabled(library.live)
            Stepper("Compensación de salida: \(Int(model.outputOffsetMs)) ms", value: $model.outputOffsetMs,
                    in: -200...200, step: 1)
                .disabled(library.live)
            if model.source == .simulation {
                HStack {
                    Button(model.snapshot.simulationRunning ? "Pausar" : "Simular") { model.toggleSimulation() }
                    Slider(value: $seek, in: 0...3600) { editing in
                        if !editing { model.seekSimulation(to: seek) }
                    }
                    Text("\(Int(seek)) s").monospacedDigit()
                }
            }
        }
    }

    private var outputSection: some View {
        Section("Salida HDMI") {
            Picker("Pantalla", selection: $model.screenID) {
                Text("—").tag("")
                ForEach(model.screens) { screen in
                    Text(screen.name + (screen.external ? " (externa)" : " (integrada)")
                         + (screen.mirrored ? " — EN ESPEJO" : "")).tag(screen.id)
                }
                if !model.screenID.isEmpty && !model.screens.contains(where: { $0.id == model.screenID }) {
                    Text("(desconectada)").tag(model.screenID)
                }
            }
            .disabled(library.live)
            HStack {
                Button("Abrir salida") { model.openOutput() }.disabled(model.screenID.isEmpty)
                Button("Cerrar salida") { model.closeOutput() }.disabled(model.outputStatus == .closed)
                Text(model.outputStatus.rawValue)
                    .foregroundColor(model.outputStatus == .disconnected ? .red : .secondary)
            }
            Button(model.standbyImage == nil ? "Elegir imagen de Standby…" : "Cambiar imagen de Standby…") {
                model.chooseStandbyImage()
            }.disabled(library.live)
            Toggle("Mostrar timecode en la salida (pruebas)", isOn: $model.showOutputTimecode)
        }
    }

    private var status: some View {
        let render = model.snapshot.render
        return HStack(spacing: 16) {
            Text(render.syncState == .waiting ? "NO LTC" : render.syncState.rawValue.uppercased())
                .font(.callout.bold())
                .foregroundColor(color(render.syncState))
            Text(render.timecode).font(.system(.callout, design: .monospaced))
            Text(render.mode.rawValue)
                .font(.callout)
                .foregroundColor(render.mode == .manual ? .orange : .secondary)
        }
    }

    private var clockControls: some View {
        DisclosureGroup("Reloj del show · \(model.clockLabel)") {
            HStack {
                Picker("Modo", selection: $model.clockMode) {
                    ForEach(ShowClock.Mode.allCases) { Text($0.rawValue).tag($0) }
                }.onChange(of: model.clockMode) { _ in model.resetClock() }
                if model.clockMode == .remain {
                    TextField("Minutos", value: $model.clockMinutes, format: .number)
                        .frame(width: 55).accessibilityLabel("Minutos")
                    Text(":")
                    TextField("Segundos", value: $model.clockSeconds, format: .number)
                        .frame(width: 45).accessibilityLabel("Segundos")
                }
                Button(model.clockRunning ? "Pausar" : "Iniciar") { model.toggleClock() }
                Button("Preparar") { model.resetClock() }
            }
        }
        .onChange(of: model.clockMinutes) { _ in if !model.clockRunning { model.resetClock() } }
        .onChange(of: model.clockSeconds) { _ in if !model.clockRunning { model.resetClock() } }
    }

    private var preview: some View {
        let state = model.presentedState ?? model.snapshot.render
        return ProgramPreview(state: state, appearance: model.appearance(for: state.songID),
                              clockAppearance: model.clockAppearance,
                              clockText: model.clockAppearance.visible ? model.clockLabel : "",
                              standbyImage: model.standbyImage, showTimecode: model.showOutputTimecode)
            .aspectRatio(16 / 9, contentMode: .fit)
    }

    private var controls: some View {
        HStack {
            Button("Resincronizar (⌘R)") { model.resync() }
                .keyboardShortcut("r", modifiers: .command)
            Button("Letras") { model.showLyrics() }
            Button(model.snapshot.render.fullBlack ? "Quitar Full Black (⌘B)" : "Full Black (⌘B)") {
                model.toggleBlack()
            }
            .keyboardShortcut("b", modifiers: .command)
            Text("← → cambian de frase").font(.caption).foregroundColor(.secondary)
        }
        // Invisible: they only carry the arrow key shortcuts.
        .background {
            Group {
                Button("") { if stageKeysAvailable { model.previous() } }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { if stageKeysAvailable { model.next() } }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { if stageKeysAvailable { model.previous() } }.keyboardShortcut(.upArrow, modifiers: [])
                Button("") { if stageKeysAvailable { model.next() } }.keyboardShortcut(.downArrow, modifiers: [])
                Button("") { if stageKeysAvailable { model.next() } }.keyboardShortcut(.space, modifiers: [])
                Button("") { if stageKeysAvailable { model.showSongBoundary(closing: false) } }.keyboardShortcut(.home, modifiers: [])
                Button("") { if stageKeysAvailable { model.showSongBoundary(closing: true) } }.keyboardShortcut(.end, modifiers: [])
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    private var stageKeysAvailable: Bool { !(NSApp.keyWindow?.firstResponder is NSTextView) }

    private var diagnostics: some View {
        let s = model.snapshot
        let c = s.counters
        return GroupBox("Diagnóstico") {
            VStack(alignment: .leading, spacing: 4) {
                Text("Frames aceptados \(c.accepted) · rechazados \(c.rejected) · perdidos \(c.missed)")
                Text("Saltos \(c.jumps) · entre canciones \(s.songJumps) · pérdidas de señal \(c.dropouts) · recortes \(s.level.clippedSamples)")
                Text(String(format: "FPS medidos %@ · residuo %.2f ms · adquisición %@",
                            s.measuredFPS.map { String(format: "%.3f", $0) } ?? "—",
                            s.residualMilliseconds,
                            s.lastAcquisitionMilliseconds.map { String(format: "%.0f ms", $0) } ?? "—"))
                Text("Overruns \(model.overruns) · sobrecargas Core Audio \(model.overloads)")
                Text("Error de software en cambios de frase p95: "
                     + (s.p95ErrorMilliseconds.map { String(format: "%.1f ms", $0) } ?? "—"))
                Button("Exportar log… (⌘E)") { model.exportDiagnostics() }
                    .keyboardShortcut("e", modifiers: .command)
                Button("Mostrar audio de fallos…") { model.showCaptures() }
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func color(_ state: SyncState) -> Color {
        switch state {
        case .waiting: return .secondary
        case .locked: return Color(red: 0.282, green: 0.725, blue: 0.506)
        case .freewheel: return Color(red: 0.894, green: 0.702, blue: 0.306)
        case .hold: return Color(red: 0.851, green: 0.365, blue: 0.388)
        }
    }
}
