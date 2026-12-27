import Foundation

/// Undo/redo stacks. Consecutive edits with the same key within `window`
/// seconds (typing, dragging a colour) count as a single step.
public struct EditHistory<State: Equatable> {
    public private(set) var previous: [State] = []
    public private(set) var next: [State] = []
    private var lastKey: String?
    private var lastTime = 0.0
    private let limit: Int
    private let window: Double

    public init(limit: Int = 100, window: Double = 1.5) {
        self.limit = limit
        self.window = window
    }

    /// `old` is the state before the edit that has just happened.
    public mutating func record(_ old: State, key: String?, at time: Double) {
        next.removeAll()
        let continues = key != nil && key == lastKey && time - lastTime < window && !previous.isEmpty
        lastKey = key
        lastTime = time
        guard !continues else { return }
        previous.append(old)
        if previous.count > limit { previous.removeFirst() }
    }

    public mutating func undo(from current: State) -> State? {
        guard let value = previous.popLast() else { return nil }
        next.append(current)
        lastKey = nil
        return value
    }

    public mutating func redo(from current: State) -> State? {
        guard let value = next.popLast() else { return nil }
        previous.append(current)
        lastKey = nil
        return value
    }

    /// The next edit starts its own step.
    public mutating func breakGroup() { lastKey = nil }
}

public extension Array where Element == SongLine {
    /// Key shared by edits that continue each other: typing in one phrase, or
    /// dragging the colour or size of the same phrases. Nil for discrete edits.
    func editKey(from old: [SongLine]) -> String? {
        guard count == old.count else { return nil }
        let changed = indices.filter { self[$0] != old[$0] }
        guard let first = changed.first else { return nil }
        if changed.count == 1, self[first].text != old[first].text,
           self[first].time == old[first].time, self[first].style == old[first].style {
            return "text-\(first)"
        }
        for i in changed {
            guard self[i].text == old[i].text, self[i].time == old[i].time else { return nil }
        }
        var colour = old[first].style, size = old[first].style
        colour.rgb = self[first].style.rgb
        size.size = self[first].style.size
        let lines = changed.map(String.init).joined(separator: ",")
        if colour == self[first].style { return "colour-\(lines)" }
        if size == self[first].style { return "size-\(lines)" }
        return nil
    }
}
