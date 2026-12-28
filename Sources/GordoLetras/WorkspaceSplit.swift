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
    @State private var dividerPositions: [Double]?
    @GestureState private var drag: DividerDrag?
    @Namespace private var coordinates

    private struct DividerDrag {
        let index: Int
        let distance: CGFloat
    }

    private let dividerSize: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            let extent = axis == .horizontal ? geometry.size.width : geometry.size.height
            let widths = paneSizes(in: extent)
            let layout = axis == .horizontal
                ? AnyLayout(HStackLayout(spacing: 0))
                : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ForEach(panes) { pane in
                    if let index = panes.firstIndex(where: { $0.id == pane.id }) {
                        pane.content
                            .frame(width: axis == .horizontal ? widths[index] : geometry.size.width,
                                   height: axis == .vertical ? widths[index] : geometry.size.height)
                            .clipped()
                        if index < panes.count - 1 { divider(at: index, extent: extent) }
                    }
                }
            }
            .coordinateSpace(name: coordinates)
        }
        .onAppear { dividerPositions = UserDefaults.standard.array(forKey: key) as? [Double] }
        .onReceive(NotificationCenter.default.publisher(for: SplitPersistence.Probe.reset)) { _ in
            dividerPositions = nil
        }
    }

    private func paneSizes(in extent: CGFloat, moving: DividerDrag? = nil) -> [CGFloat] {
        let available = max(0, extent - CGFloat(max(0, panes.count - 1)) * dividerSize)
        let totalMinimum = panes.reduce(0) { $0 + $1.minimum }
        if available < totalMinimum { return panes.map { $0.minimum * available / totalMinimum } }

        var sizes = panes.map(\.ideal)
        if let positions = dividerPositions, positions.count == panes.count - 1, positions.allSatisfy(\.isFinite) {
            var previous: CGFloat = 0
            for (index, position) in positions.enumerated() {
                let offset = CGFloat(position)
                sizes[index] = offset - previous
                previous = offset + dividerSize
            }
            sizes[sizes.count - 1] = extent - previous
        }
        for (index, pane) in panes.enumerated() {
            sizes[index] = min(pane.maximum, max(pane.minimum, sizes[index]))
        }

        // Give spare space to the main pane before resizing side panels.
        let fillOrder = panes.indices.filter { panes[$0].id == flexible }
            + panes.indices.filter { panes[$0].id != flexible }
        var remaining = available - sizes.reduce(0, +)
        for index in fillOrder {
            let change = min(panes[index].maximum - sizes[index], max(panes[index].minimum - sizes[index], remaining))
            sizes[index] += change
            remaining -= change
        }
        if let movement = moving ?? drag {
            let left = movement.index
            let right = left + 1
            let smallest = max(panes[left].minimum - sizes[left], sizes[right] - panes[right].maximum)
            let largest = min(panes[left].maximum - sizes[left], sizes[right] - panes[right].minimum)
            let change = min(largest, max(smallest, movement.distance))
            sizes[left] += change
            sizes[right] -= change
        }
        return sizes
    }

    private func divider(at index: Int, extent: CGFloat) -> some View {
        Rectangle().fill(.quaternary)
            .frame(width: axis == .horizontal ? 1 : nil, height: axis == .vertical ? 1 : nil)
            .frame(width: axis == .horizontal ? dividerSize : nil, height: axis == .vertical ? dividerSize : nil)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinates))
                .updating($drag) { value, state, _ in
                    state = DividerDrag(index: index, distance: translation(value))
                }
                .onEnded { value in
                    let widths = paneSizes(in: extent, moving: DividerDrag(index: index, distance: translation(value)))
                    var offset: CGFloat = 0
                    let positions = widths.dropLast().map { width in
                        offset += width + dividerSize
                        return Double(offset - dividerSize)
                    }
                    dividerPositions = positions
                    UserDefaults.standard.set(positions, forKey: key)
                })
            .accessibilityLabel("Ajustar tamaño de paneles")
    }

    private func translation(_ value: DragGesture.Value) -> CGFloat {
        axis == .horizontal ? value.translation.width : value.translation.height
    }
}
