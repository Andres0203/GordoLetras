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
    var appearance = DisplayAppearance()
    var songAppearances: [UUID: DisplayAppearance] = [:]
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

    private func updateAppearance(for state: RenderState) {
        let settings = (state.songID.flatMap { songAppearances[$0] } ?? appearance)
            .reservingSecondarySpace(state.showsAdjacentPhrases && (!state.nextText.isEmpty || !state.previousText.isEmpty))
        if settings != view.displayAppearance {
            view.displayAppearance = settings
            view.layoutSubtreeIfNeeded()
        }
    }

    private func apply(_ state: RenderState, target: Double) {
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
    var displayAppearance = DisplayAppearance() {
        didSet {
            if oldValue.type.transition != displayAppearance.type.transition { resetTransitions() }
            needsLayout = true
        }
    }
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
    private let animatedLyrics = CALayer()
    private let readingMask = CALayer()
    private let phrase = CATextLayer()
    private let nextPhrase = CATextLayer()
    private let previousPhrase = CATextLayer()
    private let header = CATextLayer()
    private let footer = CATextLayer()
    private let headerBackground = CALayer()
    private let footerBackground = CALayer()
    private let closingLine = CALayer()
    private let clock = CATextLayer()
    private let clockMessage = CATextLayer()
    private let scrollViewport = CALayer()
    private let scrollContent = CALayer()
    private let scrollActive = CATextLayer()
    private let scrollNext = CATextLayer()
    private var nextScrollingPhrase: Phrase?
    private var scrollProgress: Double?
    private var scrollFrameKey: String?
    private var highlightsCurrentText = false
    private var cueAppearance: SongCue.TextAppearance?
    var clockText = "" {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clock.string = clockText
            if oldValue.count != clockText.count { needsLayout = true }
            updateClockVisibility()
            CATransaction.commit()
        }
    }
    var clockAppearance = ClockAppearance() {
        didSet {
            guard oldValue != clockAppearance else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layoutClock()
            updateClockVisibility()
            CATransaction.commit()
            if flushImmediately { CATransaction.flush() }
        }
    }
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
        layer?.addSublayer(animatedLyrics)
        animatedLyrics.addSublayer(phrase)
        readingMask.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(scrollViewport)
        scrollViewport.addSublayer(scrollContent)
        scrollViewport.masksToBounds = true
        scrollViewport.isHidden = true
        for lyric in [scrollActive, scrollNext] {
            lyric.isWrapped = true
            scrollContent.addSublayer(lyric)
        }
        for text in [phrase, timecode, cue, nextPhrase, previousPhrase, header, footer, clock, clockMessage] {
            text.alignmentMode = .center
            text.isWrapped = true
            text.foregroundColor = NSColor.white.cgColor
            if text !== phrase { layer?.addSublayer(text) }
        }
        timecode.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        timecode.isHidden = true
        cue.isHidden = true
        clock.isHidden = true
        clockMessage.isHidden = true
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
            let region = triggerLayer.bounds
            let area = region.insetBy(dx: region.width * 0.05, dy: region.height * 0.07)
            let style = trigger.textAppearance ?? StageTrigger.TextAppearance()
            let desired = size.height * CGFloat(min(24, max(2, style.size))) / 100
            let fontSize = CGFloat(TextFit.size(requested: Double(desired)) { candidate in
                let font = NSFont.systemFont(ofSize: CGFloat(candidate), weight: .semibold)
                return NSAttributedString(string: trigger.text, attributes: [.font: font])
                    .boundingRect(with: CGSize(width: area.width, height: .greatestFiniteMagnitude),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading]).height <= area.height
            })
            let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
            let paragraph = NSMutableParagraphStyle()
            switch style.horizontal {
            case .leading: paragraph.alignment = .left
            case .center: paragraph.alignment = .center
            case .trailing: paragraph.alignment = .right
            }
            let composed = NSAttributedString(string: trigger.text, attributes: [
                .font: font, .foregroundColor: DisplayAppearance.color(style.rgb), .paragraphStyle: paragraph
            ])
            let height = min(area.height, ceil(composed.boundingRect(
                with: CGSize(width: area.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading]).height) + 2)
            let y: CGFloat
            switch style.vertical {
            case .top: y = area.maxY - height
            case .center: y = area.midY - height / 2
            case .bottom: y = area.minY
            }
            triggerText.frame = CGRect(x: area.minX, y: y, width: area.width, height: height)
            triggerText.string = composed
            triggerText.contentsScale = scale
        }
        animatedLyrics.frame = bounds
        let readingBottom = max(region.minY, stageContent.minY + stageContent.height * 0.13)
        readingMask.frame = CGRect(x: region.minX, y: readingBottom, width: region.width,
                                   height: max(0, region.maxY - readingBottom))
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
        layoutClock()
        layoutScrollingLyrics()
        updatePhrase()
        layoutCue()
        cue.isWrapped = false
        cue.truncationMode = .end
        timecode.fontSize = size.height / 24
        timecode.frame = CGRect(x: 0, y: stageContent.minY + stageContent.height * 0.01, width: size.width, height: size.height / 16)
        CATransaction.commit()
    }

    private func layoutClock() {
        let size = bounds.size
        let reservesStrip = clockAppearance.visible || clockAppearance.hasMessage
        layoutRegion(header, background: headerBackground, profile: displayAppearance.stageHeader,
                     frame: CGRect(x: 0, y: stageContent.maxY, width: size.width, height: size.height - stageContent.maxY),
                     reservesClock: reservesStrip && clockAppearance.top)
        layoutRegion(footer, background: footerBackground, profile: displayAppearance.stageFooter,
                     frame: CGRect(x: 0, y: 0, width: size.width, height: stageContent.minY),
                     reservesClock: reservesStrip && !clockAppearance.top)
        let clockRegion = clockAppearance.top ? headerBackground.frame : footerBackground.frame
        let requestedClockSize = size.height * CGFloat(clockAppearance.size) / 100
        let clockSize = clockRegion.height > 0 ? min(requestedClockSize, clockRegion.height / 1.35) : requestedClockSize
        clock.fontSize = clockSize
        clock.foregroundColor = DisplayAppearance.color(clockAppearance.rgb).cgColor
        let clockY = clockRegion.height > 0 ? clockRegion.midY - clockSize * 0.675
            : clockAppearance.top ? size.height - clockSize * 2 : size.height * 0.02
        clock.frame = CGRect(x: clockAppearance.right ? size.width * 0.65 : size.width * 0.05,
                             y: clockY, width: size.width * 0.30, height: clockSize * 1.35)
        clock.alignmentMode = clockAppearance.right ? .right : .left
        layoutClockMessage(y: clockY)
    }

    private func layoutClockMessage(y: CGFloat) {
        guard let style = clockAppearance.message else { return }
        let region = clockAppearance.top ? headerBackground.frame : footerBackground.frame
        let available = region.height > 0 ? region : bounds
        let size = max(1, min(available.height / 1.35, bounds.height * CGFloat(style.size) / 100))
        var line = LineStyle()
        line.bold = style.bold
        line.italic = style.italic
        var appearance = DisplayAppearance()
        appearance.type.font = style.font
        clockMessage.font = StageText.font(line, size: size, appearance: appearance)
        clockMessage.fontSize = size
        clockMessage.foregroundColor = DisplayAppearance.color(style.rgb).cgColor
        clockMessage.alignmentMode = clockAppearance.right ? .left : .right
        clockMessage.isWrapped = false
        clockMessage.truncationMode = .end
        clockMessage.contentsScale = scale
        clockMessage.string = style.text
        let x = bounds.width * (clockAppearance.right ? 0.05 : 0.61)
        let end = bounds.width * (clockAppearance.right ? 0.39 : 0.95)
        let height = size * 1.35
        let vertical = min(max(available.minY, y + (clock.frame.height - height) / 2), available.maxY - height)
        clockMessage.frame = CGRect(x: x, y: vertical, width: max(0, end - x), height: height)
    }

    private func updateClockVisibility() {
        clock.isHidden = !clockAllowed || clockText.isEmpty
        header.isHidden = !clockAllowed || !displayAppearance.stageHeader.visible
        footer.isHidden = !clockAllowed || !displayAppearance.stageFooter.visible
        clockMessage.isHidden = !clockAllowed || !clockAppearance.hasMessage
    }

    private func layoutCue() {
        let style = cueAppearance ?? SongCue.TextAppearance()
        let size = bounds.height * CGFloat(min(8, max(1, style.size))) / 100
        cue.frame = CGRect(x: bounds.width * 0.05, y: stageContent.minY + stageContent.height * 0.04,
                           width: bounds.width * 0.90, height: size * 1.25)
        var appearance = DisplayAppearance()
        appearance.type.font = style.font.flatMap(DisplayFont.init(rawValue:)) ?? .system
        cue.font = StageText.font(LineStyle(), size: size, appearance: appearance)
        cue.fontSize = size
        cue.foregroundColor = DisplayAppearance.color(style.rgb).cgColor
    }

    private func layoutScrollingLyrics() {
        let region = lyricRegion
        // Leave room for cues, clock and permanent header/footer.
        let bottom = max(region.minY, stageContent.minY + stageContent.height * 0.16)
        let top = min(region.maxY, stageContent.maxY - stageContent.height * 0.12)
        scrollViewport.frame = CGRect(x: region.minX, y: bottom, width: region.width,
                                      height: max(0, top - bottom))
        scrollContent.bounds = scrollViewport.bounds
        scrollContent.position = CGPoint(x: scrollViewport.bounds.midX, y: scrollViewport.bounds.midY)
        let lane = scrollViewport.bounds.height
        let margin = region.width * CGFloat(min(25, max(0, displayAppearance.margin))) / 100
        for (index, line) in [scrollActive, scrollNext].enumerated() {
            line.frame = CGRect(x: margin, y: lane * (0.52 - CGFloat(index) * 0.36),
                                width: region.width - 2 * margin, height: lane * 0.31)
            line.contentsScale = scale
        }
        scrollToProgress()
        updateScrollingNext()
    }

    private func scrollToProgress() {
        scrollContent.transform = CATransform3DMakeTranslation(0, scrollViewport.bounds.height * 0.36 * CGFloat(scrollProgress ?? 0), 0)
    }

    private func updateScrollingNext() {
        scrollNext.isHidden = nextScrollingPhrase?.text.isEmpty != false
        guard let next = nextScrollingPhrase, !next.text.isEmpty else { return }
        let size = StageText.fittedSize(next.text, style: next.style, stage: lyricRegion.size,
                                        appearance: displayAppearance, runs: next.localFormat,
                                        heightLimit: scrollNext.bounds.height)
        scrollNext.string = StageText.attributed(next.text, style: next.style, size: size,
                                                  appearance: displayAppearance, runs: next.localFormat,
                                                  forcedRGB: displayAppearance.type.secondaryRGB)
        scrollNext.opacity = Float(displayAppearance.type.secondaryOpacity) / 100
    }

    private func layoutRegion(_ layer: CATextLayer, background: CALayer, profile: StageRegion,
                              frame: CGRect, reservesClock: Bool) {
        background.frame = frame
        background.backgroundColor = DisplayAppearance.color(profile.background)
            .withAlphaComponent(CGFloat(min(100, max(0, profile.opacity))) / 100).cgColor
        let hasMessage = clockAppearance.hasMessage
        let reserve = reservesClock ? frame.width * 0.35 : 0
        if reservesClock && hasMessage {
            layer.frame = CGRect(x: frame.midX - frame.width * 0.095, y: frame.minY,
                                 width: frame.width * 0.19, height: frame.height)
        } else {
            layer.frame = CGRect(x: frame.minX + (clockAppearance.right ? 0 : reserve),
                                 y: frame.minY, width: frame.width - reserve, height: frame.height)
        }
        layer.fontSize = max(1, frame.height * 0.45)
        layer.isWrapped = false
        layer.truncationMode = .end
        layer.contentsScale = scale
        layer.string = profile.text
        layer.foregroundColor = DisplayAppearance.color(profile.color).cgColor
    }

    func resetTransitions() {
        cancelPhraseAnimation()
        phraseWasVisible = false
        scrollFrameKey = nil
    }

    private func cancelPhraseAnimation() {
        for line in [phrase, nextPhrase, previousPhrase] { line.removeAnimation(forKey: "phraseTransition") }
        outgoingPhrase?.removeFromSuperlayer()
        outgoingPhrase = nil
        animatedLyrics.mask = nil
    }

    private func snapshotPhrase() -> CATextLayer? {
        guard phraseWasVisible, !text.isEmpty else { return nil }
        let snapshot = CATextLayer()
        snapshot.frame = phrase.frame
        snapshot.contentsScale = phrase.contentsScale
        snapshot.isWrapped = phrase.isWrapped
        snapshot.alignmentMode = phrase.alignmentMode
        snapshot.string = phrase.string
        return snapshot
    }

    private func animatePhrase(from outgoing: CATextLayer?, direction: CGFloat, wasRolling: Bool) {
        let typography = displayAppearance.type
        let duration = typography.duration
        let entry: [CAPropertyAnimation]
        let exit: [CAPropertyAnimation]
        let timing: CAMediaTimingFunctionName
        var clipToReadingArea = false
        switch typography.transition {
        case .cut, .timedScroll:
            return
        case .fade:
            entry = [tween("opacity", from: 0, to: 1)]
            exit = [tween("opacity", from: 1, to: 0)]
            timing = .easeInEaseOut
        case .vertical:
            // If a new cue interrupts an active roll, show it immediately. Never queue a movement.
            guard !wasRolling else { return }
            let height = max(lyricHeight(phrase), outgoing.map(lyricHeight) ?? 0)
            let travel = direction * max(lyricRegion.height * 0.23, height + lyricRegion.height * 0.04)
            entry = [tween("transform.translation.y", from: -travel, to: 0),
                     opacitySteps([0, 1, 1], times: [0, 0.20, 1])]
            exit = [tween("transform.translation.y", from: 0, to: travel),
                    opacitySteps([1, 1, 0], times: [0, 0.80, 1])]
            timing = .linear
            clipToReadingArea = true
            for line in [previousPhrase, nextPhrase] where !line.isHidden {
                let reveal = opacitySteps([0, 0, line.opacity], times: [0, 0.78, 1])
                reveal.duration = duration
                line.add(reveal, forKey: "phraseTransition")
            }
        case .cylinder:
            let depth = max(0, phrase.bounds.height * 0.22)
            var perspective = CATransform3DIdentity
            perspective.m34 = -1 / max(200, depth * 8)
            let bottom = CATransform3DTranslate(perspective, 0, -direction * depth, -depth)
            let top = CATransform3DTranslate(perspective, 0, direction * depth, -depth)
            let start = CATransform3DRotate(bottom, direction * .pi / 2.4, 1, 0, 0)
            let end = CATransform3DRotate(top, -direction * .pi / 2.4, 1, 0, 0)
            let identity = NSValue(caTransform3D: CATransform3DIdentity)
            entry = [tween("transform", from: NSValue(caTransform3D: start), to: identity),
                     tween("opacity", from: 0.15, to: 1)]
            exit = [tween("transform", from: identity, to: NSValue(caTransform3D: end)),
                    tween("opacity", from: 1, to: 0)]
            timing = .easeInEaseOut
            clipToReadingArea = true
        case .shiftFade:
            let travel = direction * phrase.bounds.width * 0.14
            entry = [tween("transform.translation.x", from: travel, to: 0), tween("opacity", from: 0, to: 1)]
            exit = [tween("transform.translation.x", from: 0, to: -travel), tween("opacity", from: 1, to: 0)]
            timing = .easeInEaseOut
            clipToReadingArea = true
        case .shiftScale:
            let travel = direction * lyricRegion.height * 0.13
            entry = [tween("transform.translation.y", from: -travel, to: 0),
                     tween("transform.scale", from: 0.60, to: 1)]
            exit = text.isEmpty ? [tween("transform.scale", from: 1, to: 0.02)] : []
            timing = .easeOut
            clipToReadingArea = true
        }

        animatedLyrics.mask = clipToReadingArea ? readingMask : nil
        if !text.isEmpty { addAnimation(entry, to: phrase, duration: duration, timing: timing) }
        if let outgoing, !exit.isEmpty {
            animatedLyrics.insertSublayer(outgoing, below: phrase)
            outgoingPhrase = outgoing
            outgoing.opacity = 0
            addAnimation(exit, to: outgoing, duration: duration, timing: timing)
        }
        if let outgoing, !exit.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak outgoing] in
                guard let self, let outgoing, self.outgoingPhrase === outgoing else { return }
                outgoing.removeFromSuperlayer()
                self.outgoingPhrase = nil
            }
        }
    }

    private func lyricHeight(_ line: CATextLayer) -> CGFloat {
        guard let string = line.string as? NSAttributedString else { return 0 }
        return ceil(string.boundingRect(with: CGSize(width: line.bounds.width, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
    }

    private func tween(_ path: String, from: Any, to: Any) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: path)
        animation.fromValue = from
        animation.toValue = to
        return animation
    }

    private func opacitySteps(_ values: [Float], times: [NSNumber]) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = values
        animation.keyTimes = times
        return animation
    }

    private func addAnimation(_ animations: [CAPropertyAnimation], to layer: CALayer,
                              duration: Double, timing: CAMediaTimingFunctionName) {
        let group = CAAnimationGroup()
        for animation in animations { animation.duration = duration }
        group.animations = animations
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: timing)
        layer.add(group, forKey: "phraseTransition")
    }

    private func updatePhrase() {
        let rolling = displayAppearance.type.transition == .timedScroll
        let size = StageText.fittedSize(text, style: style, stage: lyricRegion.size,
                                        appearance: displayAppearance, runs: runs,
                                        heightLimit: rolling ? scrollActive.bounds.height : nil)
        let attributed = StageText.attributed(text, style: style, size: size,
                                               appearance: displayAppearance, runs: runs,
                                               forcedRGB: highlightsCurrentText ? displayAppearance.type.activeHighlight : nil)
        if rolling { scrollActive.string = attributed }
        else { phrase.string = attributed }
    }

    func apply(_ state: RenderState) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let rolling = displayAppearance.type.transition == .timedScroll
        let frameKey = rolling ? state.outputKey(includingTimecode: showTimecode, includingScroll: false) : nil
        if let frameKey, frameKey == scrollFrameKey, state.scrollProgress != scrollProgress,
           !needsLayout, state.scrollNext == nextScrollingPhrase {
            scrollProgress = state.scrollProgress
            scrollToProgress()
            CATransaction.commit()
            return
        }
        scrollFrameKey = frameKey
        let triggerChanged = trigger != state.trigger
        if triggerChanged {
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
        let sameContent = state.contentRevision == previousRevision
        let distance = (state.phraseIndex ?? -1) - (previousPhraseIndex ?? -1)
        let skipped = state.phraseIndex != nil && previousPhraseIndex != nil && abs(distance) > 1
        let animate = changed && canShow && sameContent && !skipped && !triggerChanged
        let wasRolling = displayAppearance.type.transition == .vertical && phrase.animation(forKey: "phraseTransition") != nil
        let outgoing = animate && !rolling ? snapshotPhrase() : nil
        if changed || !canShow || triggerChanged { cancelPhraseAnimation() }
        phraseWasVisible = hasPhrase
        previousPhraseIndex = state.phraseIndex
        previousRevision = state.contentRevision
        previousLyricState = state.lyricState
        phrase.isHidden = !hasPhrase || rolling
        scrollViewport.isHidden = !rolling || !hasPhrase
        if scrollProgress != state.scrollProgress {
            scrollProgress = state.scrollProgress
            scrollToProgress()
        }
        if nextScrollingPhrase != state.scrollNext {
            nextScrollingPhrase = state.scrollNext
            updateScrollingNext()
        }
        closingLine.isHidden = !canShow || state.lyricState != .closingLine
        let adjacent = !rolling && !replaced && state.showsAdjacentPhrases && displayAppearance.type.secondaryLines > 0
        nextPhrase.isHidden = !adjacent || state.nextText.isEmpty
        nextPhrase.string = state.nextText
        previousPhrase.isHidden = !adjacent || displayAppearance.type.previousPhrase != true || state.previousText.isEmpty
        previousPhrase.string = state.previousText
        header.isHidden = !allowsTimecode || !displayAppearance.stageHeader.visible
        footer.isHidden = !allowsTimecode || !displayAppearance.stageFooter.visible
        headerBackground.isHidden = header.isHidden
        footerBackground.isHidden = footer.isHidden
        clockAllowed = allowsTimecode
        updateClockVisibility()
        if state.cueImage != imageData {
            imageData = state.cueImage
            cueImage.contents = CueImage.decode(imageData)
        }
        cueImage.isHidden = replaced || !state.showsCue || state.cueImage == nil
        let hasText = (!state.visibleText.isEmpty) || (displayAppearance.showsDirections && !state.cueText.isEmpty)
        cueImage.opacity = hasText ? Float(CueImage.opacityBehindText) : 1
        cue.isHidden = replaced || !state.showsCue || !displayAppearance.showsDirections || state.cueText.isEmpty
        if cueAppearance != state.cueAppearance {
            cueAppearance = state.cueAppearance
            layoutCue()
        }
        cue.string = state.cueText
        timecode.isHidden = !showTimecode || !allowsTimecode
        let highlight = state.phraseIndex != nil && (state.lyricState == .normal || state.lyricState == .lastPhrase)
        if state.visibleText != text || state.style != style || state.localFormat != runs || highlight != highlightsCurrentText {
            highlightsCurrentText = highlight
            text = state.visibleText
            style = state.style
            runs = state.localFormat
            updatePhrase()
        }
        if animate && !rolling && (hasPhrase || outgoing != nil) {
            animatePhrase(from: outgoing, direction: distance < 0 ? -1 : 1, wasRolling: wasRolling)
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
