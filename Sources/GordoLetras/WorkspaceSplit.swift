import AppKit
import GordoCore
import SwiftUI

/// macOS 26.0 can abort when nested SwiftUI split views invalidate their AppKit
/// hosting constraints during window sizing. The compatibility layout supplies
/// explicit pane frames while keeping the native List and editor inside them.
struct WorkspaceSplit: View {
    struct Pane: Identifiable {
        let id: String
        let minimum: CGFloat
        let ideal: CGFloat
        let maximum: CGFloat
        let content: AnyView

        init<Content: View>(_ id: String, minimum: CGFloat, ideal: CGFloat, maximum: CGFloat = .infinity,
                            @ViewBuilder content: () -> Content) {
            self.id = id
            self.minimum = minimum
            self.ideal = ideal
            self.maximum = maximum
            self.content = AnyView(content())
        }
    }

    let axis: Axis
    let key: String
    let flexible: String
    let panes: [Pane]

    /// Where the pane sizes are kept, native and compatible.
    nonisolated static let storageKeys = ["studio.edit.columns", "studio.edit.timeline", "studio.focus.columns",
                              "studio.focus.timeline", "studio.live.columns", "studio.live.timeline"]
        .flatMap { [$0, $0 + ".sizes"] }
    /// Sent after opening a session: take the stored sizes again.
    static let reload = Notification.Name("GordoLetras.reloadWorkspaceLayout")

    static var usesCompatibilityLayout: Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return (version.majorVersion == 26 && version.minorVersion == 0)
            || UserDefaults.standard.bool(forKey: "workspaceCompatibleLayout")
    }

    var body: some View {
        if Self.usesCompatibilityLayout {
            CompatibleSplit(axis: axis, key: key, flexible: flexible, panes: panes).id(key)
        } else if axis == .horizontal {
            HSplitView { nativePanes }
        } else {
            VSplitView { nativePanes }
        }
    }

    @ViewBuilder
    private var nativePanes: some View {
        ForEach(panes) { pane in
            pane.content.background {
                if pane.id == flexible { SplitPersistence(key: key).id(key) }
            }
        }
    }
}

private struct CompatibleSplit: View {
    let axis: Axis
    let key: String
    let flexible: String
    let panes: [WorkspaceSplit.Pane]
    /// Sizes chosen by dragging, by pane, so hiding a panel does not lose the rest.
    @State private var chosen: [String: Double] = [:]
    @State private var drag: (divider: Int, distance: CGFloat)?

    private let dividerSize: CGFloat = 8
    private var storageKey: String { key + ".sizes" }

    var body: some View {
        GeometryReader { geometry in
            let extent = axis == .horizontal ? geometry.size.width : geometry.size.height
            let sizes = paneSizes(in: extent)
            let layout = axis == .horizontal
                ? AnyLayout(HStackLayout(spacing: 0))
                : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ForEach(panes) { pane in
                    if let index = panes.firstIndex(where: { $0.id == pane.id }) {
                        pane.content
                            .frame(width: axis == .horizontal ? CGFloat(sizes[index]) : geometry.size.width,
                                   height: axis == .vertical ? CGFloat(sizes[index]) : geometry.size.height)
                            .contentShape(Rectangle())
                            .clipped()
                        if index < panes.count - 1 { divider(at: index, extent: extent) }
                    }
                }
            }
        }
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: WorkspaceSplit.reload)) { _ in load() }
        .onReceive(NotificationCenter.default.publisher(for: SplitPersistence.Probe.reset)) { _ in
            chosen = [:]
            UserDefaults.standard.removeObject(forKey: storageKey)
        }
    }

    private func load() {
        chosen = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: Double] ?? [:]
    }

    private var limits: [PaneLayout.Pane] {
        panes.map { PaneLayout.Pane(minimum: Double($0.minimum), ideal: Double($0.ideal),
                                    maximum: Double($0.maximum), chosen: chosen[$0.id]) }
    }

    private func paneSizes(in extent: CGFloat) -> [Double] {
        let limits = limits
        let sizes = PaneLayout.sizes(limits, flexible: panes.firstIndex { $0.id == flexible } ?? 0,
                                     available: Double(extent - CGFloat(max(0, panes.count - 1)) * dividerSize))
        guard let drag else { return sizes }
        return PaneLayout.moving(sizes, of: limits, divider: drag.divider, by: Double(drag.distance))
    }

    private func divider(at index: Int, extent: CGFloat) -> some View {
        PaneDivider(axis: axis) { distance, ended in
            drag = (index, distance)
            guard ended else { return }
            let sizes = paneSizes(in: extent)
            for (pane, size) in zip(panes, sizes) where pane.id != flexible { chosen[pane.id] = size }
            drag = nil
            UserDefaults.standard.set(chosen, forKey: storageKey)
        }
        .frame(width: axis == .horizontal ? dividerSize : nil, height: axis == .vertical ? dividerSize : nil)
        .zIndex(1)
    }
}

/// An AppKit handle: it shows the resize cursor and receives the drag even next to
/// native lists and text views. `drag` gets the distance from where it started.
struct PaneDivider: NSViewRepresentable {
    let axis: Axis
    let drag: (CGFloat, _ ended: Bool) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }

    func updateNSView(_ view: Handle, context: Context) {
        view.axis = axis
        view.drag = drag
    }

    final class Handle: NSView {
        var axis = Axis.horizontal { didSet { needsDisplay = true } }
        var drag: (CGFloat, Bool) -> Void = { _, _ in }
        private var origin: NSPoint?

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: axis == .horizontal ? .resizeLeftRight : .resizeUpDown)
        }

        override func draw(_ dirtyRect: NSRect) {
            let horizontal = axis == .horizontal
            NSColor.separatorColor.setFill()
            NSRect(x: horizontal ? bounds.midX - 0.5 : 0, y: horizontal ? 0 : bounds.midY - 0.5,
                   width: horizontal ? 1 : bounds.width, height: horizontal ? bounds.height : 1).fill()
            NSColor.tertiaryLabelColor.setFill()
            let grip = NSRect(x: bounds.midX - (horizontal ? 2 : 18), y: bounds.midY - (horizontal ? 18 : 2),
                              width: horizontal ? 4 : 36, height: horizontal ? 36 : 4)
            NSBezierPath(roundedRect: grip, xRadius: 2, yRadius: 2).fill()
        }

        override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }
        override func mouseDragged(with event: NSEvent) { report(event, ended: false) }
        override func mouseUp(with event: NSEvent) {
            report(event, ended: true)
            origin = nil
        }

        private func report(_ event: NSEvent, ended: Bool) {
            guard let origin else { return }
            let point = event.locationInWindow
            // Window coordinates grow upwards; panes are laid out downwards.
            drag(axis == .horizontal ? point.x - origin.x : origin.y - point.y, ended)
        }

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .splitter }
        override func accessibilityLabel() -> String? { "Ajustar tamaño de paneles" }
    }
}
