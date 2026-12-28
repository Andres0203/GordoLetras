import GordoCore
import SwiftUI

struct SetlistSongRow: View {
    let song: Song
    let isActive: Bool
    let version: String?
    var number: Int?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "play.fill").font(.caption2)
                .foregroundStyle(StudioPalette(dark: scheme == .dark).locked)
                .opacity(isActive ? 1 : 0).accessibilityHidden(true)
            if let number {
                Text(String(format: "%02d", number)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.callout.weight(isActive ? .semibold : .regular)).lineLimit(2)
                HStack(spacing: 6) {
                    Text(song.timelineHasTimedLyrics ? song.start.description : "Sin tiempos")
                        .font(.caption2.monospacedDigit())
                    if let version { Text(version).font(.caption2.weight(.medium)) }
                    if isActive { Text("En escena").font(.caption2.weight(.semibold)) }
                }.foregroundStyle(StudioPalette(dark: scheme == .dark).detail)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .help(version.map { "Canción guardada por separado · \($0) · \(song.id)" } ?? song.title)
    }

    static func versions(in songs: [Song]) -> [UUID: String] {
        let groups = Dictionary(grouping: songs, by: { $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) })
        var versions: [UUID: String] = [:]
        for group in groups.values where group.count > 1 {
            for (index, song) in group.sorted(by: { $0.id.uuidString < $1.id.uuidString }).enumerated() {
                versions[song.id] = "V\(index + 1)"
            }
        }
        return versions
    }
}

private extension Song {
    var timelineHasTimedLyrics: Bool {
        lines.contains { $0.isTimed && !$0.isBlank } && !title.hasSuffix(HiWireProject.untimedSuffix)
    }
}
