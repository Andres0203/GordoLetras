import AppKit
import SwiftUI

enum StudioGlassPreset: Int, CaseIterable {
    case studio = 0, subtle = 35, glass = 65, intense = 100

    static let storageKey = "studioGlassIntensity"

    var title: String {
        switch self {
        case .studio: return "Studio"
        case .subtle: return "Sutil"
        case .glass: return "Glass"
        case .intense: return "Intenso"
        }
    }

    static func strength(_ value: Int, opaque: Bool) -> Double {
        opaque ? 0 : Double(min(100, max(0, value))) / 100
    }
}

enum StudioGlassSurface: Equatable {
    case toolbar, pane, setlist, lyrics, floating, menu, window, auxiliary

    var radius: CGFloat { self == .floating || self == .menu ? 9 : 0 }

    var diffusion: Material {
        switch self {
        case .menu, .window, .auxiliary: return .thick
        case .toolbar, .pane, .lyrics: return .regular
        case .setlist, .floating: return .thin
        }
    }

    func contentOpacity(_ intensity: Double) -> Double {
        switch self {
        case .window, .auxiliary: return 0.95 - 0.10 * intensity
        case .menu: return 0.95 - 0.08 * intensity
        case .setlist: return 0.76 - 0.40 * intensity
        case .toolbar, .floating: return 0.80 - 0.28 * intensity
        case .pane, .lyrics: return 0.88 - 0.22 * intensity
        }
    }

    func effectOpacity(_ intensity: Double) -> Double {
        switch self {
        case .window, .menu, .auxiliary: return 1
        case .setlist: return 0.52 + 0.48 * intensity
        case .lyrics, .pane: return 0.42 + 0.40 * intensity
        case .toolbar, .floating: return 0.48 + 0.48 * intensity
        }
    }
}

private struct StudioOpaqueCaptureKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

extension EnvironmentValues {
    // Test fixtures can exercise the solid path without changing runner preferences.
    var studioOpaqueCapture: Bool? {
        get { self[StudioOpaqueCaptureKey.self] }
        set { self[StudioOpaqueCaptureKey.self] = newValue }
    }
}

extension View {
    func studioGlass(_ surface: StudioGlassSurface = .pane) -> some View {
        modifier(StudioGlassBackground(surface: surface))
    }
}

/// One material per surface. The timeline body and stage compositor stay outside these effects.
private struct StudioGlassBackground: ViewModifier {
    let surface: StudioGlassSurface
    @AppStorage(StudioGlassPreset.storageKey) private var intensity = StudioGlassPreset.glass.rawValue
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.studioOpaqueCapture) private var opaqueCapture
    private var colors: StudioPalette { StudioPalette(dark: scheme == .dark) }
    private var level: Double { StudioGlassPreset.strength(intensity, opaque: opaqueCapture ?? reduceTransparency) }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: surface.radius)
    }

    func body(content: Content) -> some View {
        content
            .background { material }
            .overlay(alignment: .top) {
                if level > 0 {
                    Rectangle()
                        .fill(LinearGradient(colors: [.clear, colors.reflection.opacity(0.34 * level), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)
                        .padding(.horizontal, surface == .floating ? 6 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    @ViewBuilder private var material: some View {
        if level == 0 {
            shape.fill(colors.panel)
        } else {
            #if compiler(>=6.2)
            // Use the existing material path on Tahoe 26.0.x while the native
            // effect is being validated in nested SwiftUI/AppKit hosting views.
            if #available(macOS 26.1, *), surface == .floating {
                shape.fill(.clear)
                    .glassEffect(.regular.tint(colors.glassTint.opacity(0.25 * level)), in: shape)
                    .opacity(surface.effectOpacity(level))
            } else {
                fallback
            }
            #else
            fallback
            #endif
        }
    }

    private var fallback: some View {
        ZStack {
            if surface == .window {
                StudioWindowDiffusion()
            } else {
                shape.fill(surface.diffusion).opacity(surface.effectOpacity(level))
            }
            shape.fill(colors.panel.opacity(surface.contentOpacity(level)))
            if surface == .setlist {
                shape.fill(LinearGradient(colors: [
                    colors.glassTint.opacity(0.16 * level), colors.depth.opacity(0.48 * level),
                    colors.canvas.opacity(0.36 * level)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            shape.strokeBorder(colors.reflection.opacity(level * 0.17), lineWidth: 1)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StudioWindowDiffusion: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sheet
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct StudioBackdrop: View {
    let palette: StudioPalette
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.studioOpaqueCapture) private var opaqueCapture

    var body: some View {
        LinearGradient(colors: [palette.canvas, (opaqueCapture ?? opaque) ? palette.canvas : palette.depth, palette.canvas],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct StudioAppearanceView: View {
    @AppStorage("workspaceTheme") private var theme = WorkspaceTheme.automatic
    @AppStorage(StudioGlassPreset.storageKey) private var intensity = StudioGlassPreset.glass.rawValue
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var systemOpaque
    @Environment(\.studioOpaqueCapture) private var opaqueCapture
    private var opaque: Bool { opaqueCapture ?? systemOpaque }

    var body: some View {
        let palette = StudioPalette(dark: (theme.scheme ?? scheme) == .dark)
        VStack(alignment: .leading, spacing: 14) {
            Text("Apariencia").font(.title2.weight(.semibold))
            Picker("Tema", selection: $theme) {
                ForEach(WorkspaceTheme.allCases, id: \.self) { theme in
                    Text(theme == .automatic ? "Sistema" : theme.rawValue).tag(theme)
                }
            }.pickerStyle(.segmented)
            HStack {
                Slider(value: Binding(get: { Double(intensity) }, set: { intensity = Int($0) }),
                       in: 0...100, step: 1) {
                    Text("Intensidad de cristal")
                }.accessibilityValue("\(intensity) por ciento")
                Text("\(intensity) %").monospacedDigit().frame(width: 50, alignment: .trailing)
            }.disabled(opaque)
            HStack {
                ForEach(StudioGlassPreset.allCases, id: \.self) { preset in
                    Button(preset.title) { intensity = preset.rawValue }
                        .buttonStyle(StudioButtonStyle(selected: intensity == preset.rawValue))
                        .help("\(preset.title) · \(preset.rawValue) %")
                }
            }.disabled(opaque)
            HStack {
                Image(systemName: "waveform.path")
                Text("01:12:34:12").monospacedDigit()
                Spacer()
                Label("LTC", systemImage: "circle.fill").foregroundStyle(palette.locked)
            }.padding(12).studioGlass(.floating)
            if opaque {
                Text("Reducir transparencia está activado en macOS.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Restaurar valores predeterminados") {
                    theme = .automatic
                    intensity = StudioGlassPreset.glass.rawValue
                }
                Spacer()
                Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(minWidth: 475)
        .studioGlass(.auxiliary)
        .background(StudioBackdrop(palette: palette))
        .preferredColorScheme(theme.scheme)
    }
}

struct StudioClipButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
