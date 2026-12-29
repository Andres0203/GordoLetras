import AppKit
import GordoAudio
import GordoCore
import QuartzCore
import SwiftUI

/// `--smoke-test`: launches the real bundle in CI, without user interaction.
/// Loads libltc, queries the HAL and drives the output window from the simulation.
enum SmokeTest {
    @MainActor
    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard LTCAudioDecoder(sampleRate: 48_000, rate: .fps25) != nil else {
            print("FAIL: libltc decoder")
            exit(1)
        }
        precondition(StudioGlassPreset.strength(100, opaque: true) == 0)
        precondition(StudioGlassPreset.strength(65, opaque: false) == 0.65)
        precondition(StudioGlassSurface.window.contentOpacity(1) > 0.84)
        precondition(StudioGlassSurface.setlist.effectOpacity(0.35) < StudioGlassSurface.setlist.effectOpacity(1))
        checkEditOperations()
        checkLargeTextFits()
        checkLocalDisplayInheritance()
        checkLyricAnimations()
        checkScrollingAndClockLayout()
        checkSessions()
        print("input devices: \(HAL.inputDevices().map(\.name))")
        print("screens: \(NSScreen.screens.map(\.localizedName))")

        let show = ShowController()
        show.setSource(.simulation, at: HostClock.now())
        show.simulationSeek(to: 1.5, at: HostClock.now())
        let output = OutputController(show: show)
        guard let screen = NSScreen.main else {
            print("no screen: output window not exercised")
            exit(0)
        }
        checkSetlistScrolling()
        let began = HostClock.now()
        var phrases: [Int] = []
        output.onUpdate = { state, target, lead in
            phrases.append(state.phraseIndex ?? -1)
            print(String(format: "update t=%.4f lead_ms=%.2f tc=%@ phrase=%d", target - began, lead * 1000,
                         state.timecode, state.phraseIndex ?? -1))
        }
        output.present(on: screen)
        // A virtual display can take long to deliver its first refresh: start the
        // clock only then, so the opening blank is always seen.
        let patience = Date(timeIntervalSinceNow: 5)
        while phrases.isEmpty, Date() < patience {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        show.simulationStart(at: HostClock.now())
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
        // Changing song must redraw even when the phrase number stays the same.
        let updates = output.appliedUpdates
        let replacement = Song(title: "Prueba", lines: [
            SongLine(time: Timecode(), text: "UNO"), SongLine(time: Timecode(frames: 1), text: "DOS")])
        show.setRepertoire([replacement])
        let selectedAt = HostClock.now()
        show.selectSong(replacement.id, at: selectedAt)
        show.selectPhrase(1, at: selectedAt)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        let redrawn = output.appliedUpdates > updates && phrases.last == 1
        // The display link may also catch the first manual phrase while switching.
        let opening = Array(phrases.prefix(4))
        print("output updates applied: \(output.appliedUpdates)")
        print("software onset p95 ms: \(show.snapshot(at: HostClock.now()).p95ErrorMilliseconds.map { "\($0)" } ?? "n/a")")
        for entry in show.logEntries where ["onset", "late", "display"].contains(entry.kind) {
            print("log \(entry.kind) \(entry.timecode) \(entry.errorMilliseconds ?? 0) \(entry.detail)")
        }
        output.hide()
        // From 1.5 s for 6 s the show crosses blank, phrase 0, blank and phrase 1 once each.
        let expected = [-1, 0, -1, 1]
        if !phrases.isEmpty && (opening != expected || !redrawn) {
            print("FAIL: output phrase sequence \(phrases), expected \(expected) and a redraw of phrase 1")
            exit(1)
        }
        print("smoke test finished")
        exit(0)
    }

