import AppKit
import GordoCore
import SwiftUI

/// Every phrase of the active song. A click puts it on stage (manual mode).
/// Equatable so the 20 Hz refresh of the operator window does not rebuild it.
struct PhraseListView: View, Equatable {
    var phrases: [Phrase]
    var current: Int?
    var song: Song?
    var revision: Int
    var mode: FollowMode = .automatic
    @State private var browsing: UUID?
    @State private var latestPhrase: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var palette: StudioPalette { StudioPalette(dark: scheme == .dark) }
    var select: (Int) -> Void

    static func == (a: PhraseListView, b: PhraseListView) -> Bool {
        a.current == b.current && a.revision == b.revision && a.mode == b.mode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Control de letras").font(.headline)
                Spacer()
                if browsing != nil {
                    Image(systemName: "hand.draw").font(.caption).foregroundStyle(.secondary)
                        .help("Seguimiento pausado mientras exploras")
                }
            }
            GeometryReader { geometry in
                phraseList(width: geometry.size.width)
            }
            Text("Clic o ← → · control Manual · ⌘R vuelve al LTC")
                .font(.caption2).foregroundStyle(.secondary)
            if phrases.isEmpty {
                Text(song == nil ? "Sin canción activa." : "La canción no tiene frases.").foregroundColor(.secondary)
            }
        }
    }

    private func phraseList(width: CGFloat) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(phrases) { phrase in
                        row(phrase, width: width)
                        Divider()
                    }
                }.background(ManualScrollProbe { browsing = UUID() })
            }
            .onAppear {
                latestPhrase = current
                scroll.scrollTo(current ?? phrases.first?.id ?? 0, anchor: .center)
            }
            .onChange(of: revision) { _ in
                latestPhrase = current
                browsing = nil
                scroll.scrollTo(current ?? phrases.first?.id ?? 0, anchor: .center)
            }
            .onChange(of: current) { index in
                latestPhrase = index
                if browsing == nil, let index { scroll.scrollTo(index, anchor: .center) }
            }
            .onChange(of: mode) { mode in
                if mode == .automatic {
                    browsing = nil
                    if let current { scroll.scrollTo(current, anchor: .center) }
                }
            }
            .task(id: browsing) {
                guard let stamp = browsing else { return }
                // Trial interval for the approved idle recovery behavior.
                do { try await Task.sleep(nanoseconds: 5_000_000_000) }
                catch { return }
                guard !Task.isCancelled, browsing == stamp else { return }
                browsing = nil
                if let latestPhrase { scroll.scrollTo(latestPhrase, anchor: .center) }
            }
        }
    }

    private func row(_ phrase: Phrase, width: CGFloat) -> some View {
        let fontSize = min(16, max(11, 11 + (width - 220) / 36))
        let compact = width < 270
        let selected = phrase.id == current
        return Button { browsing = nil; select(phrase.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: compact ? 5 : 8) {
                Image(systemName: "chevron.right.circle.fill")
                    .foregroundColor(.accentColor)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
                Text(timecode(phrase)).font(.system(size: compact ? 9 : 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: compact ? 62 : 82, alignment: .leading)
                Text(phrase.text).font(.system(size: fontSize, weight: selected ? .bold : .regular))
                    .foregroundStyle(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, compact ? 4 : 6)
            .padding(.horizontal, 6)
            .background(selected ? palette.selection.opacity(0.82) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(selected ? palette.reflection.opacity(0.18) : .clear) }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: selected)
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


private struct ManualScrollProbe: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.action = action }

    final class Probe: NSView {
        var action: () -> Void = {}
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDragged]) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, let scroll = self.enclosingScrollView, event.window === self.window else { return event }
                    let location = scroll.convert(event.locationInWindow, from: nil)
                    if event.type == .scrollWheel, scroll.bounds.contains(location) {
                        self.action()
                    } else if event.type == .leftMouseDragged,
                              scroll.verticalScroller?.frame.contains(location) == true {
                        self.action()
                    }
                    return event
                }
            }
        }

        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
