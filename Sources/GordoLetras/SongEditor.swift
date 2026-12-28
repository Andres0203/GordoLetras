import SwiftUI
import GordoCore

extension LineStyle {
    var color: Color {
        Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }
}

struct SongEditor: View {
    @ObservedObject var model: LibraryModel
    var showsTimeline = true
    var showsPreview = true
    var showsInspector = true
    var workspaceKey = "edit"
    var setlist: AnyView?
    var songHeader: AnyView?
    var triggerControls: AnyView?
    var footer: AnyView?
    var emptyEditor: AnyView?
    @Environment(\.colorScheme) private var scheme
    private var palette: StudioPalette { StudioPalette(dark: scheme == .dark) }
    @GestureState private var drag: (index: Int, dx: CGFloat)?
    @State private var selected = Set<Int>()
    @State private var cursor = 0
    @State private var followFrame = 0
    @State private var zoom = 2.0
    @State private var cut = 1
    @State private var anchor: TimeInterval?
    @State private var target = ""
    @State private var paste = ""
    @State private var importing = false
    @State private var editingCues = false
    @State private var selectedCue: UUID?
    @State private var editingTiming = false
    @State private var formatCommand: LyricFormatCommand?
    @State private var formatSize = 28
    @State private var formatColor = Color.white
    @State private var capture = false
    @State private var externalCapture = false
    @State private var editingGap = false
    @State private var gapEnd = ""