    @MainActor
    private static func checkSetlistScrolling() {
        let session = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(session)
        let defaults = UserDefaults(suiteName: session)!
        defer {
            defaults.removePersistentDomain(forName: session)
            try? FileManager.default.removeItem(at: directory)
        }
        let model = AppModel(defaults: defaults, songsDirectory: directory)
        for index in 0..<60 {
            var song = Song(title: String(format: "Ensayo %02d", index),
                            start: Timecode(seconds: Double(index * 10), rate: .fps25))
            song.lines = [SongLine(time: song.absolute(25), text: "Señal"),
                          SongLine(time: song.absolute(125), text: "")]
            model.library.create(song)
        }
        let songs = model.library.songs
        guard songs.count == 60 else { preconditionFailure("Setlist fixture could not be created") }

        func table(in view: NSView) -> NSTableView? {
            if let list = view as? NSTableView { return list }
            return view.subviews.lazy.compactMap { table(in: $0) }.first
        }

        func containsNativeSplit(in view: NSView) -> Bool {
            view is NSSplitView || view.subviews.contains { containsNativeSplit(in: $0) }
        }

        func check<Content: View>(_ content: Content, change: (NSTableView) -> Void) {
            let size = CGSize(width: 1040, height: 620)
            let host = NSHostingView(rootView: content)
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.close() }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
            host.layoutSubtreeIfNeeded()
            if WorkspaceSplit.usesCompatibilityLayout {
                precondition(!containsNativeSplit(in: host), "Compatibility workspace contains a native split view")
            }
            guard let list = table(in: host), let scroll = list.enclosingScrollView,
                  list.numberOfRows == songs.count else {
                preconditionFailure("Setlist table unavailable")
            }
            let point = CGPoint(x: scroll.contentView.bounds.minX, y: list.rect(ofRow: 28).minY + 2)
            scroll.contentView.scroll(to: point)
            scroll.reflectScrolledClipView(scroll.contentView)
            let before = scroll.contentView.bounds.origin
            precondition(before.y > 0)
            change(list)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
            host.layoutSubtreeIfNeeded()
            precondition(table(in: host) === list, "Setlist table was recreated")
            precondition(abs(scroll.contentView.bounds.minY - before.y) < 0.5, "Setlist jumped after changing songs")
        }

