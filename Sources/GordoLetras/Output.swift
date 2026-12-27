import SwiftUI
import AppKit
import CoreVideo
import GordoAudio
import GordoCore
import QuartzCore

/// Borderless black window covering one display. Text is drawn by Core Animation
/// and updated from that display's refresh cycle.
@MainActor
final class OutputController {
    private let show: ShowController
    private var window: OutputWindow?
    private let view = OutputView()
    private var link: DisplayLink?
    private(set) var appliedUpdates = 0
    /// Diagnostic hook: state and how far ahead of "now" the display link placed it.
    var onUpdate: ((RenderState, _ target: Double, _ lead: Double) -> Void)?

    var standbyImage: CGImage? { didSet { view.standbyImage = standbyImage } }
    var appearance = DisplayAppearance() { didSet { view.displayAppearance = appearance } }
    var onEscape: () -> Void = {}
    var offset = 0.0 { didSet { link?.offset = offset } }
    var showTimecode = false {
        didSet {
            view.showTimecode = showTimecode
            link?.includeTimecode = showTimecode
        }
    }

    init(show: ShowController) { self.show = show }

    func present(on screen: NSScreen) {
        let window = self.window ?? OutputWindow(view: view)
        self.window = window
        window.onEscape = { [weak self] in self?.onEscape() }
        window.setFrame(screen.frame, display: true)
        view.scale = screen.backingScaleFactor
        // Do not steal keyboard focus from the operator window.
        window.orderFrontRegardless()

        link?.stop()
        guard let display = screen.displayID else { return }
        link = DisplayLink(display: display, show: show, offset: offset,
                           includeTimecode: showTimecode) { [weak self] state, target, lead in
            MainActor.assumeIsolated {
                self?.apply(state, target: target)
                self?.onUpdate?(state, target, lead)
            }
        }
    }

    func hide() {
        link?.stop()
        link = nil
        window?.orderOut(nil)
    }

    private func apply(_ state: RenderState, target: Double) {
        view.apply(state)
        appliedUpdates += 1
        let late = HostClock.now() - target
        if late > 0 {
            show.note("late", String(format: "update committed %.1f ms after target", late * 1000),
                      at: HostClock.now())
        }
        show.presented(state, at: target + offset)
    }
}

final class OutputWindow: NSWindow {
    var onEscape: () -> Void = {}

    convenience init(view: NSView) {
        self.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        backgroundColor = .black
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        animationBehavior = .none
        contentView = view
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
    /// AppKit would otherwise move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class OutputView: NSView {
    var displayAppearance = DisplayAppearance() { didSet { needsLayout = true } }
    private let standby = CALayer()
    private let cueImage = CALayer()
    private var imageData: Data?
    var standbyImage: CGImage? {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            standby.contents = standbyImage
            CATransaction.commit()
        }
    }
    private let phrase = CATextLayer()
    private let cue = CATextLayer()
    private var style = LineStyle()
    private var text = ""
    private let timecode = CATextLayer()
    var scale: CGFloat = 2 { didSet { phrase.contentsScale = scale; timecode.contentsScale = scale; cue.contentsScale = scale; needsLayout = true } }
    var showTimecode = false { didSet { timecode.isHidden = !showTimecode || !allowsTimecode } }
    private var allowsTimecode = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        standby.contentsGravity = .resizeAspect
        standby.isHidden = true
        layer?.addSublayer(standby)
        cueImage.contentsGravity = .resizeAspect
        cueImage.isHidden = true
        layer?.addSublayer(cueImage)
        for text in [phrase, timecode, cue] {
            text.alignmentMode = .center
            text.isWrapped = true
            text.foregroundColor = NSColor.white.cgColor
            layer?.addSublayer(text)
        }
        timecode.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        timecode.isHidden = true
        cue.isHidden = true
        cue.foregroundColor = NSColor.systemYellow.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size = bounds.size
        standby.frame = bounds
        cueImage.frame = bounds
        phrase.frame = StageText.box(in: size, appearance: displayAppearance)
        updatePhrase()
        cue.fontSize = size.height / 32
        cue.isWrapped = false
        cue.truncationMode = .end
        cue.frame = CGRect(x: size.width * 0.05, y: size.height * 0.08,
                           width: size.width * 0.9, height: size.height * 0.05)
        timecode.fontSize = size.height / 24
        timecode.frame = CGRect(x: 0, y: size.height * 0.01, width: size.width, height: size.height / 16)
        CATransaction.commit()
    }

    private func updatePhrase() {
        phrase.string = StageText.attributed(text, style: style,
                                             size: StageText.fittedSize(text, style: style, stage: bounds.size, appearance: displayAppearance))
    }

    func apply(_ state: RenderState) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        allowsTimecode = state.allowsTimecode
        standby.isHidden = !state.showsStandby
        layer?.backgroundColor = (state.fullBlack || state.showsStandby ? NSColor.black : displayAppearance.backgroundColor).cgColor
        phrase.isHidden = !state.showsLyrics
        if state.cueImage != imageData {
            imageData = state.cueImage
            cueImage.contents = CueImage.decode(imageData)
        }
        cueImage.isHidden = !state.showsCue || state.cueImage == nil
        let hasText = (state.showsLyrics && !state.text.isEmpty) || (displayAppearance.showsDirections && !state.cueText.isEmpty)
        cueImage.opacity = hasText ? Float(CueImage.opacityBehindText) : 1
        cue.isHidden = !state.showsCue || !displayAppearance.showsDirections || state.cueText.isEmpty
        cue.string = state.cueText
        timecode.isHidden = !showTimecode || !allowsTimecode
        if state.text != text || state.style != style {
            text = state.text
            style = state.style
            updatePhrase()
        }
        timecode.string = state.timecode
        CATransaction.commit()
        CATransaction.flush()
    }
}

