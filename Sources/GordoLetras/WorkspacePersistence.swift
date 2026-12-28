import AppKit
import SwiftUI

/// Restores the actual native divider positions after SwiftUI installs its split view.
struct SplitPersistence: NSViewRepresentable {
    let key: String

    func makeNSView(context: Context) -> Probe { Probe(key: key) }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        static let reset = Notification.Name("GordoLetras.resetWorkspaceLayout")
        let key: String
        private weak var split: NSSplitView?
        private var listener: NSObjectProtocol?
        private var resetListener: NSObjectProtocol?
        private var restoring = false
        private var initial: [Double] = []

        init(key: String) {
            self.key = key
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }

        private func attach() {
            guard window != nil else { return }
            var parent = superview
            while let current = parent, !(current is NSSplitView) { parent = current.superview }
            guard let split = parent as? NSSplitView, split.subviews.count > 1 else { return }
            self.split = split
            initial = offsets(split)
            restore(UserDefaults.standard.array(forKey: key) as? [Double] ?? initial)
            listener = NotificationCenter.default.addObserver(forName: NSSplitView.didResizeSubviewsNotification,
                                                               object: split, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.save() }
            }
            resetListener = NotificationCenter.default.addObserver(forName: Self.reset, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.restore(self.initial)
                }
            }
        }

        private func offsets(_ split: NSSplitView) -> [Double] {
            split.subviews.dropLast().map { Double(split.isVertical ? $0.frame.maxX : $0.frame.maxY).rounded() }
        }

        private func restore(_ values: [Double]) {
            guard let split, values.count == split.subviews.count - 1 else { return }
            restoring = true
            for (index, offset) in values.enumerated() {
                split.setPosition(CGFloat(offset), ofDividerAt: index)
            }
            restoring = false
        }

        private func save() {
            guard let split, !restoring, NSEvent.pressedMouseButtons != 0 else { return }
            let values = offsets(split)
            guard (UserDefaults.standard.array(forKey: key) as? [Double]) != values else { return }
            UserDefaults.standard.set(values, forKey: key)
        }

        private func detach() {
            if let listener { NotificationCenter.default.removeObserver(listener) }
            if let resetListener { NotificationCenter.default.removeObserver(resetListener) }
            listener = nil
            resetListener = nil
            split = nil
        }

        deinit {
            if let listener { NotificationCenter.default.removeObserver(listener) }
            if let resetListener { NotificationCenter.default.removeObserver(resetListener) }
        }
    }
}

struct WindowFramePersistence: NSViewRepresentable {
    let name: String

    func makeNSView(context: Context) -> Probe { Probe(name: name) }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        let name: String
        init(name: String) {
            self.name = name
            super.init(frame: .zero)
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.level = .floating
            window.hidesOnDeactivate = true
            window.setFrameUsingName(name)
            window.setFrameAutosaveName(name)
        }
    }
}
