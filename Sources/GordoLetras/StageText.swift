import AppKit
import GordoCore
import SwiftUI

enum DisplayAlignment: String, CaseIterable, Identifiable, Codable {
    case left = "Izquierda", center = "Centro", right = "Derecha"
    var id: Self { self }

    var native: NSTextAlignment {
        switch self {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }
}

enum DisplayFont: String, CaseIterable, Identifiable, Codable {
    case system = "Sistema", serif = "Serif", mono = "Monoespaciada"
    var id: Self { self }
}

struct DisplayTypography: Codable, Equatable {
    var font = DisplayFont.system
    var alignment = DisplayAlignment.center
    var spacing = 0
    var activeRGB: Int?
    var secondaryRGB = 0xffffff
    var secondaryOpacity = 50
    var secondaryLines = 0
    var smoothScroll = false
    var fade = false
}

struct ClockAppearance: Codable, Equatable {
    var visible = false
    var rgb = 0xffffff
    var size = 4
    var top = true
    var right = true
}

struct DisplayAppearance: Codable, Equatable {
    var scale = 100
    var margin = 5
    var backgroundRGB = 0
    var showsDirections = true
    private var typography: DisplayTypography?
    var type: DisplayTypography {
        get { typography ?? DisplayTypography() }
        set { typography = newValue }
    }

    func reservingSecondarySpace(_ reserve: Bool) -> Self {
        guard !reserve, type.secondaryLines != 0 else { return self }
        var result = self
        result.type.secondaryLines = 0
        return result
    }

    var background: Color { Color(nsColor: backgroundColor) }

    var backgroundColor: NSColor { Self.color(backgroundRGB) }

    static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255,
                green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

/// How a phrase is laid out on stage. The output and both previews use it, so a
/// preview shows the same wrapping and shrinking as the external screen.
enum StageText {
    /// Fraction of the stage; origin at the bottom left. The top stays at 70 %.
    static let area = CGRect(x: 0.05, y: 0.13, width: 0.9, height: 0.57)

    static func box(in stage: CGSize, appearance: DisplayAppearance = DisplayAppearance()) -> CGRect {
        let margin = CGFloat(min(25, max(0, appearance.margin))) / 100
        let reserve = secondaryHeight(in: stage, appearance: appearance)
        return CGRect(x: stage.width * margin, y: stage.height * area.minY + reserve,
                      width: stage.width * (1 - 2 * margin), height: stage.height * area.height - reserve)
    }

    static func secondaryHeight(in stage: CGSize, appearance: DisplayAppearance) -> CGFloat {
        CGFloat(min(4, max(0, appearance.type.secondaryLines))) * stage.height * 0.045
    }

    static func font(_ style: LineStyle, size: CGFloat, appearance: DisplayAppearance = DisplayAppearance()) -> NSFont {
        let weight: NSFont.Weight = style.bold ? .bold : .regular
        let font: NSFont
        switch appearance.type.font {
        case .system: font = NSFont.systemFont(ofSize: size, weight: weight)
        case .mono: font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .serif:
            let name = style.bold ? "TimesNewRomanPS-BoldMT" : "TimesNewRomanPSMT"
            font = NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
        }
        return style.italic ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
    }

    static func attributed(_ text: String, style: LineStyle, size: CGFloat,
                           appearance: DisplayAppearance = DisplayAppearance()) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = appearance.type.alignment.native
        paragraph.lineSpacing = spacing(appearance, size: size)
        paragraph.lineBreakMode = .byWordWrapping
        return NSAttributedString(string: text, attributes: [
            .font: font(style, size: size, appearance: appearance),
            .foregroundColor: DisplayAppearance.color(appearance.type.activeRGB ?? style.rgb),
            .paragraphStyle: paragraph
        ])
    }

    static func spacing(_ appearance: DisplayAppearance, size: CGFloat) -> CGFloat {
        CGFloat(appearance.type.spacing) * size / 100
    }

