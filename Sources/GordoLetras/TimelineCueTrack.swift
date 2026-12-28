import GordoCore
import SwiftUI

struct TimelineCueTrack: View {
    let cues: [SongCue]
    let images: Bool
    let zoom: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = StudioPalette(dark: scheme == .dark)
        let visible = cues.filter { images ? $0.image != nil : !$0.text.isEmpty }
        return LazyHStack(spacing: 0) {
            ForEach(visible.indices, id: \.self) { i in
                let cue = visible[i]
                let previousEnd = i == 0 ? 0 : visible[i - 1].endFrame
                Color.clear.frame(width: Double(max(0, cue.startFrame - previousEnd)) * zoom)
                Text(images ? "Imagen" : cue.text)
                    .font(.caption).lineLimit(1).padding(.horizontal, 4)
                    .frame(width: max(1, Double(cue.endFrame - cue.startFrame) * zoom), alignment: .leading)
                    .frame(maxHeight: .infinity)
                    .foregroundStyle(palette.text)
                    .background((images ? StudioPalette.images : StudioPalette.directions).opacity(0.55))
                    .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(palette.divider, lineWidth: 1) }
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
        .accessibilityLabel(images ? "Imágenes" : "Indicaciones")
    }
}
