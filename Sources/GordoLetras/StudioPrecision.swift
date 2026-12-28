import SwiftUI

/// Shared workspace colors and interaction states. Stage colors stay in the output profile.
struct StudioPalette {
    let dark: Bool

    var canvas: Color { Self.rgb(dark ? 0x10151d : 0xedf1f6) }
    var panel: Color { Self.rgb(dark ? 0x1b222d : 0xffffff) }
    var control: Color { Self.rgb(dark ? 0x2b3748 : 0xe3ebf6) }
    var divider: Color { Self.rgb(dark ? 0x43566d : 0xc0cdda) }
    var text: Color { Self.rgb(dark ? 0xedf2f8 : 0x202833) }
    var selection: Color { Self.rgb(dark ? 0x244d70 : 0xc5dff4) }
    var depth: Color { Self.rgb(dark ? 0x24384d : 0xdce6f2) }
    var glassTint: Color { Self.rgb(dark ? 0x829ab8 : 0xc0d5ef) }
    var reflection: Color { dark ? .white : Self.rgb(0x40628c) }
    var detail: Color { Self.rgb(dark ? 0xa5b2c3 : 0x53647a) }

    var locked: Color { Self.rgb(dark ? 0x48b981 : 0x18744d) }
    var warning: Color { Self.rgb(dark ? 0xe4b34e : 0x855701) }
    var danger: Color { Self.rgb(dark ? 0xd95d63 : 0xa52a35) }

    static let lyrics = rgb(0x438ec6)
    static let directions = rgb(0x9872c7)
    static let images = rgb(0xc19b5c)
    static let playhead = rgb(0xf5d66f)

    func track(_ color: Color) -> LinearGradient {
        LinearGradient(colors: [color.opacity(0.68), color.opacity(0.45)],
                       startPoint: .top, endPoint: .bottom)
    }

    static func rgb(_ value: Int) -> Color {
        Color(red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}

struct StudioButtonStyle: ButtonStyle {
    var selected = false
    var destructive = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.studioOpaqueCapture) private var opaqueCapture
    @AppStorage(StudioGlassPreset.storageKey) private var intensity = StudioGlassPreset.glass.rawValue
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let colors = StudioPalette(dark: scheme == .dark)
        let level = StudioGlassPreset.strength(intensity, opaque: opaque || opaqueCapture)
        return configuration.label
            .font(.callout.weight(selected ? .semibold : .medium))
            .foregroundStyle(destructive && enabled ? colors.danger : colors.text)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [
                        (selected ? colors.selection : colors.control).opacity(1 - 0.30 * level),
                        selected ? StudioPalette.lyrics.opacity(0.57 - level * 0.32) : colors.panel.opacity(1 - 0.52 * level)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(selected ? StudioPalette.lyrics.opacity(0.65) : colors.divider.opacity(0.85), lineWidth: 1)
            }
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.72 : 1)
    }
}

/// Lane heights shared by the Edit and Live timelines.
enum StudioTimelineMetrics {
    static let ruler: CGFloat = 22
    static let cue: CGFloat = 20
    static let spacing: CGFloat = 3
    static var fixed: CGFloat { ruler + cue * 2 + spacing * 3 }
    static var minimum: CGFloat { fixed + 30 }
    /// Leaves room below the tracks for a horizontal scroller.
    static func lyric(in height: CGFloat) -> CGFloat {
        min(96, max(30, height - fixed - 12))
    }
}

struct StudioTimelineLabels: View {
    var lyricHeight: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("SMPTE").font(.caption2.weight(.semibold)).frame(height: 22, alignment: .bottom)
            row("Letras", color: StudioPalette.lyrics, height: lyricHeight)
            row("Indicaciones", color: StudioPalette.directions, height: 20)
            row("Imágenes", color: StudioPalette.images, height: 20)
        }
        .padding(.horizontal, 7)
        .frame(width: 96, alignment: .leading)
        .background(StudioPalette(dark: scheme == .dark).panel)
    }

    private func row(_ name: String, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 6, height: 10)
            Text(name).font(.caption2.weight(.medium))
        }.frame(height: height)
    }
}

struct StudioTimelineRuler: View {
    let count: Int
    let width: CGFloat
    let label: (Int) -> String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = StudioPalette(dark: scheme == .dark)
        LazyHStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { tick in
                Text(label(tick)).font(.caption2.monospacedDigit()).foregroundStyle(palette.text)
                    .padding(.leading, 4)
                    .frame(width: width, height: 22, alignment: .leading)
                    .overlay(alignment: .leading) { Rectangle().fill(palette.divider).frame(width: 1) }
                    .overlay(alignment: .bottom) {
                        HStack {
                            ForEach(0..<4) { _ in
                                Rectangle().fill(palette.divider).frame(width: 1, height: 3)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .id(tick)
            }
        }
        // A lazy stack takes all the height it is offered and would centre the ruler.
        .frame(height: StudioTimelineMetrics.ruler)
        .background(palette.panel)
    }
}