        model.library.select(nil)
        check(LibraryView(model: model.library, showsTimeline: true, showsPreview: true, showsInspector: true)) { _ in
            model.library.select(songs[30].id)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
            model.library.activate()
        }
        check(OperatorView(model: model, library: model.library)) { list in
            list.selectRowIndexes(IndexSet(integer: 30), byExtendingSelection: false)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
            model.selectSong(songs[30].id)
            model.show.setSource(.simulation, at: 0)
            model.show.activate(songs[3], at: 0)
            model.show.simulationSeek(to: 1.2, at: 0)
            model.snapshot = model.show.snapshot(at: 0)
            precondition(model.snapshot.song?.id == songs[3].id, "Program update did not switch the active song")
        }
        print("Setlist scroll position and native table identity checked in Edit and Live")
        if WorkspaceSplit.usesCompatibilityLayout { print("Compatibility workspaces avoid native split views") }
    }

    /// Save a show, change everything, open it again.
    @MainActor
    private static func checkSessions() {
        let name = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let defaults = UserDefaults(suiteName: name)!
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        let model = AppModel(defaults: defaults, songsDirectory: directory)
        model.library.create(Song(title: "Ensayo de sesión"))
        let song = model.library.songs[0]
        model.library.saveSetlists([ShowSetlist(title: "Lista", songs: [song.id])])
        var clip = StageTrigger()
        clip.name = "Saludo"
        clip.text = "Buenas noches"
        clip.key = "q"
        model.saveTrigger(clip, at: 2)
        model.freewheelMs = 450
        model.clockMode = .remain
        model.clockMinutes = 7
        var appearance = DisplayAppearance()
        appearance.scale = 135
        model.saveDisplayAppearance(appearance, songID: nil, clock: nil)
        do {
            try Data([1, 2, 3]).write(to: model.standbyURL)
            let file = try model.sessionFile().encoded()

            model.saveTrigger(StageTrigger(), at: 2)
            model.freewheelMs = 100
            model.clockMinutes = 30
            model.saveDisplayAppearance(DisplayAppearance(), songID: nil, clock: nil)
            model.library.deleteSong(song.id)
            model.library.create(Song(title: "Otra"))
            model.library.saveSetlists([])
            try FileManager.default.removeItem(at: model.standbyURL)

            try model.apply(SessionFile(data: file))
            precondition(model.library.songs.map(\.id) == [song.id], "Songs were not restored")
            precondition(model.library.setlists.map(\.songs) == [[song.id]], "Setlists were not restored")
            precondition(model.triggers[2] == clip, "Triggers were not restored")
            precondition(model.freewheelMs == 450 && model.clockMode == .remain && model.clockMinutes == 7,
                         "Settings were not restored")
            precondition(model.displayAppearance.scale == 135, "Display profile was not restored")
            precondition((try? Data(contentsOf: model.standbyURL)) == Data([1, 2, 3]), "Standby image was not restored")
            let backups = try FileManager.default.contentsOfDirectory(
                at: directory.appendingPathComponent("Backups"), includingPropertiesForKeys: nil)
            let before = try SessionFile(data: Data(contentsOf: backups[0]))
            precondition(backups.count == 1 && before.songs.map(\.title) == ["Otra"], "Backup is missing")
        } catch {
            print("FAIL: session round trip: \(error)")
            exit(1)
        }
        print("session save and open checked")
    }

    @MainActor
    private static func checkEditOperations() {
        let session = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(session)
        let defaults = UserDefaults(suiteName: session)!
        defer {
            defaults.removePersistentDomain(forName: session)
            try? FileManager.default.removeItem(at: directory)
        }
        let library = LibraryModel(defaults: defaults, songsDirectory: directory)
        let first = Song(title: "Ensayo")
        let second = Song(title: "Versión independiente")
        library.create(first)
        library.create(second)
        library.saveSetlists([ShowSetlist(title: "Lista de ensayo", songs: [first.id, second.id])])
        library.live = true
        library.deleteSong(first.id)
        precondition(library.songs.count == 2, "Song deletion must remain locked during the show")
        library.live = false
        library.deleteSong(first.id)
        precondition(library.songs.map(\.id) == [second.id] && library.selection == second.id)
        precondition(library.setlists.first?.songs == [second.id])

        let text = RichLyricsEditor.Document(frame: .zero, textContainer: nil)
        text.undoDraft = { redo in
            library.restore(redo: redo)
            return true
        }
        func shortcut(_ flags: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                             windowNumber: 0, context: nil, characters: "z", charactersIgnoringModifiers: "z",
                             isARepeat: false, keyCode: 6)!
        }
        library.draft.title = "Cambio en el borrador"
        precondition(text.performKeyEquivalent(with: shortcut(.command)))
        precondition(library.draft.title == second.title)
        precondition(text.performKeyEquivalent(with: shortcut([.command, .shift])))
        precondition(library.draft.title == "Cambio en el borrador")
        print("Single-song deletion, setlist references and native undo shortcuts checked")
    }

    @MainActor
    private static func checkLyricAnimations() {
        let view = OutputView(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
        view.flushImmediately = false
        var state = ShowController().render(at: 0)
        state.lyricState = .normal
        state.stageMode = .lyrics
        state.fullBlack = false
        state.presentationText = nil
        let expected: [(LyricAnimation, Set<String>)] = [
            (.cut, []), (.timedScroll, []), (.fade, ["opacity"]),
            (.vertical, ["transform.translation.y", "opacity"]), (.cylinder, ["transform", "opacity"]),
            (.shiftFade, ["transform.translation.x", "opacity"]),
            (.shiftScale, ["transform.translation.y", "transform.scale"])
        ]
        func animation(onText value: String) -> CAAnimationGroup? {
            for container in view.layer?.sublayers ?? [] {
                for line in (container.sublayers ?? []).compactMap({ $0 as? CATextLayer }) {
                    if (line.string as? NSAttributedString)?.string == value,
                       let group = line.animation(forKey: "phraseTransition") as? CAAnimationGroup {
                        return group
                    }
                }
            }
            return nil
        }
        for (mode, properties) in expected {
            view.displayAppearance.type.animation = mode
            view.displayAppearance.type.animationMilliseconds = 180
            view.layoutSubtreeIfNeeded()
            state.contentRevision += 1
            state.phraseIndex = 0
            state.text = "Primera frase sintética"
            view.apply(state)
            state.phraseIndex = 1
            state.text = "Segunda frase sintética"
            view.apply(state)
            let group = animation(onText: state.text)
            let animated = Set((group?.animations ?? []).compactMap { ($0 as? CAPropertyAnimation)?.keyPath })
            precondition(animated == properties, "Unexpected animation for \(mode.rawValue): \(animated)")
            if mode == .vertical {
                precondition(group?.duration == 1.2, "Legacy fast duration must not shorten the roll")
                let travel = group?.animations?.first as? CABasicAnimation
                precondition((travel?.fromValue as? NSNumber)?.doubleValue ?? 0 < 0, "Credits should enter from below")
                state.phraseIndex = 2
                state.text = "Tercera frase sintética"
                view.apply(state)
                precondition(animation(onText: state.text) == nil, "An interrupted roll should catch up immediately")
            }
            let beforeJump = state.text
            state.phraseIndex = 8
            state.text = "Salto de prueba"
            view.apply(state)
            precondition(animation(onText: beforeJump) == nil && animation(onText: state.text) == nil,
                         "Jump should discard the old animation")
        }
        print("lyric animation properties and interruptions checked")
    }

    @MainActor
    private static func checkScrollingAndClockLayout() {
        let view = OutputView(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
        view.flushImmediately = false
        view.displayAppearance.type.highlightRGB = 0x38b8ff
        view.displayAppearance.type.highlightsActivePhrase = true
        var state = ShowController().render(at: 0)
        state.stageMode = .lyrics
        state.fullBlack = false
        state.lyricState = .normal
        state.phraseIndex = 0
        state.text = "Prueba activa"
        state.nextText = "Prueba siguiente"
        state.presentationText = nil
        view.apply(state)

        func find(_ string: String, in layer: CALayer?) -> CATextLayer? {
            if let text = layer as? CATextLayer,
               (text.string as? String) == string
               || (text.string as? NSAttributedString)?.string == string { return text }
            for child in layer?.sublayers ?? [] {
                if let found = find(string, in: child) { return found }
            }
            return nil
        }

        let active = find(state.text, in: view.layer)?.string as? NSAttributedString
        precondition(active?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
                     == DisplayAppearance.color(0x38b8ff), "Highlight must work with Cut")

        view.displayAppearance.type.animation = .timedScroll
        view.layoutSubtreeIfNeeded()
        state.scrollNext = Phrase(id: 1, start: 2, end: 5, text: state.nextText)
        state.scrollProgress = 0.25
        view.apply(state)
        let arriving = find(state.nextText, in: view.layer)
        let firstY = arriving?.superlayer?.transform.m42 ?? 0
        state.scrollProgress = 0.75
        view.apply(state)
        precondition((arriving?.superlayer?.transform.m42 ?? 0) > firstY, "SMPTE must move the next phrase upwards")

        var message = ClockAppearance.ClockMessage()
        message.text = "Aviso de ensayo"
        view.clockAppearance.visible = true
        view.clockAppearance.message = message
        view.clockText = "00:00:20"
        view.layoutSubtreeIfNeeded()
        let clock = find(view.clockText, in: view.layer)
        let info = find(message.text, in: view.layer)
        precondition((info?.frame.maxX ?? 640) < (clock?.frame.minX ?? 0), "Message should sit across from a right clock")
        view.clockAppearance.right = false
        view.layoutSubtreeIfNeeded()
        precondition((info?.frame.minX ?? 0) > (clock?.frame.maxX ?? 640), "Message should sit across from a left clock")
        let session = UUID().uuidString
        let defaults = UserDefaults(suiteName: session)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(session)
        defer {
            defaults.removePersistentDomain(forName: session)
            try? FileManager.default.removeItem(at: directory)
        }
        let model = AppModel(defaults: defaults, songsDirectory: directory)
        var saved = ClockAppearance()
        message.bold = true
        message.rgb = 0x8dafff
        message.size = 5
        saved.message = message
        model.saveDisplayAppearance(nil, songID: nil, clock: saved)
        let storedClock = defaults.data(forKey: "clockAppearance")
        model.clockMode = .remain
        model.resetClock()
        model.toggleClock()
        let label = model.clockLabel
        let y = arriving?.superlayer?.transform.m42
        model.setQuickClockMessage("  Preparados  ")
        var expected = message
        expected.text = "Preparados"
        precondition(model.programClockAppearance.message == expected)
        precondition(model.clockAppearance == saved && defaults.data(forKey: "clockAppearance") == storedClock)
        precondition(model.clockRunning && model.clockLabel == label)
        view.clockAppearance = model.programClockAppearance
        view.clockText = ""
        precondition(arriving?.superlayer?.transform.m42 == y, "A message must not move the active lyric roll")
        let rapid = find(expected.text, in: view.layer)
        for mode in [FollowMode.automatic, .manual] {
            state.mode = mode
            for (stage, black, hidden) in [
                (StageMode.lyrics, false, false), (.blankLyrics, false, false),
                (.standby, false, true), (.lyrics, true, true), (.lyrics, false, false)
            ] {
                state.stageMode = stage
                state.fullBlack = black
                view.apply(state)
                precondition(rapid?.isHidden == hidden, "Quick message priority: \(mode), \(stage)")
            }
        }
        model.setQuickClockMessage("")
        view.clockAppearance = model.programClockAppearance
        precondition(rapid?.isHidden == true && model.clockAppearance == saved)
        print("SMPTE movement, opposite clock position and quick message priorities checked")
    }

    private static func checkLocalDisplayInheritance() {
        let text = "Prueba de formato"
        var appearance = DisplayAppearance()
        appearance.type.activeRGB = 0xabcdef
        var local = LyricAttributes()
        local.rgb = 0x43af90
        local.underline = true
        let run = LyricRun(location: 0, length: 6, attributes: local)
        let formatted = StageText.attributed(text, style: LineStyle(), size: 26, appearance: appearance, runs: [run])
        guard (formatted.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
                == DisplayAppearance.color(0x43af90),
              (formatted.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor)
                == DisplayAppearance.color(0xabcdef),
              (formatted.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int) == 1,
              formatted.attribute(.underlineStyle, at: 7, effectiveRange: nil) == nil else {
            print("FAIL: local display color and inherited profile color")
            exit(1)
        }
        print("rich lyric format inheritance checked")
    }

    /// Oversized phrases must shrink until CoreText can lay out every character.
    private static func checkLargeTextFits() {
        var style = LineStyle()
        style.size = 200
        let text = "PRIMERA LÍNEA SINTÉTICA MUY LARGA\nsegunda línea\ntercera línea\ncuarta línea"
        for stage in [CGSize(width: 1920, height: 1080), CGSize(width: 1024, height: 768)] {
            let size = StageText.fittedSize(text, style: style, stage: stage)
            let string = StageText.attributed(text, style: style, size: size)
            let box = CGRect(origin: .zero, size: StageText.box(in: stage).size)
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(string),
                                                 CFRange(), CGPath(rect: box, transform: nil), nil)
            let visible = CTFrameGetVisibleStringRange(frame).length
            print("text fit \(Int(stage.width))x\(Int(stage.height)): size \(Int(size)), \(visible)/\(string.length) characters")
            if visible != string.length || size < stage.height / 40 {
                print("FAIL: large text does not fit")
                exit(1)
            }
        }
    }
}
