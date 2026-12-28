import GordoCore
import SwiftUI

/// The read-only timeline never changes transport. Timing edits are staged against
/// a fixed saved version, so a change of song or a concurrent save cannot apply them.
struct LiveTimeline: View {
    let song: Song
    let timecode: String
    let canEdit: Bool
    let apply: (Song, Song) -> Bool
    @State private var original: Song?
    @State private var draft: Song?
    @State private var selection: Int?
    @State private var zoom = 1.0
    @State private var followsLTC = true
    @State private var error = ""

    private var working: Song { draft ?? song }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(working.title).fontWeight(.semibold).lineLimit(1)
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
            ScrollViewReader { scroll in
                ScrollView(.horizontal) { tracks(working) }
                    .onChange(of: followTick) { if let tick = $0 { scroll.scrollTo(tick, anchor: .center) } }
                    .onAppear { if let tick = followTick { scroll.scrollTo(tick, anchor: .center) } }
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .padding(8)
        .controlSize(.small)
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
        rate.rawValue * max(1, Int(ceil(74 / (zoom * Double(rate.rawValue)))))
    }

    private func tracks(_ song: Song) -> some View {
        var song = song
        song.lines = song.lines.filter(\.isTimed)
        let rate = song.rate.rawValue
        let end = max(song.lines.indices.last.map(song.frame) ?? 0, song.cues.last?.endFrame ?? 0) + rate * 2
        let tick = tickFrames(for: song.rate)
        let cursor = Timecode(timecode, rate: song.rate).map {
            ($0.frameNumber(at: song.rate) - song.start.frameNumber(at: song.rate) + song.rate.framesPerDay)
                % song.rate.framesPerDay
        }
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 3) {
                LazyHStack(spacing: 0) {
                    ForEach(0...end / tick, id: \.self) { i in
                        Text(song.absolute(i * tick).description)
                            .font(.caption.monospacedDigit()).lineLimit(1)
                            .frame(width: Double(tick) * zoom, alignment: .leading).id(i)
                    }
                }.frame(height: 18)
                LazyHStack(spacing: 0) {
                    Color.clear.frame(width: Double(song.lines.isEmpty ? 0 : song.frame(0)) * zoom)
                    ForEach(song.lines.indices, id: \.self) { i in
                        let last = i + 1 < song.lines.count ? song.frame(i + 1) : end
                        block(song.lines[i].isBlank ? "Blank" : song.lines[i].text,
                              color: song.lines[i].isBlank ? .gray : Color(red: 0.26, green: 0.56, blue: 0.78),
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
                }.frame(height: 26)
                TimelineCueTrack(cues: song.cues, images: false, zoom: zoom).frame(height: 22)
                TimelineCueTrack(cues: song.cues, images: true, zoom: zoom).frame(height: 22)
            }
            if let cursor, cursor <= end {
                Rectangle().fill(Color.yellow).frame(width: 2, height: 96)
                    .offset(x: Double(cursor) * zoom).allowsHitTesting(false)
            }
        }
    }

    private func block(_ label: String, color: Color, width: Double) -> some View {
        Text(label.replacingOccurrences(of: "\n", with: " "))
            .font(.caption).lineLimit(1).padding(.horizontal, 4)
            .frame(width: max(1, width), alignment: .leading).frame(maxHeight: .infinity)
            .foregroundStyle(.white).background(color.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 3))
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
        original = nil
        draft = nil
        selection = nil
        error = ""
    }
}
