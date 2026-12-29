import GordoCore
import SwiftUI

struct TimelineCueTrack: View {
    let cues: [SongCue]
    let images: Bool
    let zoom: Double
    var edit: ((UUID) -> Void)? = nil
    var move: ((UUID, Int) -> Void)? = nil
    var remove: ((UUID, Bool) -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = StudioPalette(dark: scheme == .dark)
        let visible = cues.filter { images ? $0.image != nil : !$0.text.isEmpty }
        return LazyHStack(spacing: 0) {
            ForEach(visible.indices, id: \.self) { i in
                let cue = visible[i]
                let previousEnd = i == 0 ? 0 : visible[i - 1].endFrame
                Color.clear.frame(width: Double(max(0, cue.startFrame - previousEnd)) * zoom)
                block(cue, palette: palette)
            }
        }
        .accessibilityLabel(images ? "Imágenes" : "Indicaciones")
    }
    @ViewBuilder
    private func block(_ cue: SongCue, palette: StudioPalette) -> some View {
        let label = images ? "Imagen" : cue.text
        let color = images ? StudioPalette.images : StudioPalette.directions
        let content = Text(label)
            .font(.caption).lineLimit(1).padding(.horizontal, 4)
            .frame(width: max(2, Double(cue.endFrame - cue.startFrame) * zoom), alignment: .leading)
            .frame(maxHeight: .infinity)
            .foregroundStyle(palette.text)
            .background(palette.track(color))
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(palette.divider, lineWidth: 1) }
            .clipShape(RoundedRectangle(cornerRadius: 3))
        if let edit, let move {
            content
                .onTapGesture(count: 2) { edit(cue.id) }
                .simultaneousGesture(DragGesture(minimumDistance: 4).onEnded { drag in
                    let frames = Int((drag.translation.width / zoom).rounded())
                    if frames != 0 { move(cue.id, frames) }
                })
                .contextMenu {
                    Button("Personalizar…") { edit(cue.id) }
                    Button("Adelantar 1 frame") { move(cue.id, -1) }
                    Button("Atrasar 1 frame") { move(cue.id, 1) }
                    if let remove {
                        Divider()
                        Button(images ? "Borrar imagen" : "Borrar indicación", role: .destructive) {
                            remove(cue.id, images)
                        }
                    }
                }
                .help("\(label) · doble clic para personalizar · arrastra para mover")
        } else {
            content.help(label)
        }
    }
}
