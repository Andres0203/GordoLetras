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
        private var reloadListener: NSObjectProtocol?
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
            guard let window else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window, self.split == nil else { return }
                self.attach()
            }
        }

        private func attach() {
            guard window != nil else { return }
            var parent = superview
            while let current = parent, !(current is NSSplitView) { parent = current.superview }
            guard let split = parent as? NSSplitView, split.subviews.count > 1 else { return }
            self.split = split
            initial = offsets(split)
            if let saved = UserDefaults.standard.array(forKey: key) as? [Double] { restore(saved) }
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
            reloadListener = NotificationCenter.default.addObserver(forName: WorkspaceSplit.reload, object: nil,
                                                                    queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.restore(UserDefaults.standard.array(forKey: self.key) as? [Double] ?? self.initial)
                }
            }
        }

        private func offsets(_ split: NSSplitView) -> [Double] {
            split.subviews.dropLast().map { offset(of: $0, in: split) }
        }

        private func offset(of view: NSView, in split: NSSplitView) -> Double {
            Double(split.isVertical ? view.frame.maxX : view.frame.maxY).rounded()
        }

        private func restore(_ values: [Double]) {
            guard let split, values.count == split.subviews.count - 1, values.allSatisfy(\.isFinite) else { return }
            restoring = true
            for (index, value) in values.enumerated() where offset(of: split.subviews[index], in: split) != value {
                split.setPosition(CGFloat(value), ofDividerAt: index)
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
            if let reloadListener { NotificationCenter.default.removeObserver(reloadListener) }
            listener = nil
            resetListener = nil
            reloadListener = nil
            split = nil
        }

        deinit {
            if let listener { NotificationCenter.default.removeObserver(listener) }
            if let resetListener { NotificationCenter.default.removeObserver(resetListener) }
            if let reloadListener { NotificationCenter.default.removeObserver(reloadListener) }
        }
    }
}

struct WindowFramePersistence: NSViewRepresentable {
    let name: String
    var onAttach: (NSWindow) -> Void = { _ in }

    func makeNSView(context: Context) -> Probe { Probe(name: name, onAttach: onAttach) }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        let name: String
        let onAttach: (NSWindow) -> Void
        init(name: String, onAttach: @escaping (NSWindow) -> Void) {
            self.name = name
            self.onAttach = onAttach
            super.init(frame: .zero)
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                window.level = .floating
                window.isOpaque = false
                window.backgroundColor = .clear
                window.hidesOnDeactivate = true
                window.setFrameUsingName(self.name)
                window.setFrameAutosaveName(self.name)
                self.onAttach(window)
            }
        }
    }
}
