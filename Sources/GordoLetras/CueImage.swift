import AppKit
import GordoCore
import ImageIO
import SwiftUI

enum CueImage {
    static let opacityBehindText = 0.35

    static func load(from url: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = thumbnail(source) else { return nil }
        let bitmap = NSBitmapImageRep(cgImage: image)
        for quality in [0.8, 0.55, 0.3] {
            if let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality]),
               data.count <= SongCue.maximumImageBytes { return data }
        }
        return nil
    }

    static func decode(_ data: Data?) -> CGImage? {
        guard let data, data.count <= SongCue.maximumImageBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return thumbnail(source)
    }

    private static func thumbnail(_ source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1280
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

struct CueImagePreview: View, Equatable {
    var data: Data
    var dimmed: Bool

    var body: some View {
        if let image = CueImage.decode(data) {
            GeometryReader { geometry in
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .opacity(dimmed ? CueImage.opacityBehindText : 1)
        }
    }
}
