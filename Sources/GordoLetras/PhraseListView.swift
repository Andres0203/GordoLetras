import GordoCore
import SwiftUI

/// Every phrase of the active song. A click puts it on stage (manual mode).
/// Equatable so the 20 Hz refresh of the operator window does not rebuild it.
struct PhraseListView: View, Equatable {
    var phrases: [Phrase]
    var current: Int?
    var song: Song?
    var revision: Int
    var select: (Int) -> Void

    static func == (a: PhraseListView, b: PhraseListView) -> Bool {
        a.current == b.current && a.revision == b.revision
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lyrics Control").font(.headline)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(phrases) { phrase in row(phrase) }
                    }
                }
                .onAppear { scroll.scrollTo(current ?? phrases.first?.id ?? 0, anchor: .center) }
                .onChange(of: revision) { _ in
                    scroll.scrollTo(current ?? phrases.first?.id ?? 0, anchor: .center)
                }
                .onChange(of: current) { index in
                    if let index { scroll.scrollTo(index, anchor: .center) }
                }
            }
            if phrases.isEmpty {
                Text(song == nil ? "Sin canción activa." : "La canción no tiene frases.").foregroundColor(.secondary)
                Spacer()
            }
        }
    }

    private func row(_ phrase: Phrase) -> some View {
        let selected = phrase.id == current
        return Button { select(phrase.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "chevron.right.circle.fill")
                    .foregroundColor(.accentColor)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
                Text(timecode(phrase)).font(.caption.monospacedDigit()).foregroundColor(.secondary)
                Text(phrase.text).fontWeight(selected ? .bold : .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(selected ? Color.accentColor.opacity(0.3) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .id(phrase.id)
    }

    private func timecode(_ phrase: Phrase) -> String {
        guard let song else { return "" }
        return Timecode(seconds: song.startSeconds + phrase.start, rate: song.rate).description
    }
}
