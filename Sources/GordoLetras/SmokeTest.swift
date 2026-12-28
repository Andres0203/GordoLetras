import AppKit
import GordoAudio
import GordoCore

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
        checkLargeTextFits()
        checkLocalDisplayInheritance()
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
