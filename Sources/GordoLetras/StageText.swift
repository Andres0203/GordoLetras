import AppKit
import GordoCore
import SwiftUI

struct DisplayAppearance: Codable, Equatable {
    var scale = 100
    var margin = 5
    var backgroundRGB = 0
    var showsDirections = true

    var background: Color { Color(nsColor: backgroundColor) }

    var backgroundColor: NSColor {
        NSColor(srgbRed: CGFloat(backgroundRGB >> 16 & 255) / 255,
                green: CGFloat(backgroundRGB >> 8 & 255) / 255,
                blue: CGFloat(backgroundRGB & 255) / 255, alpha: 1)
    }
}

/// How a phrase is laid out on stage. The output and both previews use it, so a
/// preview shows the same wrapping and shrinking as the external screen.
enum StageText {
    /// Fraction of the stage; origin at the bottom left. The top stays at 70 %.
    static let area = CGRect(x: 0.05, y: 0.13, width: 0.9, height: 0.57)

    static func box(in stage: CGSize, appearance: DisplayAppearance = DisplayAppearance()) -> CGRect {
        let margin = CGFloat(min(25, max(0, appearance.margin))) / 100
        return CGRect(x: stage.width * margin, y: stage.height * area.minY,
                      width: stage.width * (1 - 2 * margin), height: stage.height * area.height)
    }

    static func font(_ style: LineStyle, size: CGFloat) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: style.bold ? .bold : .regular)
        return style.italic ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
    }

    static func attributed(_ text: String, style: LineStyle, size: CGFloat) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let color = NSColor(srgbRed: CGFloat(style.rgb >> 16) / 255, green: CGFloat(style.rgb >> 8 & 255) / 255,
                            blue: CGFloat(style.rgb & 255) / 255, alpha: 1)
        return NSAttributedString(string: text, attributes: [
            .font: font(style, size: size), .foregroundColor: color, .paragraphStyle: paragraph])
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
            let font = font(style, size: CGFloat(size))
            // A word wider than the box would be broken in two.
            guard words.allSatisfy({ ($0 as NSString).size(withAttributes: [.font: font]).width <= box.width * 0.96 })
            else { return false }
            let height = attributed(text, style: style, size: CGFloat(size)).boundingRect(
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

    var body: some View {
        GeometryReader { geometry in
            let stage = geometry.size
            let box = StageText.box(in: stage, appearance: appearance)
            Text(text)
                .font(Font(StageText.font(style, size: StageText.fittedSize(text, style: style, stage: stage, appearance: appearance)) as CTFont))
                .multilineTextAlignment(.center)
                .foregroundColor(style.color)
                .frame(width: box.width, height: box.height, alignment: .top)
                .offset(x: box.minX, y: stage.height - box.maxY)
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
}
