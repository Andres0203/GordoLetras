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
    var workspaceControls: AnyView?
    var openDisplayEditor: () -> Void = {}
    @Environment(\.colorScheme) private var scheme
    @State private var diagnosticsOpen = false
    private var palette: StudioPalette { StudioPalette(dark: scheme == .dark) }
    @State private var seek = 0.0
    @State private var editingSetlists = false
    @State private var clockOpen = false
    @State private var quickMessageOpen = false
    @AppStorage("displayEditorSelectedTab") private var displayEditorTab = 0
    @State private var consultedSong: UUID?
    @State private var songSearch = ""
    @State private var searchingSongs = false
    @State private var connectionsOpen = false
    @State private var editedTrigger: TriggerSlot?

    private struct TriggerSlot: Identifiable { let id: Int }
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(palette.divider.opacity(0.35)).frame(height: 1)
            WorkspaceSplit(axis: .vertical, key: "studio.live.timeline", flexible: "main",
                           panes: liveRows)
        }
        .frame(minWidth: 780, minHeight: 510)
        .background(StudioBackdrop(palette: palette))
        .background(StageKeyMonitor(keys: model.triggers.map(\.key), fire: fireFromKeyboard, step: stepFromKeyboard))
        .sheet(item: $editedTrigger) { slot in
            TriggerEditor(clip: model.triggers[slot.id]) { model.saveTrigger($0, at: slot.id) }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            workspaceControls
            status
            Spacer(minLength: 6)
            if model.outputStatus == .disconnected {
                Label("HDMI", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.bold)).foregroundStyle(palette.danger).fixedSize()
                    .help("La pantalla de salida está desconectada")
            }
            Button { connectionsOpen.toggle() } label: {
                Label("Conexiones", systemImage: "cable.connector")
            }
            .studioGlass(.floating)
            .help("Entrada LTC y pantalla HDMI")
            .popover(isPresented: $connectionsOpen) {
                Form {
                    inputSection
                    timingSection
                    outputSection
                }.formStyle(.grouped).frame(width: 420, height: 545).studioGlass(.menu)
            }
            Button { clockOpen.toggle() } label: {
                Label(model.clockLabel, systemImage: "clock").monospacedDigit()
            }
                .studioGlass(.floating)
                .accessibilityLabel("Reloj del show \(model.clockLabel)").help("Reloj del show")
                .popover(isPresented: $clockOpen) { clockControls.padding(16).frame(width: 475).studioGlass(.menu) }
            quickMessageButton
            Button { openWindow(id: "help") } label: { Image(systemName: "questionmark.circle") }
                .accessibilityLabel("Ayuda").help("Ayuda de GordoLetras")
            Button(action: openDisplayEditor) { Image(systemName: "display") }
                .accessibilityLabel("Editor de pantalla").help("Abrir Editor de pantalla")
            if showsInspector {
                Button { diagnosticsOpen.toggle() } label: { Image(systemName: "waveform.path.ecg") }
                    .accessibilityLabel("Diagnóstico").help("Mostrar diagnóstico y exportar el registro")
                    .popover(isPresented: $diagnosticsOpen) { diagnostics.padding().frame(width: 485).studioGlass(.menu) }
            }
        }
        .buttonStyle(StudioButtonStyle())
        .padding(.horizontal, 10).padding(.vertical, 6)
        .studioGlass(.toolbar)
    }

    private var quickMessageButton: some View {
        let clock = model.programClockAppearance
        return Button { quickMessageOpen.toggle() } label: {
            Image(systemName: clock.hasMessage ? "message.fill" : "message")
                .foregroundStyle(clock.hasMessage ? palette.locked : palette.text)
        }
        .accessibilityLabel(clock.hasMessage ? "Mensaje rápido activo" : "Mensaje rápido")
        .help("Mensaje rápido para la pantalla")
        .popover(isPresented: $quickMessageOpen, arrowEdge: .bottom) {
            QuickClockMessageView(current: clock.message?.text ?? "") { value in
                if let value { model.setQuickClockMessage(value) }
                quickMessageOpen = false
            }
        }
    }

    private var liveRows: [WorkspaceSplit.Pane] {
        var panes: [WorkspaceSplit.Pane] = [
            .init("main", minimum: 325, ideal: 450) { mainPanels }
        ]
        if showsTimeline {
            let song = library.songs.first(where: { $0.id == consultedSong }) ?? model.snapshot.song
            panes.append(.init("timeline", minimum: song == nil ? 92 : 134, ideal: 155) {
                if let song {
                    LiveTimeline(song: song, timecode: model.snapshot.render.timecode,
                                 canEdit: song.id == model.snapshot.song?.id,
                                 onStageTitle: model.snapshot.song?.title, apply: library.applyTimeline)
                        .frame(minHeight: 134, idealHeight: 155)
                } else {
                    Text("Song Timeline · Selecciona una canción")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: .infinity)
                }
            })
        }
        return panes
    }

    private var mainPanels: some View {
        WorkspaceSplit(axis: .horizontal, key: "studio.live.columns", flexible: "program", panes: liveColumns)
            .frame(minHeight: 325)
            .layoutPriority(1)
            .onChange(of: library.live) { if $0 { editingSetlists = false } }
            .sheet(isPresented: $editingSetlists) {
                SetlistEditor(setlists: library.setlists, songs: library.songs, save: library.saveSetlists)
            }
    }

    private var liveColumns: [WorkspaceSplit.Pane] {
        var panes: [WorkspaceSplit.Pane] = []
        if showsSongList {
            panes.append(.init("setlist", minimum: 158, ideal: 230, maximum: 370) {
                liveSetlist
                    .frame(minWidth: 158, idealWidth: 230, maxWidth: 370)
                    .studioGlass(.setlist)
            })
        }
        panes.append(.init("program", minimum: 320, ideal: 510) {
            VStack(spacing: 6) {
                if showsPreview {
                    GeometryReader { geometry in
                        let width = min(geometry.size.width, geometry.size.height * 16 / 9)
                        preview.frame(width: width, height: width * 9 / 16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .clipped()
                } else {
                    Spacer(minLength: 0)
                }
                if showsTriggers { triggerGrid.fixedSize(horizontal: false, vertical: true) }
                if !model.message.isEmpty {
                    Text(model.message).font(.caption).foregroundStyle(palette.warning)
                        .lineLimit(1).help(model.message)
                }
                controls
            }
            .padding(8)
            .frame(minWidth: 320, idealWidth: 510)
        })
        if showsLyrics {
            let snapshot = model.snapshot
            panes.append(.init("lyrics", minimum: 205, ideal: 290) {
                PhraseListView(phrases: snapshot.phrases, current: snapshot.render.phraseIndex,
                               song: snapshot.song, revision: snapshot.render.contentRevision, mode: snapshot.render.mode,
                               select: { model.select(phrase: $0, revision: snapshot.render.contentRevision) })
                    .equatable()
                    .padding(8)
                    .frame(minWidth: 205, idealWidth: 390)
                    .studioGlass(.lyrics)
            })
        }
        return panes
    }

    private var triggersBlocked: Bool {
        model.snapshot.render.fullBlack || model.snapshot.render.showsStandby
    }

    private func fireFromKeyboard(_ slot: Int) {
        if !triggersBlocked { model.fireTrigger(slot) }
    }

    private func stepFromKeyboard(_ key: StageKeyMonitor.Step) {
        switch key {
        case .previous: model.previous()
        case .next: model.next()
        case .opening: model.showSongBoundary(closing: false)
        case .closing: model.showSongBoundary(closing: true)
        }
    }

    private var triggerGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 64), spacing: 4), count: 4), spacing: 4) {
            ForEach(model.triggers.indices, id: \.self) { index in
                let clip = model.triggers[index]
                let active = model.snapshot.render.triggerSlot == index
                Button { model.fireTrigger(index) } label: {
                    TriggerTile(number: index + 1, clip: clip, active: active)
                }
                .buttonStyle(StudioClipButtonStyle())
                .help(clip.hasContent
                    ? "\(active ? "Retirar" : "Lanzar") \(clip.name.isEmpty ? "disparador \(index + 1)" : clip.name)"
                        + (clip.key.map { " (\($0.uppercased()))" } ?? "")
                    : "Configura este disparador desde el botón …")
                .accessibilityAddTraits(active ? [.isSelected] : [])
                .disabled(!clip.hasContent || triggersBlocked)
                .overlay(alignment: .topTrailing) {
                    Button { editedTrigger = TriggerSlot(id: index) } label: {
                        Image(systemName: "ellipsis").font(.caption2.weight(.bold))
                            .foregroundStyle(.white).frame(width: 22, height: 13)
                            .background(Color.black.opacity(0.65), in: Capsule())
                            .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1) }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).padding(3)
                    .help("Editar disparador \(index + 1)")
                    .accessibilityLabel("Editar disparador \(index + 1)")
                }
            }
        }
    }

    private var liveSetlist: some View {
        let members = library.selectedSetlist == nil ? library.songs : library.setlistSongs
        let positions = Dictionary(members.enumerated().map { ($0.element.id, $0.offset + 1) }, uniquingKeysWith: { first, _ in first })
        let visible = members.filter { songSearch.isEmpty || $0.title.localizedStandardContains(songSearch) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Setlist").font(.headline)
                Spacer()
                Button { openWindow(id: "library") } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Abrir el editor de canciones").help("Abrir el editor de canciones")
                Button {
                    searchingSongs.toggle()
                    if !searchingSongs { songSearch = "" }
                } label: { Image(systemName: "magnifyingglass") }.accessibilityLabel("Buscar canciones").help("Buscar canciones")
                Menu {
                    Button("Todas las canciones") { library.selectSetlist(nil) }
                    ForEach(library.setlists) { list in Button(list.title) { library.selectSetlist(list.id) } }
                    Divider()
                    Button("Editar listas guardadas…") { editingSetlists = true }.disabled(library.live)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Opciones del Setlist").help("Opciones del Setlist").menuStyle(.borderlessButton).fixedSize()
            }.buttonStyle(StudioButtonStyle()).padding(3).studioGlass(.floating)
            if searchingSongs { TextField("Buscar canciones", text: $songSearch) }
            List(selection: $consultedSong) {
                ForEach(visible) { song in
                    SetlistSongRow(song: song, isActive: model.snapshot.song?.id == song.id,
                                   version: library.songVersions[song.id],
                                   number: positions[song.id], isSelected: consultedSong == song.id)
                    .listRowSeparator(.hidden)
                    .tag(song.id)
                }
            }.listStyle(.plain).scrollContentBackground(.hidden)
            .contextMenu(forSelectionType: UUID.self) { ids in
                Button("Activar canción") { if let id = ids.first { activate(id) } }
            } primaryAction: { ids in if let id = ids.first { activate(id) } }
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
        return HStack(spacing: 7) {
            Text("LTC").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(render.timecode).font(.system(.callout, design: .monospaced)).fixedSize()
            Label(render.syncState == .waiting ? "NO LTC" : render.syncState.rawValue.uppercased(), systemImage: "circle.fill")
                .font(.caption2.weight(.bold)).foregroundStyle(color(render.syncState))
            Rectangle().fill(palette.divider).frame(width: 1, height: 16)
            Text("Modo").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(render.mode.rawValue).font(.caption.weight(.semibold))
                .foregroundStyle(render.mode == .manual ? palette.warning : palette.text)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(palette.control, in: RoundedRectangle(cornerRadius: 4))
        }.fixedSize()
    }

    private var clockControls: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Reloj del show").font(.headline)
            Text(model.clockLabel).font(.system(.title, design: .monospaced)).monospacedDigit()
            Toggle("Mostrar en HDMI", isOn: Binding(
                get: { model.clockAppearance.visible }, set: { _ in model.toggleClockOnOutput() }
            ))
            Picker("Modo", selection: $model.clockMode) {
                ForEach(ShowClock.Mode.allCases) { Text($0.rawValue).tag($0) }
            }.onChange(of: model.clockMode) { _ in model.resetClock() }
            if model.clockMode == .remain {
                HStack(alignment: .top, spacing: 10) {
                    clockField("Horas", value: $model.clockHours)
                    clockField("Minutos", value: $model.clockMinutes)
                    clockField("Segundos", value: $model.clockSeconds)
                }
            }
            Picker("Formato", selection: Binding(
                get: { model.clockAppearance.format ?? .hoursMinutesSeconds }, set: model.setClockFormat
            )) {
                ForEach(ShowClock.Format.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            HStack(spacing: 8) {
                Button(model.clockRunning ? "Pausar" : "Iniciar") { model.toggleClock() }
                    .buttonStyle(StudioButtonStyle(selected: true))
                if model.clockMode == .elapsed {
                    Button("Poner en cero") { model.resetClock() }.help("Reiniciar Elapsed")
                }
                Spacer()
                Button("Formato y mensaje…") {
                    clockOpen = false
                    displayEditorTab = 2
                    openDisplayEditor()
                }
                    .help("Editor de pantalla → Reloj")
            }
        }
        .onChange(of: model.clockHours) { _ in model.adjustRemainingClock() }
        .onChange(of: model.clockMinutes) { _ in model.adjustRemainingClock() }
        .onChange(of: model.clockSeconds) { _ in model.adjustRemainingClock() }
    }

    private func clockField(_ title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: Binding(
                get: { String(value.wrappedValue) },
                set: { input in
                    if let amount = Int(input), (0...(title == "Horas" ? 99 : 59)).contains(amount) {
                        value.wrappedValue = amount
                    }
                }
            ))
                .labelsHidden().font(.body.monospacedDigit()).frame(width: 92)
        }
    }

    private var preview: some View {
        let state = model.presentedState ?? model.snapshot.render
        return ProgramPreview(state: state, appearance: model.appearance(for: state.songID),
                              clockAppearance: model.programClockAppearance,
                              clockText: model.clockAppearance.visible ? model.clockLabel : "",
                              standbyImage: model.standbyImage, showTimecode: model.showOutputTimecode)
            .aspectRatio(16 / 9, contentMode: .fit)
    }

    private var controls: some View {
        let render = model.snapshot.render
        let sync = Group {
            outputButton("Resincronizar", icon: "arrow.clockwise", help: "Resincronizar con LTC (⌘R)") { model.resync() }
                .keyboardShortcut("r", modifiers: .command)
            outputButton("Letras", icon: "textformat", help: "Restaurar letras") { model.showLyrics() }
            outputButton("Standby", icon: "photo", help: "Mostrar imagen de espera",
                         active: render.showsStandby) { model.toggleStageMode(.standby) }
        }
        let standbyImage = Button { model.chooseStandbyImage() } label: { Image(systemName: "photo.badge.plus") }
                .buttonStyle(StudioButtonStyle())
                .accessibilityLabel("Elegir imagen de Standby")
                .help(model.standbyImage == nil ? "Elegir imagen de Standby…" : "Cambiar imagen de Standby…")
        let clock = Group {
            outputButton("Reloj en salida", icon: "clock", help: "Mostrar u ocultar el reloj en la pantalla de salida",
                         active: model.clockAppearance.visible) { model.toggleClockOnOutput() }
            Button { model.toggleClock() } label: { Image(systemName: model.clockRunning ? "pause.fill" : "play.fill") }
                .buttonStyle(StudioButtonStyle())
                .accessibilityLabel(model.clockRunning ? "Pausar reloj" : "Iniciar reloj")
                .help(model.clockRunning ? "Pausar reloj" : "Iniciar reloj")
        }
        let blanking = Group {
            outputButton("Blank Lyrics Only", icon: "textformat.abc", help: "Ocultar solo las letras",
                         active: render.stageMode == .blankLyrics && !render.fullBlack) { model.toggleStageMode(.blankLyrics) }
            outputButton("Full Black", icon: "rectangle.fill", help: "Ocultar toda la salida (⌘B)",
                         active: render.fullBlack, destructive: true) { model.toggleBlack() }
                .keyboardShortcut("b", modifiers: .command)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) { sync; standbyImage; blanking; clock }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) { sync; standbyImage }.fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 5) { blanking; clock }.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) { sync }.fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 5) { blanking }.fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 5) { clock; standbyImage }.fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .studioGlass(.floating)
        // Invisible: it only carries the export shortcut.
        .background {
            Button("") { model.exportDiagnostics() }.keyboardShortcut("e", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private func outputButton(_ title: String, icon: String, help: String, active: Bool = false,
                              destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon).fixedSize() }
            .buttonStyle(StudioButtonStyle(selected: active, destructive: destructive)).help("\(title) · \(help)")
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
                Button("Mostrar audio de fallos…") { model.showCaptures() }
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func color(_ state: SyncState) -> Color {
        switch state {
        case .waiting: return .secondary
        case .locked: return palette.locked
        case .freewheel: return palette.warning
        case .hold: return palette.danger
        }
    }
}

