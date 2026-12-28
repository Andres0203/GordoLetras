import GordoCore
import SwiftUI

struct TimelineCueTrack: View {
    let cues: [SongCue]
    let images: Bool
    let zoom: Double

    var body: some View {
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
                    .foregroundStyle(.white)
                    .background(images ? Color(red: 0.67, green: 0.49, blue: 0.24)
                                       : Color(red: 0.55, green: 0.38, blue: 0.72))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
        .accessibilityLabel(images ? "Imágenes" : "Indicaciones")
    }
}
