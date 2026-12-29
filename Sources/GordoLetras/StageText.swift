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
    case helveticaNeue = "Helvetica Neue", avenirNext = "Avenir Next"
    case avenirCondensed = "Avenir Next Condensed", futura = "Futura", gillSans = "Gill Sans"
    case optima = "Optima", verdana = "Verdana", arial = "Arial", arialNarrow = "Arial Narrow"
    case dinAlternate = "DIN Alternate", dinCondensed = "DIN Condensed", georgia = "Georgia"
    var id: Self { self }

    /// Families shipped with macOS, offered for lyric fragments in the editor.
    static var textFamilies: [String] {
        allCases.filter { ![.system, .serif, .mono].contains($0) }.map(\.rawValue) + ["Times New Roman", "Menlo"]
    }
}

enum LyricAnimation: String, CaseIterable, Identifiable, Codable {
    case cut = "Corte", fade = "Fundido cruzado", vertical = "Desplazamiento vertical"
    // Keep the old raw value so saved profiles migrate to the SMPTE roll.
    case timedScroll = "Solo color · frases fijas"
    case cylinder = "Cilindro 3D", shiftFade = "Desplazamiento con fundido", shiftScale = "Desplazamiento con escala"
    var id: Self { self }

    var label: String { self == .timedScroll ? "Desplazamiento continuo · SMPTE" : rawValue }

    var description: String {
        switch self {
        case .cut: return "Cambia de frase al instante."
        case .fade: return "Una frase se disuelve en la otra, en el mismo lugar."
        case .vertical: return "Las frases ruedan hacia arriba como créditos, a velocidad uniforme."
        case .timedScroll: return "La siguiente frase sube hasta su posición de lectura al llegar su SMPTE."
        case .cylinder: return "Las frases giran sobre un eje horizontal con perspectiva."
        case .shiftFade: return "Las frases se deslizan lateralmente mientras se funden."
        case .shiftScale: return "La nueva frase se desliza y crece hasta su tamaño de lectura."
        }
    }
}

struct StageRegion: Codable, Equatable {
    var visible = false
    var text = ""
    var height = 8
    var background = 0
    var opacity = 100
    var color = 0xffffff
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
    var animation: LyricAnimation?
    var animationMilliseconds: Int?
    var creditsMilliseconds: Int?
    var previousPhrase: Bool?

    var highlightRGB: Int?
    var highlightsActivePhrase: Bool?

    var activeHighlight: Int? {
        (highlightsActivePhrase ?? (highlightRGB != nil || transition == .timedScroll)) ? highlightRGB ?? 0xffe4a6 : nil
    }

    var transition: LyricAnimation { animation ?? (smoothScroll ? .vertical : fade ? .fade : .cut) }
    static let creditsRange = 600...2400
    var creditsDuration: Int {
        min(Self.creditsRange.upperBound, max(Self.creditsRange.lowerBound, creditsMilliseconds ?? 1200))
    }

    var duration: Double {
        let milliseconds = transition == .vertical ? creditsDuration : min(1000, max(40, animationMilliseconds ?? 180))
        return Double(milliseconds) / 1000
    }
}

struct ClockAppearance: Codable, Equatable {
    var visible = false
    var rgb = 0xffffff
    var size = 4
    var top = true
    var right = true
    var format: ShowClock.Format?
    var message: ClockMessage?
    var hasMessage: Bool { !(message?.text.isEmpty ?? true) }

    struct ClockMessage: Codable, Equatable {
        var text = ""
        var rgb = 0xffffff
        var size = 3
        var font = DisplayFont.system
        var bold = false
        var italic = false
    }
}

struct DisplayAppearance: Codable, Equatable {
    var scale = 100
    var margin = 5
    var backgroundRGB = 0
    var showsDirections = true
    var presentation: LyricPresentation?
    var header: StageRegion?
    var footer: StageRegion?
    var rules: LyricPresentation {
        get { presentation ?? LyricPresentation() }
        set { presentation = newValue }
    }
    var effectiveRules: LyricPresentation {
        var configured = rules
        configured.scrollWithTimecode = type.transition == .timedScroll
        return configured
    }
    var stageHeader: StageRegion {
        get { header ?? StageRegion() }
        set { header = newValue }
    }
    var stageFooter: StageRegion {
        get { footer ?? StageRegion() }
        set { footer = newValue }
    }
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