/// CVDisplayLink (available on macOS 13). Evaluates the show at the predicted
/// presentation time and forwards only the changes to the main thread.
final class DisplayLink: @unchecked Sendable {
    private var link: CVDisplayLink?
    private let lock = NSLock()
    private var last: RenderState?
    private var lastKey = ""
    private var _offset: Double
    private var _includeTimecode: Bool
    private var stopped = false
    private var clock = PresentationClock() // display link thread only

    var offset: Double {
        get { lock.lock(); defer { lock.unlock() }; return _offset }
        set { lock.lock(); _offset = newValue; lock.unlock() }
    }
    var includeTimecode: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _includeTimecode }
        set { lock.lock(); _includeTimecode = newValue; lastKey = ""; lock.unlock() }
    }

    init(display: CGDirectDisplayID, show: ShowController, offset: Double, includeTimecode: Bool,
         onChange: @escaping (RenderState, _ target: Double, _ lead: Double) -> Void) {
        _offset = offset
        _includeTimecode = includeTimecode
        CVDisplayLinkCreateWithCGDisplay(display, &link)
        guard let link else { return }
        CVDisplayLinkSetOutputHandler(link) { [weak self] _, _, output, _, _ in
            guard let self else { return kCVReturnSuccess }
            let now = HostClock.now()
            let valid = output.pointee.flags & UInt64(CVTimeStampFlags.hostTimeValid.rawValue) != 0
            let rejectedBefore = self.clock.rejected
            let target = self.clock.target(
                reported: valid ? HostClock.seconds(output.pointee.hostTime) : nil, now: now)
            let lead = target - now
            let rejected = self.clock.rejected
            if rejected != rejectedBefore, rejected <= 10 || rejected % 600 == 0 {
                show.note("display", "implausible presentation time replaced (total \(rejected))", at: now)
            }
            // The offset is the latency of the display chain: render that far ahead.
            let state = show.render(at: target + self.offset)
            let key = state.outputKey(includingTimecode: self.includeTimecode)
            self.lock.lock()
            let changed = key != self.lastKey
            self.lastKey = key
            self.lock.unlock()
            if changed {
                DispatchQueue.main.async {
                    if !self.stopped { onChange(state, target, lead) }
                }
            }
            return kCVReturnSuccess
        }
        CVDisplayLinkStart(link)
    }

    /// Call on the main thread.
    func stop() {
        stopped = true
        if let link { CVDisplayLinkStop(link) }
        link = nil
    }
}
