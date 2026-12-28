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
    var onProgramState: (RenderState?) -> Void = { _ in }

    var standbyImage: CGImage? { didSet { view.standbyImage = standbyImage } }
    private var lastAppliedState: RenderState?
    var appearance = DisplayAppearance() { didSet { refreshAppearance() } }
    var songAppearances: [UUID: DisplayAppearance] = [:] { didSet { refreshAppearance() } }
    var clockText = "" { didSet { view.clockText = clockText } }
    var clockAppearance = ClockAppearance() { didSet { view.clockAppearance = clockAppearance } }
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
        link?.stop()
        link = nil
        guard let display = screen.displayID else { return }
        window.setFrame(screen.frame, display: true)
        view.scale = screen.backingScaleFactor
        // The first visible frame must use the current content, including Full Black.
        let current = show.render(at: HostClock.now() + offset)
        lastAppliedState = current
        updateAppearance(for: current)
        view.resetTransitions()
        view.apply(current)
        onProgramState(current)
        // Do not steal keyboard focus from the operator window.
        window.orderFrontRegardless()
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
        onProgramState(nil)
    }

    private func refreshAppearance() {
        guard let state = lastAppliedState else { return }
        updateAppearance(for: state)
        view.apply(state)
    }

    private func updateAppearance(for state: RenderState) {
        let settings = (state.songID.flatMap { songAppearances[$0] } ?? appearance)
            .reservingSecondarySpace(state.showsAdjacentPhrases && (!state.nextText.isEmpty || !state.previousText.isEmpty))
        if settings != view.displayAppearance {
            view.displayAppearance = settings
            view.layoutSubtreeIfNeeded()
        }
    }

    private func apply(_ state: RenderState, target: Double) {
        lastAppliedState = state
        updateAppearance(for: state)
        view.apply(state)
        onProgramState(state)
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
    var flushImmediately = true
    var displayAppearance = DisplayAppearance() { didSet { needsLayout = true } }
    private let standby = CALayer()
    private let triggerLayer = CALayer()
    private let triggerImage = CALayer()
    private let triggerText = CATextLayer()
    private var trigger: StageTrigger?

    private var stageContent: CGRect { StageText.content(in: bounds, appearance: displayAppearance) }
    private var triggerSpace: CGRect {
        guard trigger?.placement != .full else { return bounds }
        let content = stageContent
        return content.insetBy(dx: 0, dy: content.height * 0.13)
    }
    private var lyricRegion: CGRect { trigger?.layout(in: triggerSpace).lyrics ?? stageContent }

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
    private let nextPhrase = CATextLayer()
    private let previousPhrase = CATextLayer()
    private let header = CATextLayer()
    private let footer = CATextLayer()
    private let headerBackground = CALayer()
    private let footerBackground = CALayer()
    private let closingLine = CALayer()
    private let clock = CATextLayer()
    var clockText = "" {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clock.string = clockText
            clock.isHidden = !clockAllowed || clockText.isEmpty
            CATransaction.commit()
        }
    }
    var clockAppearance = ClockAppearance() { didSet { needsLayout = true } }
    private var clockAllowed = true
    private var phraseWasVisible = false
    private var outgoingPhrase: CATextLayer?
    private var previousPhraseIndex: Int?
    private var previousRevision: Int?
    private var previousLyricState = StageLyricState.normal
    private let cue = CATextLayer()
    private var style = LineStyle()
    private var runs: [LyricRun]?
    private var text = ""
    private let timecode = CATextLayer()
    var scale: CGFloat = 2 { didSet { phrase.contentsScale = scale; timecode.contentsScale = scale; cue.contentsScale = scale; nextPhrase.contentsScale = scale; clock.contentsScale = scale; needsLayout = true } }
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
        layer?.addSublayer(triggerLayer)
        triggerLayer.addSublayer(triggerImage)
        triggerLayer.addSublayer(triggerText)
        triggerLayer.isHidden = true
        triggerLayer.masksToBounds = true
        triggerImage.contentsGravity = .resizeAspect
        triggerText.isWrapped = true
        triggerText.alignmentMode = .center
        triggerText.foregroundColor = NSColor.white.cgColor
        for background in [headerBackground, footerBackground] {
            background.isHidden = true
            layer?.addSublayer(background)
        }
        for text in [phrase, timecode, cue, nextPhrase, previousPhrase, header, footer, clock] {
            text.alignmentMode = .center
            text.isWrapped = true
            text.foregroundColor = NSColor.white.cgColor
            layer?.addSublayer(text)
        }
        timecode.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        timecode.isHidden = true
        cue.isHidden = true
        clock.isHidden = true
        nextPhrase.isHidden = true
        nextPhrase.truncationMode = .end
        nextPhrase.masksToBounds = true
        previousPhrase.truncationMode = .end
        previousPhrase.masksToBounds = true
        previousPhrase.isHidden = true
        header.isHidden = true
        footer.isHidden = true
        closingLine.isHidden = true
        closingLine.backgroundColor = NSColor.white.cgColor
        layer?.addSublayer(closingLine)
        clock.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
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
        let region = lyricRegion
        let box = StageText.box(in: region.size, appearance: displayAppearance)
            .offsetBy(dx: region.minX, dy: region.minY)
        if let trigger {
            triggerLayer.frame = trigger.layout(in: triggerSpace).clip
            triggerImage.frame = triggerLayer.bounds
            let padding = triggerLayer.bounds.width * 0.05
            triggerText.frame = triggerLayer.bounds.insetBy(dx: padding, dy: triggerLayer.bounds.height * 0.10)
            triggerText.fontSize = max(1, min(triggerLayer.bounds.width / 18, triggerLayer.bounds.height / 5))
            triggerText.contentsScale = scale
        }
        phrase.frame = box
        let secondaryHeight = StageText.secondaryHeight(in: region.size, appearance: displayAppearance)
        nextPhrase.frame = CGRect(x: box.minX, y: box.minY - secondaryHeight, width: box.width, height: secondaryHeight)
        nextPhrase.fontSize = size.height / 32
        nextPhrase.foregroundColor = DisplayAppearance.color(displayAppearance.type.secondaryRGB).cgColor
        nextPhrase.opacity = Float(displayAppearance.type.secondaryOpacity) / 100
        switch displayAppearance.type.alignment {
        case .left: nextPhrase.alignmentMode = .left
        case .center: nextPhrase.alignmentMode = .center
        case .right: nextPhrase.alignmentMode = .right
        }
        previousPhrase.frame = CGRect(x: box.minX, y: box.maxY, width: box.width, height: secondaryHeight)
        previousPhrase.fontSize = nextPhrase.fontSize
        previousPhrase.foregroundColor = nextPhrase.foregroundColor
        previousPhrase.opacity = nextPhrase.opacity
        previousPhrase.alignmentMode = nextPhrase.alignmentMode
        previousPhrase.contentsScale = scale
        closingLine.frame = CGRect(x: box.midX - box.width / 4, y: box.midY, width: box.width / 2, height: 2)
        layoutRegion(header, background: headerBackground, profile: displayAppearance.stageHeader,
                     frame: CGRect(x: 0, y: stageContent.maxY, width: size.width, height: size.height - stageContent.maxY),
                     reservesClock: clockAppearance.visible && clockAppearance.top)
        layoutRegion(footer, background: footerBackground, profile: displayAppearance.stageFooter,
                     frame: CGRect(x: 0, y: 0, width: size.width, height: stageContent.minY),
                     reservesClock: clockAppearance.visible && !clockAppearance.top)
        let clockSize = size.height * CGFloat(clockAppearance.size) / 100
        clock.fontSize = clockSize
        clock.foregroundColor = DisplayAppearance.color(clockAppearance.rgb).cgColor
        let clockRegion = clockAppearance.top ? headerBackground.frame : footerBackground.frame
        let clockY = clockRegion.height > 0 ? clockRegion.midY - clockSize * 0.675
            : clockAppearance.top ? size.height - clockSize * 2 : size.height * 0.02
        clock.frame = CGRect(x: clockAppearance.right ? size.width * 0.65 : size.width * 0.05,
                             y: clockY, width: size.width * 0.30, height: clockSize * 1.35)
        clock.alignmentMode = clockAppearance.right ? .right : .left
        updatePhrase()
        cue.fontSize = size.height / 32
        cue.isWrapped = false
        cue.truncationMode = .end
        cue.frame = CGRect(x: size.width * 0.05, y: stageContent.minY + stageContent.height * 0.08,
                           width: size.width * 0.9, height: size.height * 0.05)
        timecode.fontSize = size.height / 24
        timecode.frame = CGRect(x: 0, y: stageContent.minY + stageContent.height * 0.01, width: size.width, height: size.height / 16)
        CATransaction.commit()
    }

    private func layoutRegion(_ layer: CATextLayer, background: CALayer, profile: StageRegion,
                              frame: CGRect, reservesClock: Bool) {
        background.frame = frame
        background.backgroundColor = DisplayAppearance.color(profile.background)
            .withAlphaComponent(CGFloat(min(100, max(0, profile.opacity))) / 100).cgColor
        let reserve = reservesClock ? frame.width * 0.35 : 0
        layer.frame = CGRect(x: frame.minX + (clockAppearance.right ? 0 : reserve),
                             y: frame.minY, width: frame.width - reserve, height: frame.height)
        layer.fontSize = max(1, frame.height * 0.45)
        layer.isWrapped = false
        layer.truncationMode = .end
        layer.contentsScale = scale
        layer.string = profile.text
        layer.foregroundColor = DisplayAppearance.color(profile.color).cgColor
    }

    func resetTransitions() {
        phrase.removeAllAnimations()
        outgoingPhrase?.removeFromSuperlayer()
        outgoingPhrase = nil
        phraseWasVisible = false
    }

    private func animatePhrase() {
        let typography = displayAppearance.type
        phrase.removeAnimation(forKey: "phraseTransition")
        outgoingPhrase?.removeFromSuperlayer()
        outgoingPhrase = nil
        switch typography.transition {
        case .cut:
            return
        case .fade, .vertical:
            let transition = CATransition()
            transition.type = typography.transition == .fade ? .fade : .push
            transition.subtype = .fromTop
            transition.duration = typography.duration
            phrase.add(transition, forKey: "phraseTransition")
        case .cylinder, .shiftFade, .shiftScale:
            var start = CATransform3DIdentity
            if typography.transition == .cylinder {
                start.m34 = -1 / max(200, phrase.bounds.height * 3)
                start = CATransform3DTranslate(start, 0, -phrase.bounds.height * 0.17, -25)
                start = CATransform3DRotate(start, .pi / 3, 1, 0, 0)
                start = CATransform3DScale(start, 0.82, 0.82, 1)
            } else {
                start = CATransform3DTranslate(start, 0, -phrase.bounds.height * 0.15, 0)
                if typography.transition == .shiftScale { start = CATransform3DScale(start, 0.85, 0.85, 1) }
            }
            let motion = CABasicAnimation(keyPath: "transform")
            motion.fromValue = NSValue(caTransform3D: start)
            motion.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = 0.0
            opacity.toValue = 1.0
            let group = CAAnimationGroup()
            group.duration = typography.duration
            motion.duration = group.duration
            opacity.duration = group.duration
            group.animations = [motion, opacity]
            if phraseWasVisible, !text.isEmpty {
                let outgoing = CATextLayer()
                outgoing.frame = phrase.frame
                outgoing.contentsScale = phrase.contentsScale
                outgoing.isWrapped = phrase.isWrapped
                outgoing.string = phrase.string
                layer?.insertSublayer(outgoing, below: phrase)
                outgoingPhrase = outgoing
                var exit = start
                exit.m42 = -start.m42
                if typography.transition == .cylinder {
                    exit = CATransform3DRotate(exit, -.pi * 2 / 3, 1, 0, 0)
                }
                let roll = CABasicAnimation(keyPath: "transform")
                roll.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
                roll.toValue = NSValue(caTransform3D: exit)
                roll.duration = group.duration
                let fadeOut = CABasicAnimation(keyPath: "opacity")
                fadeOut.fromValue = 1.0
                fadeOut.toValue = 0.0
                fadeOut.duration = group.duration
                let leaving = CAAnimationGroup()
                leaving.duration = group.duration
                leaving.animations = [roll, fadeOut]
                outgoing.opacity = 0
                outgoing.add(leaving, forKey: "outgoingPhrase")
                DispatchQueue.main.asyncAfter(deadline: .now() + group.duration) { [weak outgoing] in
                    outgoing?.removeFromSuperlayer()
                }
            }
            phrase.add(group, forKey: "phraseTransition")
        }
    }

    private func updatePhrase() {
        phrase.string = StageText.attributed(text, style: style,
                                             size: StageText.fittedSize(text, style: style, stage: lyricRegion.size, appearance: displayAppearance, runs: runs),
                                             appearance: displayAppearance, runs: runs)
    }

    func apply(_ state: RenderState) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if trigger != state.trigger {
            trigger = state.trigger
            triggerLayer.isHidden = trigger == nil
            triggerLayer.opacity = Float(max(0, min(100, trigger?.opacity ?? 100))) / 100
            triggerLayer.backgroundColor = DisplayAppearance.color(trigger?.backgroundRGB ?? 0).cgColor
            triggerImage.contents = CueImage.decode(trigger?.image)
            triggerText.string = trigger?.text
            needsLayout = true
            layoutSubtreeIfNeeded()
        }
        let replaced = trigger?.placement == .full
        allowsTimecode = state.allowsTimecode && !replaced
        standby.isHidden = !state.showsStandby
        layer?.backgroundColor = (state.fullBlack || state.showsStandby ? NSColor.black : displayAppearance.backgroundColor).cgColor
        let canShow = !replaced && state.showsLyrics
        let hasPhrase = canShow && (!state.visibleText.isEmpty || state.lyricState == .instrumental)
        let changed = state.phraseIndex != previousPhraseIndex || state.contentRevision != previousRevision
            || state.lyricState != previousLyricState
        if !canShow {
            resetTransitions()
        } else if changed && (phraseWasVisible || hasPhrase) {
            animatePhrase()
        }
        phraseWasVisible = hasPhrase
        previousPhraseIndex = state.phraseIndex
        previousRevision = state.contentRevision
        previousLyricState = state.lyricState
        phrase.isHidden = !hasPhrase
        closingLine.isHidden = !canShow || state.lyricState != .closingLine
        let adjacent = !replaced && state.showsAdjacentPhrases && displayAppearance.type.secondaryLines > 0
        nextPhrase.isHidden = !adjacent || state.nextText.isEmpty
        nextPhrase.string = state.nextText
        previousPhrase.isHidden = !adjacent || displayAppearance.type.previousPhrase != true || state.previousText.isEmpty
        previousPhrase.string = state.previousText
        header.isHidden = !allowsTimecode || !displayAppearance.stageHeader.visible
        footer.isHidden = !allowsTimecode || !displayAppearance.stageFooter.visible
        headerBackground.isHidden = header.isHidden
        footerBackground.isHidden = footer.isHidden
        clockAllowed = allowsTimecode
        clock.isHidden = !clockAllowed || clockText.isEmpty
        if state.cueImage != imageData {
            imageData = state.cueImage
            cueImage.contents = CueImage.decode(imageData)
        }
        cueImage.isHidden = replaced || !state.showsCue || state.cueImage == nil
        let hasText = (!state.visibleText.isEmpty) || (displayAppearance.showsDirections && !state.cueText.isEmpty)
        cueImage.opacity = hasText ? Float(CueImage.opacityBehindText) : 1
        cue.isHidden = replaced || !state.showsCue || !displayAppearance.showsDirections || state.cueText.isEmpty
        cue.string = state.cueText
        timecode.isHidden = !showTimecode || !allowsTimecode
        if state.visibleText != text || state.style != style || state.localFormat != runs {
            text = state.visibleText
            style = state.style
            runs = state.localFormat
            updatePhrase()
        }
        timecode.string = state.timecode
        CATransaction.commit()
        if flushImmediately { CATransaction.flush() }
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