    static func content(in bounds: CGRect, appearance: DisplayAppearance) -> CGRect {
        let header = appearance.stageHeader
        let footer = appearance.stageFooter
        let top = header.visible ? CGFloat(min(20, max(4, header.height))) / 100 * bounds.height : 0
        let bottom = footer.visible ? CGFloat(min(20, max(4, footer.height))) / 100 * bounds.height : 0
        return CGRect(x: bounds.minX, y: bounds.minY + bottom,
                      width: bounds.width, height: max(0, bounds.height - top - bottom))
    }

    static func box(in stage: CGSize, appearance: DisplayAppearance = DisplayAppearance()) -> CGRect {
        let margin = CGFloat(min(25, max(0, appearance.margin))) / 100
        let reserve = secondaryHeight(in: stage, appearance: appearance)
        let upperReserve = appearance.type.previousPhrase == true ? reserve : 0
        return CGRect(x: stage.width * margin, y: stage.height * area.minY + reserve,
                      width: stage.width * (1 - 2 * margin), height: stage.height * area.height - reserve - upperReserve)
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
        default:
            font = NSFontManager.shared.font(withFamily: appearance.type.font.rawValue,
                                             traits: style.bold ? .boldFontMask : [],
                                             weight: style.bold ? 9 : 5, size: size)
                ?? NSFont.systemFont(ofSize: size, weight: weight)
        }
        return style.italic ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
    }

    static func attributed(_ text: String, style: LineStyle, size: CGFloat,
                           appearance: DisplayAppearance = DisplayAppearance(),
                           runs: [LyricRun]? = nil, forcedRGB: Int? = nil) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = appearance.type.alignment.native
        paragraph.lineSpacing = spacing(appearance, size: size)
        paragraph.lineBreakMode = .byWordWrapping
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font(style, size: size, appearance: appearance),
            .foregroundColor: DisplayAppearance.color(forcedRGB ?? appearance.type.activeRGB ?? style.rgb),
            .paragraphStyle: paragraph
        ])
        guard let runs else { return result }
        for run in runs where run.isValid(in: text) {
            let range = NSRange(location: run.location, length: run.length)
            let local = run.attributes
            var resolved = style
            resolved.bold = local.bold ?? style.bold
            resolved.italic = local.italic ?? style.italic
            let localSize = local.size.map { size * CGFloat($0) / CGFloat(max(style.size, 1)) } ?? size
            var localFont = font(resolved, size: localSize, appearance: appearance)
            if let family = local.font {
                localFont = NSFontManager.shared.convert(localFont, toFamily: family)
            }
            result.addAttribute(.font, value: localFont, range: range)
            if forcedRGB == nil, let rgb = local.rgb { result.addAttribute(.foregroundColor, value: DisplayAppearance.color(rgb), range: range) }
            if let underline = local.underline { result.addAttribute(.underlineStyle, value: underline ? 1 : 0, range: range) }
            if let alignment = local.alignment, let copy = paragraph.mutableCopy() as? NSMutableParagraphStyle {
                copy.alignment = alignment == 0 ? .left : alignment == 1 ? .center : .right
                result.addAttribute(.paragraphStyle, value: copy, range: range)
            }
        }
        guard style.uppercase else { return result }
        let uppercase = NSMutableAttributedString(string: "")
        result.enumerateAttributes(in: NSRange(location: 0, length: result.length)) { attributes, range, _ in
            let part = (result.string as NSString).substring(with: range).uppercased()
            uppercase.append(NSAttributedString(string: part, attributes: attributes))
        }
        return uppercase
    }

    static func spacing(_ appearance: DisplayAppearance, size: CGFloat) -> CGFloat {
        CGFloat(appearance.type.spacing) * size / 100
    }

    /// The song's size, scaled to the stage, reduced only if the text would not fit.
    static func fittedSize(_ text: String, style: LineStyle, stage: CGSize,
                           appearance: DisplayAppearance = DisplayAppearance(), runs: [LyricRun]? = nil, heightLimit: CGFloat? = nil) -> CGFloat {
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
            let height = attributed(text, style: style, size: CGFloat(size), appearance: appearance, runs: runs).boundingRect(
                with: CGSize(width: box.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading]).height
            return height <= (heightLimit ?? box.height) * 0.94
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
    var previousText = ""
    var closingLine = false
    var runs: [LyricRun]? = nil

    var body: some View {
        GeometryReader { geometry in
            let stage = geometry.size
            let appearance = self.appearance.reservingSecondarySpace(!nextText.isEmpty || !previousText.isEmpty)
            let content = StageText.content(in: CGRect(origin: .zero, size: stage), appearance: appearance)
            let box = StageText.box(in: content.size, appearance: appearance).offsetBy(dx: content.minX, dy: content.minY)
            let size = StageText.fittedSize(text, style: style, stage: content.size, appearance: appearance, runs: runs)
            regionViews(stage: stage, content: content)
            if closingLine {
                Rectangle().fill(.white).frame(width: box.width * 0.5, height: 2)
                    .position(x: box.midX, y: stage.height - box.midY)
            }
            renderedText(size: size, appearance: appearance)
                .lineSpacing(StageText.spacing(appearance, size: size))
                .multilineTextAlignment(alignment)
                .foregroundColor(Color(nsColor: DisplayAppearance.color(appearance.type.activeRGB ?? style.rgb)))
                .frame(width: box.width, height: box.height, alignment: frameAlignment)
                .offset(x: box.minX, y: stage.height - box.maxY)
            if appearance.type.previousPhrase == true, appearance.type.secondaryLines > 0, !previousText.isEmpty {
                Text(previousText)
                    .font(.system(size: max(1, stage.height / 32))).multilineTextAlignment(alignment)
                    .lineLimit(appearance.type.secondaryLines)
                    .foregroundStyle(Color(nsColor: DisplayAppearance.color(appearance.type.secondaryRGB)))
                    .opacity(Double(appearance.type.secondaryOpacity) / 100)
                    .frame(width: box.width, height: StageText.secondaryHeight(in: content.size, appearance: appearance),
                           alignment: frameAlignment)
                    .clipped()
                    .offset(x: box.minX, y: stage.height - box.maxY - StageText.secondaryHeight(in: content.size, appearance: appearance))
            }
            if appearance.type.secondaryLines > 0, !nextText.isEmpty {
                Text(nextText)
                    .font(.system(size: max(1, stage.height / 32)))
                    .multilineTextAlignment(alignment)
                    .lineLimit(appearance.type.secondaryLines)
                    .foregroundStyle(Color(nsColor: DisplayAppearance.color(appearance.type.secondaryRGB)))
                    .opacity(Double(appearance.type.secondaryOpacity) / 100)
                    .frame(width: box.width, height: StageText.secondaryHeight(in: content.size, appearance: appearance),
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
    private func renderedText(size: CGFloat, appearance: DisplayAppearance) -> Text {
        if let runs {
            let attributed = StageText.attributed(text, style: style, size: size, appearance: appearance, runs: runs)
            return Text(AttributedString(attributed))
        }
        return Text(text).font(Font(StageText.font(style, size: size, appearance: appearance) as CTFont))
    }

    @ViewBuilder
    private func regionViews(stage: CGSize, content: CGRect) -> some View {
        if appearance.stageHeader.visible {
            regionView(appearance.stageHeader, width: stage.width, height: stage.height - content.maxY)
        }
        if appearance.stageFooter.visible {
            regionView(appearance.stageFooter, width: stage.width, height: content.minY)
                .offset(y: stage.height - content.minY)
        }
    }

    private func regionView(_ region: StageRegion, width: CGFloat, height: CGFloat) -> some View {
        Text(region.text).lineLimit(1).padding(.horizontal, 8)
            .foregroundStyle(Color(nsColor: DisplayAppearance.color(region.color)))
            .frame(width: width, height: height)
            .background(Color(nsColor: DisplayAppearance.color(region.background)).opacity(Double(region.opacity) / 100))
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