    /// The song's size, scaled to the stage, reduced only if the text would not fit.
    static func fittedSize(_ text: String, style: LineStyle, stage: CGSize,
                           appearance: DisplayAppearance = DisplayAppearance()) -> CGFloat {
        let scale = CGFloat(min(200, max(50, appearance.scale))) / 100
        let requested = stage.height / 12 * CGFloat(style.size) / 28 * scale
        guard !text.isEmpty, stage.width > 0, stage.height > 0 else { return max(requested, 1) }
        let box = box(in: stage, appearance: appearance)
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return CGFloat(TextFit.size(requested: Double(requested)) { size in
            let font = font(style, size: CGFloat(size), appearance: appearance)
            // A word wider than the box would be broken in two.
            guard words.allSatisfy({ ($0 as NSString).size(withAttributes: [.font: font]).width <= box.width * 0.96 })
            else { return false }
            let height = attributed(text, style: style, size: CGFloat(size), appearance: appearance).boundingRect(
                with: CGSize(width: box.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading]).height
            return height <= box.height * 0.94
        })
    }
}

/// Scaled model of the external screen.
struct StagePreview: View, Equatable {
    var text: String
    var style: LineStyle
    var cueImage: Data? = nil
    var cueText = ""
    var appearance = DisplayAppearance()
    var nextText = ""

    var body: some View {
        GeometryReader { geometry in
            let stage = geometry.size
            let appearance = self.appearance.reservingSecondarySpace(!nextText.isEmpty)
            let box = StageText.box(in: stage, appearance: appearance)
            let size = StageText.fittedSize(text, style: style, stage: stage, appearance: appearance)
            Text(text)
                .font(Font(StageText.font(style, size: size, appearance: appearance) as CTFont))
                .lineSpacing(StageText.spacing(appearance, size: size))
                .multilineTextAlignment(alignment)
                .foregroundColor(Color(nsColor: DisplayAppearance.color(appearance.type.activeRGB ?? style.rgb)))
                .frame(width: box.width, height: box.height, alignment: frameAlignment)
                .offset(x: box.minX, y: stage.height - box.maxY)
            if appearance.type.secondaryLines > 0, !nextText.isEmpty {
                Text(nextText)
                    .font(.system(size: max(1, stage.height / 32)))
                    .multilineTextAlignment(alignment)
                    .lineLimit(appearance.type.secondaryLines)
                    .foregroundStyle(Color(nsColor: DisplayAppearance.color(appearance.type.secondaryRGB)))
                    .opacity(Double(appearance.type.secondaryOpacity) / 100)
                    .frame(width: box.width, height: StageText.secondaryHeight(in: stage, appearance: appearance),
                           alignment: frameAlignment)
                    .clipped()
                    .offset(x: box.minX, y: stage.height - box.minY)
            }
        }
        .background {
            if let cueImage {
                CueImagePreview(data: cueImage, dimmed: !text.isEmpty || !cueText.isEmpty).equatable()
            }
        }
        .background(appearance.background)
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipped()
    }
    private var alignment: TextAlignment {
        switch appearance.type.alignment {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    private var frameAlignment: Alignment {
        switch appearance.type.alignment {
        case .left: return .topLeading
        case .center: return .top
        case .right: return .topTrailing
        }
    }

}

struct ClockPreview: View {
    var text: String
    var appearance: ClockAppearance

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let fontSize = max(1, size.height * CGFloat(appearance.size) / 100)
            Text(text)
                .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(nsColor: DisplayAppearance.color(appearance.rgb)))
                .frame(width: size.width * 0.3, height: fontSize * 1.35,
                       alignment: appearance.right ? .trailing : .leading)
                .offset(x: size.width * (appearance.right ? 0.65 : 0.05),
                        y: appearance.top ? fontSize * 0.65 : size.height * 0.98 - fontSize * 1.35)
        }
        .allowsHitTesting(false)
    }
}
