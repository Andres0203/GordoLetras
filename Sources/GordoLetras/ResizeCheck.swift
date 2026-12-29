import AppKit
import SwiftUI

/// `--check-resizing`: drives the real app in CI with mouse and key events. It
/// resizes the operator window, drags the pane dividers and types into a field.
enum ResizeCheck {
    static let layoutKeys = ["studio.edit.columns", "studio.edit.timeline", "studio.live.columns", "studio.live.timeline"]

    @MainActor
    static func schedule() {
        for key in layoutKeys {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults.standard.removeObject(forKey: key + ".sizes")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("FAIL: check timed out"); exit(1) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Task { @MainActor in await run() } }
    }

    @MainActor
    private static func run() async {
        let live = UserDefaults.standard.string(forKey: "workspaceMode") != "Edit"
        let label = "\(live ? "Live" : "Edit"), compatible \(WorkspaceSplit.usesCompatibilityLayout)"
        NSApp.activate(ignoringOtherApps: true)
        var found: NSWindow?
        for _ in 0..<50 where found == nil {
            found = NSApp.windows.first { $0.title == "GordoLetras" && $0.isVisible }
            if found == nil { await pause(0.2) }
        }
        guard let window = found else {
            print("FAIL: no operator window in \(label): \(NSApp.windows.map(\.title))")
            exit(1)
        }
        window.makeKeyAndOrderFront(nil)
        var failures: [String] = []

        func resize(_ width: CGFloat, _ height: CGFloat) async {
            var frame = window.frameRect(forContentRect: CGRect(x: 0, y: 0, width: width, height: height))
            frame.origin = CGPoint(x: 0, y: 0)
            window.setFrame(frame, display: true)
            await pause()
        }
        /// The setlist is the leftmost table; its box follows both dividers.
        func setlist() -> CGRect {
            func tables(_ view: NSView) -> [NSView] {
                (view is NSTableView ? [view] : []) + view.subviews.flatMap(tables)
            }
            guard let content = window.contentView,
                  let scroll = tables(content).compactMap(\.enclosingScrollView)
                    .min(by: { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX })
            else { return .zero }
            return scroll.convert(scroll.bounds, to: nil)
        }
        /// Where the operator would grab: native split views and our own handles.
        func dividers() -> [(vertical: Bool, point: CGPoint)] {
            func find(_ view: NSView) -> [(Bool, CGPoint)] {
                var found: [(Bool, CGPoint)] = []
                if let split = view as? NSSplitView {
                    for pane in split.subviews.dropLast() {
                        let half = split.dividerThickness / 2
                        let point = split.isVertical
                            ? CGPoint(x: pane.frame.maxX + half, y: split.bounds.midY)
                            : CGPoint(x: split.bounds.midX, y: pane.frame.maxY + half)
                        found.append((split.isVertical, split.convert(point, to: nil)))
                    }
                } else if let handle = view as? PaneDivider.Handle {
                    found.append((handle.axis == .horizontal,
                                  handle.convert(CGPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: nil)))
                }
                return found + view.subviews.flatMap(find)
            }
            // Collapsed splits inside AppKit report dividers on the very edge.
            guard let content = window.contentView else { return [] }
            return find(content).filter { content.frame.insetBy(dx: 10, dy: 10).contains($0.1) }
        }
        func drag(from start: CGPoint, by delta: CGSize) async {
            func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                   timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                   clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
            }
            let end = CGPoint(x: start.x + delta.width, y: start.y + delta.height)
            let middle = CGPoint(x: start.x + delta.width / 2, y: start.y + delta.height / 2)
            // Queued first: a native split view tracks the drag inside its mouseDown.
            for next in [event(.leftMouseDragged, middle), event(.leftMouseDragged, end), event(.leftMouseUp, end)] {
                NSApp.postEvent(next, atStart: false)
            }
            window.sendEvent(event(.leftMouseDown, start))
            await pause()
        }
        func expect(_ condition: Bool, _ what: String) {
            print("\(condition ? "ok  " : "FAIL") \(label): \(what)")
            if !condition { failures.append(what) }
        }

        await resize(1040, 675)
        print("window \(window.frame.size) content \(window.contentView?.frame.size ?? .zero) "
              + "min \(window.contentMinSize) max \(window.contentMaxSize) setlist \(setlist())")
        expect(window.styleMask.contains(.resizable), "the window is resizable")
        expect(setlist().width > 0, "the setlist table is there")

        let columns = setlist()
        print("dividers \(dividers().map { "\($0.vertical ? "column" : "row") \(Int($0.point.x)),\(Int($0.point.y))" })")
        // The leftmost column divider bounds the setlist; the lowest row divider, the timeline.
        if let column = dividers().filter(\.vertical).min(by: { $0.point.x < $1.point.x }) {
            // Narrower: a native setlist may already be at its widest.
            await drag(from: column.point, by: CGSize(width: -50, height: 0))
        }
        expect(setlist().width < columns.width - 30, "setlist divider drag \(columns.width) -> \(setlist().width)")

        let rows = setlist()
        if let row = dividers().filter({ !$0.vertical }).min(by: { $0.point.y < $1.point.y }) {
            await drag(from: row.point, by: CGSize(width: 0, height: 60))
        }
        expect(setlist().height < rows.height - 40, "timeline divider drag \(rows.height) -> \(setlist().height)")

        let chosen = setlist()
        await resize(1300, 760)
        let grown = setlist()
        expect(window.contentView.map { $0.frame.width > 1200 } == true, "the window grows: \(window.frame.size)")
        // Native split views share the space their own way; ours keeps the chosen sizes.
        if WorkspaceSplit.usesCompatibilityLayout {
            expect(abs(grown.width - chosen.width) < 3, "the setlist keeps its width \(chosen.width) -> \(grown.width)")
        }
        expect(grown.height > chosen.height + 60, "the main area takes the height \(chosen.height) -> \(grown.height)")
        await resize(900, 620)
        expect(window.contentView.map { $0.frame.width < 960 } == true, "the window shrinks: \(window.frame.size)")
        await resize(1040, 675)

        // Typing must reach a text field: the stage keys may not swallow it.
        if let content = window.contentView {
            let field = NSTextField(frame: CGRect(x: 300, y: 300, width: 200, height: 24))
            content.addSubview(field)
            window.makeFirstResponder(field)
            await pause()
            for (characters, code) in [("a", 0), (" ", 49), ("b", 11), ("\u{F702}", 123), ("c", 8)] {
                let flags: NSEvent.ModifierFlags = code == 123 ? [.numericPad, .function] : []
                NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: characters, charactersIgnoringModifiers: characters,
                    isARepeat: false, keyCode: UInt16(code))!)
                await pause(0.15)
            }
            let typed = field.currentEditor()?.string ?? field.stringValue
            expect(typed == "a cb", "typing with space and arrows gives «\(typed)»")
            field.removeFromSuperview()
        }
        print(failures.isEmpty ? "resize check passed: \(label)" : "resize check FAILED: \(label)")
        exit(failures.isEmpty ? 0 : 1)
    }

    @MainActor
    private static func pause(_ seconds: Double = 0.4) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
