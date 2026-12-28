import SwiftUI

/// The manual shipped inside the app (`docs/AYUDA.md`), one topic per "## " heading.
struct HelpView: View {
    private let topics = HelpView.load()
    @State private var selection: Int? = 0

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                ForEach(topics.indices, id: \.self) { Text(topics[$0].title).tag(Optional($0)) }
            }
            .frame(minWidth: 180, idealWidth: 220, maxWidth: 300)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let selection, topics.indices.contains(selection) {
                        Text(topics[selection].title).font(.title2.weight(.semibold))
                        ForEach(topics[selection].lines.indices, id: \.self) { line(topics[selection].lines[$0]) }
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .frame(minWidth: 380)
        }
        .frame(minWidth: 600, minHeight: 420)
    }

    @ViewBuilder private func line(_ text: String) -> some View {
        if text.hasPrefix("### ") {
            Text(text.dropFirst(4)).font(.headline).padding(.top, 8)
        } else if text.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                Text(markdown(String(text.dropFirst(2)))).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(markdown(text)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }

    private static func load() -> [(title: String, lines: [String])] {
        guard let url = Bundle.main.url(forResource: "AYUDA", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [("Ayuda no disponible", ["La ayuda se incluye en la app instalada desde el DMG."])]
        }
        return text.components(separatedBy: "\n## ").dropFirst().map { block in
            var lines = block.components(separatedBy: "\n")
            let title = lines.removeFirst()
            return (title, lines.filter { !$0.isEmpty })
        }
    }
}
