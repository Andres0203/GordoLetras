import AppKit
import GordoAudio
import GordoCore
import UniformTypeIdentifiers

/// `--smoke-test`: launches the real bundle in CI, without user interaction.
/// Loads libltc, queries the HAL and drives the output window from the simulation.
enum SmokeTest {
    /// The open panel only enables files whose type conforms to an allowed one.
    @MainActor
    private static func checkImportableFileType() {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("smoke-\(UUID().uuidString).\(SongArchive.fileExtension)")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? Data("{}".utf8).write(to: file)) != nil,
              let type = try? file.resourceValues(forKeys: [.contentTypeKey]).contentType else {
            print("FAIL: cannot determine the type of a song file")
            exit(1)
        }
        print("song file type: \(type.identifier)")
        guard LibraryModel.contentTypes.contains(where: { type.conforms(to: $0) }) else {
            print("FAIL: the import panel would not accept a .\(SongArchive.fileExtension) file")
            exit(1)
        }
    }

    @MainActor
    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard LTCAudioDecoder(sampleRate: 48_000, rate: .fps25) != nil else {
            print("FAIL: libltc decoder")
            exit(1)
        }
        print("input devices: \(HAL.inputDevices().map(\.name))")
        print("screens: \(NSScreen.screens.map(\.localizedName))")

        checkImportableFileType()

        let show = ShowController()
        show.setSource(.simulation, at: HostClock.now())
        show.simulationSeek(to: 1.5, at: HostClock.now())
        show.simulationStart(at: HostClock.now())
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
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 6))
        // Changing song must redraw even when the phrase number stays the same.
        let updates = output.appliedUpdates
        let replacement = Song(title: "Prueba", lines: [
            SongLine(time: Timecode(), text: "UNO"), SongLine(time: Timecode(frames: 1), text: "DOS")])
        show.activate(replacement, at: HostClock.now())
        show.simulationSeek(to: 1, at: HostClock.now())
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        let redrawn = output.appliedUpdates > updates && phrases.last == 1
        // The display link may also catch the instant between activating and seeking.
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
}
