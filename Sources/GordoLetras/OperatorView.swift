import GordoCore
import SwiftUI

/// Technical interface only; the visual design belongs to a later block.
struct OperatorView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var library: LibraryModel
    var showsSongList = true
    @State private var seek = 0.0
    @State private var editingSetlists = false
    @State private var clockOpen = false
    @State private var consultedSong: UUID?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 4) {
          VSplitView {
            mainPanels
            if let song = library.songs.first(where: { $0.id == consultedSong }) ?? model.snapshot.song {
                LiveTimeline(song: song, timecode: model.snapshot.render.timecode,
                             canEdit: song.id == model.snapshot.song?.id,
                             apply: library.applyTimeline)
                    .frame(minHeight: 150, idealHeight: 195)
            }
          }
          HStack {
              ForEach(model.triggers.indices, id: \.self) { i in
                  let clip = model.triggers[i]
                  Button("\(i + 1) · \(clip.name.isEmpty ? "Clip" : clip.name)") { model.fireTrigger(i) }
                      .tint(model.snapshot.render.triggerSlot == i ? .blue : .secondary)
                      .disabled(!clip.hasContent || model.snapshot.render.fullBlack || model.snapshot.render.showsStandby)
              }
          }.controlSize(.small).padding(6)
        }
        .frame(minWidth: 1120, minHeight: 670)
    }

    private var mainPanels: some View {
        HSplitView {
            Form {
                if showsSongList {
                    songSection
                    setlistSection
                }
                inputSection
                timingSection
                outputSection
            }
            .formStyle(.grouped)
            .frame(minWidth: 350, idealWidth: 410, maxWidth: 490)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        status
                        Spacer()
                        Button { clockOpen.toggle() } label: { Label("Reloj", systemImage: "clock") }
                            .popover(isPresented: $clockOpen) { clockControls.padding().frame(width: 420) }
                    }
                    preview
                    controls
                    HStack {
                        Button(model.snapshot.render.stageMode == .standby ? "Salir de Standby" : "Standby") {
                            model.toggleStageMode(.standby)
                        }
                        Button(model.snapshot.render.stageMode == .blankLyrics ? "Mostrar letras" : "Blank Lyrics Only") {
                            model.toggleStageMode(.blankLyrics)
                        }
                    }
                    diagnostics
                    if !model.message.isEmpty {
                        Text(model.message).foregroundColor(.orange)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 440)

            let snapshot = model.snapshot
            PhraseListView(phrases: snapshot.phrases, current: snapshot.render.phraseIndex,
                           song: snapshot.song, revision: snapshot.render.contentRevision,
                           select: { model.select(phrase: $0, revision: snapshot.render.contentRevision) })
                .equatable()
                .frame(minWidth: 280)
        }
        .padding(12)
        .frame(minHeight: 430)
        .onChange(of: library.live) { if $0 { editingSetlists = false } }
        .sheet(isPresented: $editingSetlists) {
            SetlistEditor(setlists: library.setlists, songs: library.songs, save: library.saveSetlists)
        }
    }

    private var songSection: some View {
        Section("Canción") {
            if let song = model.snapshot.song {
                LabeledContent("Activa", value: song.title)
                LabeledContent("Inicio", value: "\(song.start.description) · \(song.rate.rawValue) fps")
            } else {
                Text("Sin canción activa: la salida queda en negro.").foregroundColor(.orange)
            }
            switch model.snapshot.songMatch {
            case .waiting:
                Text("Esperando una referencia LTC.").foregroundColor(.secondary)
            case .outsideRanges:
                Text("TC fuera de los rangos guardados para estos fps.").foregroundColor(.orange)
            case .ambiguous(let ids):
                Text("Rangos SMPTE superpuestos. Elige la canción correcta.").foregroundColor(.orange)
                ForEach(library.songs.filter { ids.contains($0.id) }) { song in
                    Button(songLabel(song)) { model.selectSong(song.id) }
                }
            case .unique, .inactive:
                EmptyView()
            }
            Picker("Consultar canción", selection: $consultedSong) {
                Text("Canción activa").tag(UUID?.none)
                ForEach(library.songs) { song in Text(songLabel(song)).tag(Optional(song.id)) }
            }
            if let consultedSong {
                Button("Activar canción") {
                    model.selectSong(consultedSong)
                    self.consultedSong = nil
                }
            }
            Menu("Seleccionar en Manual") {
                ForEach(library.songs) { song in
                    Button(songLabel(song)) { model.selectSong(song.id) }
                }
            }.disabled(library.songs.isEmpty)
            Button("Biblioteca… (⌘L)") { openWindow(id: "library") }
                .keyboardShortcut("l", modifiers: .command)
            ForEach(library.warnings, id: \.self) { Text($0).foregroundColor(.orange) }
        }
    }

    private var setlistSection: some View {
        Section("Disparadores por setlist") {
            Picker("Setlist", selection: Binding(get: { library.selectedSetlist }, set: library.selectSetlist)) {
                Text("—").tag(UUID?.none)
                ForEach(library.setlists) { setlist in
                    Text(setlist.title).tag(Optional(setlist.id))
                }
            }
            ForEach(library.setlistSongs) { song in
                Button(songLabel(song)) { model.selectSong(song.id) }
            }
            Button("Editar setlists…") { editingSetlists = true }.disabled(library.live)
        }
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
            Text(render.syncState.rawValue)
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
        let render = model.snapshot.render
        let appearance = model.appearance(for: render.songID)
        return ZStack {
            GeometryReader { proxy in
                let stage = CGRect(origin: .zero, size: proxy.size)
                let composition = render.trigger?.layout(in: stage)
                let lyrics = composition?.lyrics ?? stage
                if !lyrics.isEmpty {
                    StagePreview(text: render.visibleText, style: render.style,
                                 cueImage: render.showsCue ? render.cueImage : nil,
                                 cueText: render.showsCue && appearance.showsDirections ? render.cueText : "",
                                 appearance: render.fullBlack || render.showsStandby ? DisplayAppearance() : appearance,
                                 nextText: render.showsAdjacentPhrases ? render.nextText : "",
                                 previousText: render.showsAdjacentPhrases ? render.previousText : "",
                                 closingLine: render.showsLyrics && render.lyricState == .closingLine,
                                 runs: render.localFormat)
                        .equatable()
                        .frame(width: lyrics.width, height: lyrics.height)
                        .position(x: lyrics.midX, y: stage.height - lyrics.midY)
                }
                if let clip = render.trigger, let region = composition?.clip {
                    TriggerPreview(clip: clip).equatable()
                        .frame(width: region.width, height: region.height)
                        .clipped().position(x: region.midX, y: stage.height - region.midY)
                }
            }
            if render.showsStandby {
                if let image = model.standbyImage {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                } else {
                    Text("STANDBY").font(.caption).foregroundColor(.white)
                }
            }

        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .overlay {
            if render.trigger?.placement != .full && render.allowsTimecode && model.clockAppearance.visible {
                ClockPreview(text: model.clockLabel, appearance: model.clockAppearance)
            }
        }
        .overlay(alignment: .bottom) {
            if render.trigger?.placement != .full && render.showsCue && appearance.showsDirections && !render.cueText.isEmpty {
                Text(render.cueText).foregroundColor(.yellow).lineLimit(1).padding(.bottom, 8)
            }
        }
    }

    private var controls: some View {
        HStack {
            Button("Resincronizar (⌘R)") { model.resync() }
                .keyboardShortcut("r", modifiers: .command)
            Button(model.snapshot.render.fullBlack ? "Quitar Full Black (⌘B)" : "Full Black (⌘B)") {
                model.toggleBlack()
            }
            .keyboardShortcut("b", modifiers: .command)
            Text("← → cambian de frase").font(.caption).foregroundColor(.secondary)
        }
        // Invisible: they only carry the arrow key shortcuts.
        .background {
            Group {
                Button("") { model.previous() }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { model.next() }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { model.previous() }.keyboardShortcut(.upArrow, modifiers: [])
                Button("") { model.next() }.keyboardShortcut(.downArrow, modifiers: [])
                Button("") { model.next() }.keyboardShortcut(.space, modifiers: [])
                Button("") { model.showSongBoundary(closing: false) }.keyboardShortcut(.home, modifiers: [])
                Button("") { model.showSongBoundary(closing: true) }.keyboardShortcut(.end, modifiers: [])
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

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
        case .locked: return .green
        case .freewheel: return .yellow
        case .hold: return .red
        }
    }
}