    private var song: Song {
        let draft = model.draft
        return Song(id: model.selection ?? UUID(), title: draft.title, rate: draft.rate,
                    start: SongText.timecode(draft.start.trimmingCharacters(in: .whitespaces), rate: draft.rate), lines: draft.lines.filter(\.isTimed), cues: draft.cues, timing: draft.timing)
    }
    private var fps: Int { model.draft.rate.rawValue }
    private var end: Int {
        let last = max(song.lines.indices.last.map(song.frame) ?? 0, model.draft.cues.last?.endFrame ?? 0)
        return min(43200 * fps - 1, last + fps * 10)
    }
    private var active: Int? {
        let value = song
        var lower = 0
        var upper = value.lines.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if value.frame(middle) <= cursor { lower = middle + 1 }
            else { upper = middle }
        }
        return lower > 0 ? lower - 1 : nil
    }
    private var first: Int? { selected.filter(song.lines.indices.contains).min() }

    var body: some View {
        WorkspaceSplit(axis: .vertical, key: "studio.\(workspaceKey).timeline", flexible: "editor",
                       panes: editorRows)
        .controlSize(.small)
        .focusedSceneValue(\.songUndo, SongUndoActions(canUndo: model.canUndo, canRedo: model.canRedo, perform: history))
        .onChange(of: model.live) { if $0 { anchor = nil; importing = false; editingCues = false } }
        .sheet(isPresented: $editingTiming) {
            SongTimingEditor(song: song) { updated in
                var draft = model.draft
                draft.replaceTimedLines(with: updated.lines)
                draft.cues = updated.cues
                draft.timing = updated.timing
                model.draft = draft
            }
        }
        .sheet(isPresented: $editingCues) {
            CueEditor(song: song, cursor: cursor, selected: selectedCue) { cues in
                model.draft.cues = cues
            }
        }
        .onChange(of: model.revision) { _ in
            selected = []
            cursor = 0
            followFrame = 0
            target = ""
            cut = 1
            anchor = nil
            capture = false
            editingCues = false
            selectedCue = nil
            editingTiming = false
            editingGap = false
            importing = false
            formatCommand = nil
        }
        .onChange(of: model.draft.rate) { _ in anchor = nil; seek(cursor) }
        .onChange(of: model.draft.start) { _ in anchor = nil; seek(cursor) }
        .onDisappear { anchor = nil }
        .task(id: anchor) {
            guard let anchor else { return }
            while !Task.isCancelled, !model.live {
                do { try await Task.sleep(nanoseconds: 33_333_333) }
                catch { return }
                guard !Task.isCancelled, self.anchor == anchor, !model.live else { return }
                let now = ProcessInfo.processInfo.systemUptime
                seek(min(end, Int((now - anchor) * Double(fps))))
                if cursor >= end {
                    self.anchor = nil
                    return
                }
            }
        }
        .sheet(isPresented: $importing) {
            VStack {
                Text("Pegar HH:MM:SS:FF y texto · sustituye todas las frases sin formato")
                TextEditor(text: $paste).frame(width: 500, height: 300)
                HStack {
                    Button("Cancelar") { importing = false }
                    Button("Sustituir") {
                        do {
                            let parsed = try SongText.parse(paste, into: song)
                            commit(parsed, [])
                            importing = false
                        } catch let failure as SongText.Failure {
                            model.errors = failure.problems.map { "Línea \($0.line) · \($0.reason)" }
                            importing = false
                        } catch { model.errors = [error.localizedDescription] }
                    }
                }
            }.padding()
        }
    }

    private var timelineIsValid: Bool {
        (model.draft.start.trimmingCharacters(in: .whitespaces).isEmpty || song.startTimecode != nil)
            && song.problems().allSatisfy {
                if case .invalidText = $0 { return true }
                if case .emptyTitle = $0 { return true }
                return false
            }
    }

    private var editorRows: [WorkspaceSplit.Pane] {
        var panes: [WorkspaceSplit.Pane] = [
            .init("editor", minimum: 285, ideal: 460) {
                WorkspaceSplit(axis: .horizontal, key: "studio.\(workspaceKey).columns", flexible: "lyrics",
                               panes: editorColumns)
                    .frame(minHeight: 285)
                    .layoutPriority(1)
            }
        ]
        if showsTimeline {
            panes.append(.init("timeline", minimum: 180, ideal: 195) {
                VStack(alignment: .leading, spacing: 4) {
                    if model.selection == nil {
                        Text("Selecciona una canción para consultar su timeline.")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        transport
                        if timelineIsValid {
                            timeline
                            actions
                        } else {
                            Text("Revisa el TC inicial y el orden de frases para ver el timeline.")
                                .font(.caption).foregroundStyle(palette.warning)
                        }
                    }
                }
                .padding(7).background(palette.panel)
                .frame(minHeight: 180, idealHeight: 195)
            })
        }
        return panes
    }

    private var editorColumns: [WorkspaceSplit.Pane] {
        var panes: [WorkspaceSplit.Pane] = []
        if let setlist {
            panes.append(.init("setlist", minimum: 158, ideal: 215, maximum: 350) { setlist })
        }
        panes.append(.init("lyrics", minimum: 290, ideal: 650) {
            VStack(alignment: .leading, spacing: 6) {
                if model.selection == nil {
                    emptyEditor
                } else {
                    songHeader
                    if !showsInspector { triggerControls }
                    lyrics.id(model.revision)
                    footer
                }
            }
            .padding(8)
            .frame(minWidth: 290, idealWidth: 650, maxWidth: .infinity, maxHeight: .infinity)
            .studioGlass()
        })
        if showsInspector || showsPreview {
            panes.append(.init("inspector", minimum: 176, ideal: 223, maximum: 335) { inspector })
        }
        return panes
    }

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(showsInspector ? "Inspector" : "Preview").font(.headline)
                if model.selection != nil && showsPreview { preview }
                if showsInspector { triggerControls }
                if model.selection != nil && showsInspector {
                    Button("TC y rango…") { anchor = nil; editingTiming = true }
                        .help("TC y rango · identificación, fin de letras y desfase de eventos")
                    Button("Indicaciones e imágenes…") { anchor = nil; selectedCue = nil; editingCues = true }
                    if timelineIsValid, let i = first {
                        Text(song.lines[i].time.description).font(.callout.monospacedDigit())
                        formatting(i)
                    } else {
                        Text("Selecciona una frase en el timeline.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
        }
        .buttonStyle(StudioButtonStyle())
        .frame(minWidth: 176, idealWidth: 223, maxWidth: 335)
        .studioGlass()
    }

    private var transport: some View {
        HStack {
            Button("Inicio") { anchor = nil; seek(0) }
            Button(anchor == nil ? "Simular" : "Pausa") {
                        if anchor == nil {
                    if cursor >= end { seek(0) }
                    anchor = ProcessInfo.processInfo.systemUptime - Double(cursor) / Double(fps)
                } else { anchor = nil }
            }
            Text("\(song.absolute(cursor).description)  +\(cursor) f").monospacedDigit()
            // A native stepped slider can lay out one tick for every frame.
            Slider(value: Binding(get: { Double(cursor) }, set: {
                anchor = nil
                seek(Int($0.rounded()))
            }), in: 0...Double(end)) { Text("Cabezal") }
            Slider(value: $zoom, in: 0.2...10) { Text("Zoom") }.frame(width: 140)
        }
    }

    private var preview: some View {
        let line = active.map { song.lines[$0] }
        let style = line?.style ?? LineStyle()
        let cue = song.cue(atFrame: cursor)
        return StagePreview(text: style.uppercase ? (line?.text ?? "").uppercased() : line?.text ?? "",
                            style: style, cueImage: cue?.image, cueText: cue?.text ?? "", runs: line?.localFormat)
            .equatable()
            .frame(maxWidth: 250).aspectRatio(16 / 9, contentMode: .fit)
            .overlay(alignment: .bottom) {
                if let cue, !cue.text.isEmpty {
                    Text(cue.text)
                        .font(cue.appearance?.font.map { .custom($0, size: CGFloat((cue.appearance?.size ?? 3) * 3)) }
                              ?? .system(size: CGFloat((cue.appearance?.size ?? 3) * 3)))
                        .foregroundStyle(StudioPalette.rgb(cue.appearance?.rgb ?? 0xffff00))
                        .lineLimit(1).padding(.bottom, 8)
                }
            }
    }

    private var timeline: some View {
        let duration = end + 1
        let step = fps * max(1, Int(ceil(86 / (zoom * Double(fps)))))
        let count = (duration - 1) / step + 1
        return GeometryReader { geometry in
          let lyricHeight = StudioTimelineMetrics.lyric(in: geometry.size.height)
          let ticks = max(count, Int(ceil(Double(geometry.size.width) / (Double(step) * zoom))))
          HStack(alignment: .top, spacing: 0) {
            StudioTimelineLabels(lyricHeight: lyricHeight)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    ZStack(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 3) {
                            StudioTimelineRuler(count: ticks, width: Double(step) * zoom) {
                                song.absolute($0 * step).description
                            }
                            .gesture(DragGesture(minimumDistance: 0).onChanged {
                                anchor = nil
                                seek(Int(($0.location.x / zoom).rounded()), follow: false)
                            })
                            LazyHStack(spacing: 0) {
                                Color.clear.frame(width: Double(song.lines.isEmpty ? 0 : song.frame(0)) * zoom)
                                ForEach(song.lines.indices, id: \.self) { i in block(i, height: lyricHeight) }
                            }.frame(height: lyricHeight)
                            TimelineCueTrack(cues: song.cues, images: false, zoom: zoom, edit: editCue, move: moveCue, remove: removeCue).frame(height: 20)
                            TimelineCueTrack(cues: song.cues, images: true, zoom: zoom, edit: editCue, move: moveCue, remove: removeCue).frame(height: 20)
                        }
                        StudioPalette.playhead.frame(width: 2, height: StudioTimelineMetrics.fixed + lyricHeight).offset(x: Double(cursor) * zoom)
                            .allowsHitTesting(false)
                    }
                }
                .onChange(of: followFrame / step) { reader.scrollTo($0, anchor: .center) }
            }
          }
        }
        .frame(minHeight: StudioTimelineMetrics.minimum + 12)
        .background(palette.canvas)
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.divider.opacity(0.8), lineWidth: 1) }
        .clipped()
    }

    private func editCue(_ id: UUID) {
        anchor = nil
        selectedCue = id
        editingCues = true
    }

    private func removeCue(_ id: UUID, _ image: Bool) {
        var updated = song
        if updated.removeCueContent(id, image: image) { model.draft.cues = updated.cues }
    }

    private func moveCue(_ id: UUID, _ frames: Int) {
        var updated = song
        guard updated.moveCue(id, by: frames) else {
            model.message = "La indicación quedaría fuera de rango o se solaparía con otra."
            return
        }
        model.draft.cues = updated.cues
    }

    private func block(_ i: Int, height: CGFloat) -> some View {
        let line = song.lines[i]
        let stop = i + 1 < song.lines.count ? song.frame(i + 1) : end
        let width = max(1, Double(stop - song.frame(i)) * zoom)
        let offset = drag.map { movement in
            movement.index == i || (selected.contains(movement.index) && selected.contains(i)) ? movement.dx : 0
        } ?? 0
        return Text(line.isBlank ? "Blank" : line.text)
            .lineLimit(1).padding(.horizontal, 3)
            .frame(width: width, height: height - 1, alignment: .leading).clipped()
            .background(palette.track(line.isBlank ? palette.control : StudioPalette.lyrics))
            .foregroundColor(palette.text)
            .overlay { RoundedRectangle(cornerRadius: 3)
                .strokeBorder(selected.contains(i) ? StudioPalette.playhead : palette.divider, lineWidth: 1) }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .offset(x: offset)
            .zIndex(offset == 0 ? 0 : 1)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($drag) { event, state, _ in state = (i, event.translation.width) }
                .onEnded { event in
                        let dx = event.translation.width
                if abs(dx) < 3 { pick(i, additive: NSEvent.modifierFlags.contains(.command)) }
                else {
                    let group: Set<Int> = selected.contains(i) ? selected : [i]
                    move(group, Int((dx / zoom).rounded()))
                }
            })
    }

    private var actions: some View {
        HStack {
            Button("Deshacer") { history(false) }.disabled(!model.canUndo)
            Button("Rehacer") { history(true) }.disabled(!model.canRedo)
            Button("+ Frase") { insert("Frase") }
            if !showsInspector {
                Menu("Eventos") {
                    Button("TC y rango…") { anchor = nil; editingTiming = true }
                        .help("TC y rango · identificación, fin de letras y desfase de eventos")
                    Button("Indicaciones e imágenes…") { anchor = nil; selectedCue = nil; editingCues = true }
                }.fixedSize()
            }
            Button("+ Blank") { insert("") }
            Button("Eliminar") {
                var value = song
                for i in selected.sorted(by: >) where value.lines.indices.contains(i) { value.lines.remove(at: i) }
                commit(value, [])
            }.disabled(first == nil)
            Button("Pegar TC…") { paste = SongText.format(song.lines); importing = true }
                .disabled(song.lines.contains { $0.style != LineStyle() || $0.localFormat != nil })
            Spacer()
            Text("\(selected.count) seleccionadas")
        }
    }

    private func formatting(_ i: Int) -> some View {
        let style = song.lines[i].style
        return VStack(alignment: .leading) {
            HStack {
                Button("−1 f") { move(selected, -1) }
                Button("+1 f") { move(selected, 1) }
                Spacer()
            }
            HStack {
                TextField("Frame relativo", text: $target).frame(maxWidth: 100)
                Button("Mover a frame") {
                    guard let n = Int(target), (0..<fps * 43200).contains(n) else { fail(); return }
                    move(selected, n - song.frame(i))
                }
            }
            HStack {
                Button("Unir siguiente") {
                    var value = song
                    if value.join(i) { commit(value, [i]) }
                    else { fail("Se necesitan dos frases seguidas con el mismo estilo.") }
                }
                Button("Vacío…") {
                    gapEnd = song.lines[i].gapEnd?.description ?? ""
                    editingGap = true
                }
                .popover(isPresented: $editingGap) {
                    VStack(alignment: .leading) {
                        Toggle("Omitir vacío automático", isOn: Binding(
                            get: { song.lines.indices.contains(i) && song.lines[i].disablesAutomaticGap == true },
                            set: {
                                var updated = song
                                guard updated.lines.indices.contains(i) else { return }
                                updated.lines[i].disablesAutomaticGap = $0 ? true : nil
                                model.draft.replaceTimedLines(with: updated.lines)
                            }
                        ))
                        TextField("Ocultar en HH:MM:SS:FF", text: $gapEnd)
                        Button("Aplicar al borrador") {
                            var updated = song
                            guard updated.lines.indices.contains(i) else { return }
                            if let time = Timecode(gapEnd, rate: updated.rate) {
                                updated.lines[i].gapEnd = time
                            } else if gapEnd.isEmpty {
                                updated.lines[i].gapEnd = nil
                            } else { fail("TC de desaparición no válido."); return }
                            guard updated.problems().isEmpty else { fail("El TC debe quedar después de la frase."); return }
                            commit(updated, [i])
                            editingGap = false
                        }
                    }.padding().frame(width: 270)
                }
            }
            HStack {
                Stepper("Carácter \(cut)", value: $cut, in: 1...max(1, cutText(i).count - 1))
                Button("Dividir") {
                    var value = song
                    let stop = i + 1 < value.lines.count ? value.frame(i + 1) : end
                    let middle = (value.frame(i) + stop) / 2
                    if value.split(i, at: cut, frame: middle) { commit(value, [i + 1]) } else { fail() }
                }
            }
            if cutText(i).count > 1 {
                let text = cutText(i)
                Text("Corte: " + (String(text.prefix(cut)) + "  ✂︎  " + String(text.dropFirst(cut)))
                    .replacingOccurrences(of: "\n", with: " / "))
                    .foregroundColor(.secondary).lineLimit(2)
            }
            HStack {
                Toggle("Negrita", isOn: field(\.bold, style))
                Toggle("Cursiva", isOn: field(\.italic, style))
            }
            HStack {
                Toggle("Mayúsculas", isOn: field(\.uppercase, style))
                Stepper("\(style.size) pt", value: field(\.size, style), in: 8...200)
            }
            HStack {
                ColorPicker("Color", selection: Binding(get: { style.color }, set: { color in
                    guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                    let rgb = Int(c.redComponent * 255) * 65536 + Int(c.greenComponent * 255) * 256 + Int(c.blueComponent * 255)
                    field(\.rgb, style).wrappedValue = rgb
                }), supportsOpacity: false)
            }
        }
    }

    /// The text "Dividir" will cut, as it will be once trimmed.
    private func cutText(_ i: Int) -> String {
        let lines = song.normalized().lines
        return lines.indices.contains(i) ? lines[i].text : ""
    }

    private func field<T>(_ key: WritableKeyPath<LineStyle, T>, _ style: LineStyle) -> Binding<T> {
        Binding(get: { style[keyPath: key] }, set: { newValue in
            var value = song
            for i in selected where value.lines.indices.contains(i) {
                value.lines[i].style[keyPath: key] = newValue
            }
            commit(value, selected)
        })
    }

    private var lyrics: some View {
        VStack(spacing: 4) {
            VStack(spacing: 3) {
                formatBar
                captureBar
            }.padding(4).studioGlass(.floating)
            HStack(spacing: 0) {
                Text("TC absoluto").padding(.leading, 8)
                    .frame(width: RichLyricsEditor.rulerWidth, alignment: .leading)
                Text("Letra").padding(.leading, 17)
                Spacer(minLength: 0)
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.vertical, 3).background(palette.control)
            RichLyricsEditor(lines: $model.draft.lines, command: formatCommand, captureEnabled: capture,
                             undo: undoFromTextEditor) {
                if externalCapture { return model.captureTimecode(song.rate) }
                guard song.startTimecode != nil || !song.lines.isEmpty else {
                    model.message = "Asigna el TC de inicio o selecciona LTC para sincronizar."
                    return nil
                }
                let frame = anchor.map {
                    max(0, min(end, Int((ProcessInfo.processInfo.systemUptime - $0) * Double(fps))))
                } ?? cursor
                return song.absolute(frame)
            }
            .frame(minHeight: 100)
            .overlay { Rectangle().strokeBorder(palette.divider, lineWidth: 1).allowsHitTesting(false) }
        }
    }

    /// One row when it fits, two when the column is narrow; nothing is clipped.
    private var formatBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                characterControls
                paragraphControls
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 4) {
                characterControls
                paragraphControls
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var characterControls: some View {
        HStack(spacing: 4) {
            formatButton("Negrita", icon: "bold", .bold)
            formatButton("Cursiva", icon: "italic", .italic)
            formatButton("Subrayado", icon: "underline", .underline)
            Menu("Fuente") {
                ForEach(DisplayFont.textFamilies, id: \.self) { family in
                    Button(family) { format(.family(family)) }
                }
            }.fixedSize()
            Stepper("\(formatSize) pt", value: $formatSize, in: 8...200)
                .monospacedDigit().fixedSize()
                .onChange(of: formatSize) { format(.size($0)) }
            ColorPicker("Color del texto", selection: $formatColor, supportsOpacity: false)
                .labelsHidden().help("Color del texto")
                .onChange(of: formatColor) { value in
                    guard let color = NSColor(value).usingColorSpace(.sRGB) else { return }
                    format(.color(Int(color.redComponent * 255) << 16
                                  | Int(color.greenComponent * 255) << 8 | Int(color.blueComponent * 255)))
                }
        }.fixedSize()
    }

    private var paragraphControls: some View {
        HStack(spacing: 4) {
            formatButton("Alinear a la izquierda", icon: "text.alignleft", .alignment(0))
            formatButton("Centrar", icon: "text.aligncenter", .alignment(1))
            formatButton("Alinear a la derecha", icon: "text.alignright", .alignment(2))
            Button("Heredar formato") { format(.clear) }
                .buttonStyle(StudioButtonStyle()).help("Restablecer el formato del perfil")
        }.fixedSize()
    }

    private func formatButton(_ title: String, icon: String, _ operation: LyricFormatting) -> some View {
        Button { format(operation) } label: { Image(systemName: icon).frame(width: 14, height: 14) }
            .buttonStyle(StudioButtonStyle()).accessibilityLabel(title).help(title)
    }

    private var captureBar: some View {
        HStack(spacing: 6) {
            Toggle("Capturar TC", isOn: $capture)
                .toggleStyle(.checkbox).help("Con la captura activa, Espacio marca el TC de la frase")
            if capture {
                Picker("Fuente TC", selection: $externalCapture) {
                    Text("Interna").tag(false)
                    Text("LTC").tag(true)
                }.labelsHidden().fixedSize().help("Espacio marca el TC de la frase")
            }
            Spacer(minLength: 0)
            Button { anchor = nil; editingTiming = true } label: {
                Label("Compensar TC…", systemImage: "arrow.left.arrow.right")
            }
            .buttonStyle(StudioButtonStyle()).fixedSize()
            .help("TC y rango · identificación, fin de letras y desfase de eventos")
        }
    }

    private func format(_ operation: LyricFormatting) {
        formatCommand = LyricFormatCommand(operation: operation)
    }

    private func pick(_ i: Int, additive: Bool) {
        guard song.lines.indices.contains(i) else { return }
        anchor = nil
        if additive { selected.formSymmetricDifference([i]) } else { selected = [i] }
        cursor = song.frame(selected.contains(i) ? i : first ?? i)
        followFrame = cursor
        target = first.map { String(song.frame($0)) } ?? ""
        cut = max(1, song.lines[i].text.count / 2)
    }

    private func seek(_ frame: Int, follow: Bool = true) {
        let position = min(end, max(0, frame))
        if cursor != position { cursor = position }
        if follow, followFrame != position { followFrame = position }
        let selection = active.map { Set([$0]) } ?? []
        if selected != selection { selected = selection }
        let selectedFrame = first.map { String(song.frame($0)) } ?? ""
        if target != selectedFrame { target = selectedFrame }
    }

    private func undoFromTextEditor(_ redo: Bool) -> Bool {
        guard redo ? model.canRedo : model.canUndo else { return false }
        history(redo)
        return true
    }

    private func history(_ redo: Bool) {
        anchor = nil
        model.restore(redo: redo)
        seek(cursor)
    }

    private func move(_ group: Set<Int>, _ delta: Int) {
        var value = song
        if value.move(group, by: delta) { commit(value, group) } else { fail() }
    }

    private func insert(_ text: String) {
        var value = song
        if value.startTimecode == nil && value.lines.isEmpty {
            guard !text.isEmpty else {
                fail("Asigna el TC de inicio antes de insertar un Blank.")
                return
            }
            var pending = SongLine(time: Timecode(), text: text)
            pending.pendingTiming = true
            model.draft.lines.append(pending)
            return
        }
        if let position = value.insert(text, atFrame: cursor) { commit(value, [position]) } else { fail() }
    }

    private func commit(_ value: Song, _ group: Set<Int>) {
        anchor = nil
        model.draft.replaceTimedLines(with: value.lines)
        if let i = group.min() { pick(i, additive: false); selected = group }
        else { seek(cursor) }
    }

    private func fail(_ reason: String = "No hay sitio o el punto de corte no es válido. Los TC deben ser crecientes.") {
        let problems = song.normalized().problemDescriptions()
        model.errors = problems.isEmpty ? [reason] : problems
    }
}