private struct QuickClockMessageView: View {
    @State private var draft: String
    @FocusState private var focused: Bool
    let finish: (String?) -> Void

    init(current: String, finish: @escaping (String?) -> Void) {
        _draft = State(initialValue: current)
        self.finish = finish
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mensaje rápido").font(.headline)
            TextField("Mensaje para la pantalla", text: $draft)
                .focused($focused)
                .onSubmit { finish(draft) }
            HStack {
                Button("Limpiar") { finish("") }
                    .help("Retirar el mensaje de pantalla")
                Spacer()
                Button("Cancelar") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Enviar a pantalla") { finish(draft) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 350)
        .studioGlass(.menu)
        .onAppear { focused = true }
    }
}

/// A clip slot in the style of a media server: thumbnail over number and name.
private struct TriggerTile: View {
    let number: Int
    let clip: StageTrigger
    let active: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = StudioPalette(dark: scheme == .dark)
        let activeColor = StudioPalette.rgb(0x48b981)
        let padColor = clip.padRGB.map(StudioPalette.rgb)
        VStack(spacing: 0) {
            ZStack {
                // Stage content is shown on black, as on the output.
                (clip.hasContent ? Color.black : palette.canvas)
                if let image = clip.image {
                    CueImagePreview(data: image, dimmed: false).equatable()
                } else if clip.hasContent {
                    Text(clip.text).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                        .lineLimit(1).padding(.horizontal, 3).padding(.top, 10)
                } else {
                    Text("Vacío").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(height: 32).clipped()
            HStack(spacing: 4) {
                Text("\(number)").font(.caption2.monospacedDigit().weight(.bold))
                Text(clip.name.isEmpty ? "Clip" : clip.name).font(.caption2.weight(.medium)).lineLimit(1)
                Spacer(minLength: 0)
                if active { Image(systemName: "play.fill").font(.caption2) }
                if let key = clip.key {
                    Text(key.uppercased()).font(.caption2.monospaced().weight(.bold))
                        .padding(.horizontal, 3)
                        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1) }
                }
            }
            .padding(.horizontal, 5).frame(height: 20)
            .foregroundStyle(active ? Color.black : palette.text)
            .background(LinearGradient(colors: active
                ? [activeColor.opacity(0.82), activeColor]
                : [padColor?.opacity(0.42) ?? palette.glassTint.opacity(0.26), palette.control],
                startPoint: .top, endPoint: .bottom))
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(active ? activeColor : padColor ?? palette.divider, lineWidth: active ? 2 : 1)
            if active {
                RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.65), lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
        .opacity(enabled ? 1 : 0.5)
    }
}

/// Stage keys: lyric stepping and the clips chosen by the operator, never while typing.
/// A monitor rather than button shortcuts, which take Space and the arrows from text fields.
private struct StageKeyMonitor: NSViewRepresentable {
    enum Step {
        case previous, next, opening, closing

        init?(keyCode: UInt16) {
            switch keyCode {
            case 123, 126: self = .previous
            case 49, 124, 125: self = .next
            case 115: self = .opening
            case 119: self = .closing
            default: return nil
            }
        }
    }

    let keys: [String?]
    let fire: (Int) -> Void
    let step: (Step) -> Void

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {
        view.keys = keys
        view.fire = fire
        view.step = step
    }

    final class Probe: NSView {
        var keys: [String?] = []
        var fire: (Int) -> Void = { _ in }
        var step: (Step) -> Void = { _ in }
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let self, let window = self.window, event.window === window,
                          window.attachedSheet == nil, !(window.firstResponder is NSTextView),
                          event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
                    else { return false }
                    if let step = Step(keyCode: event.keyCode) {
                        self.step(step)
                        return true
                    }
                    guard !event.isARepeat, let typed = event.charactersIgnoringModifiers?.lowercased(),
                          let slot = self.keys.firstIndex(of: typed) else { return false }
                    self.fire(slot)
                    return true
                }
                return handled ? nil : event
            }
        }

        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
