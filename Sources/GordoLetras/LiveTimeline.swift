import GordoCore
import SwiftUI

/// The read-only timeline never changes transport. Timing edits are staged against
/// a fixed saved version, so a change of song or a concurrent save cannot apply them.
struct LiveTimeline: View {
    let song: Song
    let timecode: String
    let canEdit: Bool
    let onStageTitle: String?
    let apply: (Song, Song) -> Bool
    @State private var original: Song?
    @State private var draft: Song?
    @State private var selection: Int?
    @State private var zoom = 1.0
    @State private var followsLTC = true
    @State private var error = ""
    @State private var selectedCue: UUID?
    @State private var editingCue = false
    @Environment(\.colorScheme) private var scheme
    private var palette: StudioPalette { StudioPalette(dark: scheme == .dark) }

    private var working: Song { draft ?? song }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if !canEdit {
                    Label("En consulta · \(working.title)", systemImage: "eye")
                        .foregroundStyle(palette.warning).lineLimit(1)
                        .help("En consulta: \(working.title)")
                    Text(onStageTitle.map { "En escena: \($0)" } ?? "Sin canción en escena")
                        .foregroundStyle(.secondary).lineLimit(1)
                        .help(onStageTitle.map { "En escena: \($0)" } ?? "Sin canción en escena")
                } else {
                    Text(working.title).fontWeight(.semibold).lineLimit(1)
                }
                Spacer()
                if let draft, let original {
                    Text(draft == original ? "Edición autorizada" : "Cambios pendientes")
                        .foregroundStyle(.orange)
                    Button("−1 f") { move(-1) }.disabled(selection == nil)
                    Button("+1 f") { move(1) }.disabled(selection == nil)
                    Button("Descartar") { discard() }
                    Button("Aplicar a salida") {
                        if apply(draft, original) { discard() }
                        else { error = "No se aplicaron los cambios. Comprueba la canción activa y su versión guardada." }
                    }.disabled(draft == original || !canEdit)
                } else {
                    Button {
                        original = song
                        draft = song
                    } label: { Label("Autorizar edición", systemImage: "lock") }
                    .disabled(!canEdit)
                }
                Toggle("Seguir LTC", isOn: $followsLTC).toggleStyle(.checkbox)
                Slider(value: $zoom, in: 0.25...4) { Text("Zoom") }.frame(width: 105)
            }
            GeometryReader { geometry in
                let lyricHeight = StudioTimelineMetrics.lyric(in: geometry.size.height)
                HStack(alignment: .top, spacing: 0) {
                    StudioTimelineLabels(lyricHeight: lyricHeight)
                    ScrollViewReader { scroll in
                        ScrollView(.horizontal) {
                            tracks(working, lyricHeight: lyricHeight, visibleWidth: geometry.size.width)
                        }
                        .onChange(of: followTick) { if let tick = $0 { scroll.scrollTo(tick, anchor: .center) } }
                        .onAppear { if let tick = followTick { scroll.scrollTo(tick, anchor: .center) } }
                    }
                }
            }
            .frame(minHeight: StudioTimelineMetrics.minimum)
            .background(palette.canvas)
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .padding(7)
        .background(palette.panel)
        .controlSize(.small)
        .sheet(isPresented: $editingCue) {
            if let draft {
                CueEditor(song: draft, cursor: 0, selected: selectedCue) { cues in
                    self.draft?.cues = cues
                }
            }
        }
        .onChange(of: song.id) { _ in discard() }
        .onChange(of: canEdit) { if !$0 { discard() } }
    }

    private var followTick: Int? {
        guard followsLTC, draft == nil, let tc = Timecode(timecode, rate: working.rate) else { return nil }
        let rate = working.rate
        let relative = (tc.frameNumber(at: rate) - working.start.frameNumber(at: rate) + rate.framesPerDay)
            % rate.framesPerDay
        return relative < rate.framesPerDay / 2 ? relative / tickFrames(for: rate) : nil
    }

    private func tickFrames(for rate: FrameRate) -> Int {
        rate.rawValue * max(1, Int(ceil(86 / (zoom * Double(rate.rawValue)))))
    }

    private func tracks(_ song: Song, lyricHeight: CGFloat, visibleWidth: CGFloat) -> some View {
        var song = song
        song.lines = song.lines.filter(\.isTimed)
        let rate = song.rate.rawValue
        let end = max(song.lines.indices.last.map(song.frame) ?? 0, song.cues.last?.endFrame ?? 0) + rate * 2
        let tick = tickFrames(for: song.rate)
        let cursor = Timecode(timecode, rate: song.rate).map {
            ($0.frameNumber(at: song.rate) - song.start.frameNumber(at: song.rate) + song.rate.framesPerDay)
                % song.rate.framesPerDay
        }
        // The ruler always reaches the right edge, also for short songs.
        let ticks = max(end / tick + 1, Int(ceil(Double(visibleWidth) / (Double(tick) * zoom))))
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 3) {
                StudioTimelineRuler(count: ticks, width: Double(tick) * zoom) {
                    song.absolute($0 * tick).description
                }
                LazyHStack(spacing: 0) {
                    Color.clear.frame(width: Double(song.lines.isEmpty ? 0 : song.frame(0)) * zoom)
                    ForEach(song.lines.indices, id: \.self) { i in
                        let last = i + 1 < song.lines.count ? song.frame(i + 1) : end
                        block(song.lines[i].isBlank ? "Blank" : song.lines[i].text,
                              color: song.lines[i].isBlank ? palette.control : StudioPalette.lyrics,
                              width: Double(last - song.frame(i)) * zoom)
                            .overlay {
                                if selection == i { RoundedRectangle(cornerRadius: 3).strokeBorder(.yellow, lineWidth: 2) }
                            }
                            .gesture(DragGesture(minimumDistance: 0).onEnded { event in
                                guard draft != nil else { return }
                                selection = i
                                let offset = Int((event.translation.width / zoom).rounded())
                                if offset != 0 { move(offset) }
                            })
                    }
                }.frame(height: lyricHeight)
                TimelineCueTrack(cues: song.cues, images: false, zoom: zoom, edit: cueEditor, move: cueMover, remove: cueRemover).frame(height: 20)
                TimelineCueTrack(cues: song.cues, images: true, zoom: zoom, edit: cueEditor, move: cueMover, remove: cueRemover).frame(height: 20)
            }
            if let cursor, cursor <= end {
                Rectangle().fill(StudioPalette.playhead).frame(width: 2, height: StudioTimelineMetrics.fixed + lyricHeight)
                    .offset(x: Double(cursor) * zoom).allowsHitTesting(false)
            }
        }
    }

    private func block(_ label: String, color: Color, width: Double) -> some View {
        Text(label.replacingOccurrences(of: "\n", with: " "))
            .font(.caption).lineLimit(1).padding(.horizontal, 4)
            .frame(width: max(1, width), alignment: .leading).frame(maxHeight: .infinity)
            .foregroundStyle(palette.text).background(palette.track(color))
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(palette.divider, lineWidth: 1) }
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var cueEditor: ((UUID) -> Void)? {
        guard draft != nil, canEdit else { return nil }
        return { id in
            selectedCue = id
            editingCue = true
        }
    }

    private var cueRemover: ((UUID, Bool) -> Void)? {
        guard draft != nil, canEdit else { return nil }
        return { id, image in
            guard var edited = draft, edited.removeCueContent(id, image: image) else { return }
            draft = edited
            error = ""
        }
    }

    private var cueMover: ((UUID, Int) -> Void)? {
        guard draft != nil, canEdit else { return nil }
        return { id, frames in
            guard var edited = draft, edited.moveCue(id, by: frames) else {
                error = "La indicación quedaría fuera de rango o se solaparía con otra."
                return
            }
            draft = edited
            error = ""
        }
    }

    private func move(_ offset: Int) {
        guard var edited = draft, let selection else { return }
        let indices = edited.lines.indices.filter { edited.lines[$0].isTimed }
        guard indices.indices.contains(selection),
              edited.move([indices[selection]], by: offset), SongRange(edited) == SongRange(song) else {
            error = "El ajuste debe respetar el orden y los límites de identificación."
            return
        }
        draft = edited
        error = ""
    }

    private func discard() {
        editingCue = false
        selectedCue = nil
        original = nil
        draft = nil
        selection = nil
        error = ""
    }
}
