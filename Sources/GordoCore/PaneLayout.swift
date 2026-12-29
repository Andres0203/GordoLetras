/// Sizes of the panes along one axis of a split workspace. One pane is flexible:
/// it takes what the others leave, so that resizing the window grows that one.
public enum PaneLayout {
    public struct Pane: Equatable, Sendable {
        public var minimum: Double
        public var ideal: Double
        public var maximum: Double
        /// The size the operator chose by dragging, if any.
        public var chosen: Double?

        public init(minimum: Double, ideal: Double, maximum: Double = .infinity, chosen: Double? = nil) {
            self.minimum = minimum
            self.ideal = ideal
            self.maximum = maximum
            self.chosen = chosen
        }

        func clamp(_ size: Double) -> Double { min(maximum, max(minimum, size)) }
    }

    /// `available` excludes the dividers.
    public static func sizes(_ panes: [Pane], flexible: Int, available: Double) -> [Double] {
        let available = max(0, available)
        let smallest = panes.reduce(0) { $0 + $1.minimum }
        guard panes.indices.contains(flexible), available >= smallest else {
            return smallest > 0 ? panes.map { $0.minimum * available / smallest } : panes.map { _ in 0 }
        }
        var sizes = panes.map { pane in
            pane.clamp(pane.chosen.flatMap { $0.isFinite ? $0 : nil } ?? pane.ideal)
        }
        sizes[flexible] = 0
        var rest = available - sizes.reduce(0, +)
        // Too little room left: the side panes give way, the last one first.
        for index in panes.indices.reversed() where index != flexible && rest < panes[flexible].minimum {
            let given = min(sizes[index] - panes[index].minimum, panes[flexible].minimum - rest)
            sizes[index] -= given
            rest += given
        }
        sizes[flexible] = min(rest, panes[flexible].maximum)
        return sizes
    }

    /// Moves the divider after pane `index` by `distance`, within both neighbours' limits.
    public static func moving(_ sizes: [Double], of panes: [Pane], divider index: Int, by distance: Double) -> [Double] {
        guard sizes.count == panes.count, index >= 0, index + 1 < sizes.count else { return sizes }
        let next = index + 1
        let lowest = max(panes[index].minimum - sizes[index], sizes[next] - panes[next].maximum)
        let highest = min(panes[index].maximum - sizes[index], sizes[next] - panes[next].minimum)
        guard lowest <= highest, distance.isFinite else { return sizes }
        let change = min(highest, max(lowest, distance))
        var result = sizes
        result[index] += change
        result[next] -= change
        return result
    }
}
