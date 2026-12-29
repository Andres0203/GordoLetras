import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import GordoCore

final class B08OperationTests: XCTestCase {
    func testTriggerExclusivityAndFixedOutputControls() {
        let show = ShowController()
        var first = StageTrigger()
        first.text = "Primera prueba"
        var second = StageTrigger()
        second.text = "Segunda prueba"
        second.durationSeconds = 2
        show.toggleTrigger(0, clip: first, at: 0)
        XCTAssertEqual(show.render(at: 0).triggerSlot, 0)
        show.toggleTrigger(1, clip: second, at: 1)
        XCTAssertEqual(show.render(at: 2).trigger?.text, second.text)
        XCTAssertNil(show.render(at: 3).trigger)
        show.toggleTrigger(0, clip: first, at: 4)
        show.setStageMode(.blankLyrics, at: 4)
        XCTAssertEqual(show.render(at: 4).trigger?.text, first.text)
        show.setStageMode(.standby, at: 5)
        show.setStageMode(.lyrics, at: 6)
        XCTAssertNil(show.render(at: 6).trigger)
        show.toggleTrigger(0, clip: first, at: 7)
        show.setFullBlack(true, at: 7)
        show.setFullBlack(false, at: 8)
        XCTAssertNil(show.render(at: 8).trigger)
        show.toggleTrigger(0, clip: first, at: 9)
        show.toggleTrigger(0, clip: first, at: 10)
        XCTAssertNil(show.render(at: 10).trigger)
    }

    func testTriggerCanSurviveSongChange() {
        let show = ShowController()
        let first = Song(title: "Prueba A")
        let second = Song(title: "Prueba B")
        show.setRepertoire([first, second])
        show.selectSong(first.id, at: 0)
        var clip = StageTrigger()
        clip.text = "Prueba"
        show.toggleTrigger(0, clip: clip, at: 0)
        show.selectSong(second.id, at: 1)
        show.tick(at: 1)
        XCTAssertNil(show.render(at: 1).trigger)
        clip.survivesSongChange = true
        show.toggleTrigger(0, clip: clip, at: 2)
        show.selectSong(first.id, at: 3)
        XCTAssertEqual(show.render(at: 3).triggerSlot, 0)
    }

    func testApplyingSongMaintainsManualSelectionAndStageMode() {
        var song = Song(title: "Prueba")
        song.lines = [
            SongLine(time: song.absolute(10), text: "Primera"),
            SongLine(time: song.absolute(20), text: "Segunda"),
            SongLine(time: song.absolute(40), text: "")
        ]
        let show = ShowController()
        show.setRepertoire([song])
        show.selectSong(song.id, at: 0)
        show.selectPhrase(1, at: 0)
        show.setStageMode(.blankLyrics, at: 0)
        XCTAssertTrue(song.move([1], by: 2))
        show.setRepertoire([song], applying: song.id)
        let render = show.render(at: 0)
        XCTAssertEqual(render.mode, .manual)
        XCTAssertEqual(render.phraseIndex, 1)
        XCTAssertEqual(render.text, "Segunda")
        XCTAssertEqual(render.stageMode, .blankLyrics)
        XCTAssertEqual(show.snapshot(at: 0).song, song)
    }
}

extension B08OperationTests {
    func testOffsetKeepsLegacyIdentificationRange() throws {
        var song = Song(title: "Prueba")
        song.lines = [
            SongLine(time: song.absolute(10), text: "Entrada"),
            SongLine(time: song.absolute(100), text: "")
        ]
        song.cues = [SongCue(startFrame: 20, endFrame: 30, text: "Indicación")]
        let range = SongRange(song)
        XCTAssertTrue(song.offsetEvents(by: 5))
        XCTAssertEqual(SongRange(song), range)
        XCTAssertEqual(song.frame(0), 15)
        XCTAssertEqual(song.cues[0].startFrame, 25)
        XCTAssertEqual(try SongArchive.decode(SongArchive.encode([song])), [song])
    }
}

extension B08OperationTests {
    func testInstrumentalGapKeepsLogicalPhraseAndManualCanOverride() {
        var song = Song(title: "Prueba")
        song.lines = [
            SongLine(time: song.absolute(25), text: "Entrada"),
            SongLine(time: song.absolute(350), text: "Regreso")
        ]
        let show = ShowController()
        var rules = LyricPresentation()
        rules.clearsInstrumentalGaps = true
        show.setPresentation(rules, overrides: [:])
        show.activate(song, at: 0)
        show.setSource(.simulation, at: 0)
        show.simulationStart(at: 0)
        XCTAssertEqual(show.render(at: 0).lyricState, .title)
        XCTAssertEqual(show.render(at: 1).visibleText, "Entrada")
        let gap = show.render(at: 4)
        XCTAssertEqual(gap.phraseIndex, 0)
        XCTAssertEqual(gap.lyricState, .instrumental)
        XCTAssertTrue(gap.visibleText.isEmpty)
        XCTAssertEqual(show.render(at: 14).visibleText, "Regreso")
        show.selectPhrase(0, at: 4)
        let manual = show.render(at: 4.1)
        XCTAssertEqual(manual.visibleText, "Entrada")
        XCTAssertEqual(manual.mode, .manual)
    }

    func testExplicitClosingLetsClockAndCuesContinue() {
        var song = Song(title: "Prueba")
        song.lines = [SongLine(time: song.absolute(10), text: "Entrada")]
        song.timing = SongTiming(identificationEnd: song.absolute(100), lyricsEnd: song.absolute(50))
        song.cues = [SongCue(startFrame: 50, endFrame: 100, text: "Salida")]
        let show = ShowController()
        var rules = LyricPresentation()
        rules.closing = .line
        show.setPresentation(rules, overrides: [:])
        show.activate(song, at: 0)
        show.setSource(.simulation, at: 0)
        show.simulationStart(at: 0)
        let closing = show.render(at: 2.1)
        XCTAssertEqual(closing.lyricState, .closingLine)
        XCTAssertTrue(closing.allowsTimecode)
        XCTAssertEqual(closing.cueText, "Salida")
    }
}

extension B08OperationTests {
    func testArchivePreservesRichRunsAndPendingLyricsWithoutShowingThem() throws {
        var song = Song(title: "Prueba")
        var formatted = SongLine(time: song.absolute(10), text: "Entrada de prueba")
        var attributes = LyricAttributes()
        attributes.bold = true
        attributes.rgb = 0x224466
        formatted.localFormat = [LyricRun(location: 0, length: 7, attributes: attributes)]
        var pending = SongLine(time: Timecode(), text: "Sin sincronizar")
        pending.pendingTiming = true
        song.lines = [formatted, pending, SongLine(time: song.absolute(40), text: "")]
        let reopened = try XCTUnwrap(SongArchive.decode(SongArchive.encode([song])).first)
        XCTAssertEqual(reopened, song)
        XCTAssertEqual(reopened.timeline().phrases.map(\.text), [formatted.text])
        XCTAssertEqual(reopened.timeline().phrases.first?.localFormat, formatted.localFormat)
        XCTAssertNil(SongRange(reopened), "Incomplete lyrics are never identified in Auto")
    }
}

extension B08OperationTests {
    func testAllTriggerLayoutsStayWithinStage() {
        let bounds = CGRect(x: 40, y: 30, width: 1000, height: 580)
        var clip = StageTrigger()
        for placement in StageTrigger.Placement.allCases {
            clip.placement = placement
            let layout = clip.layout(in: bounds)
            XCTAssertTrue(bounds.contains(layout.clip))
            if placement == .full {
                XCTAssertTrue(layout.lyrics.isEmpty)
            } else {
                XCTAssertTrue(bounds.contains(layout.lyrics))
                XCTAssertTrue(layout.lyrics.intersection(layout.clip).isEmpty)
            }
        }
    }
}

extension B08OperationTests {
    func testSameTitleVersionsKeepIndependentTimingAndInteriorWhitespace() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var library = SongLibrary(directory: directory)
        var staged = Song(title: "Ensayo")
        staged.lines = [
            SongLine(time: staged.absolute(10), text: "Primera\tseñal"),
            SongLine(time: staged.absolute(20), text: "Segunda  señal")
        ]
        var other = Song(title: "Ensayo")
        other.lines = [SongLine(time: other.absolute(10), text: "Otra versión")]
        let data = try SongArchive.encode([staged, other])
        let firstImport = try library.importSongs(from: data)
        XCTAssertEqual(Set(firstImport.map(\.id)), Set([staged.id, other.id]))
        XCTAssertEqual(library.song(staged.id)?.timeline().phrases.count, 2)
        XCTAssertEqual(library.song(other.id)?.timeline().phrases.count, 1)
        XCTAssertEqual(library.song(staged.id)?.lines.map(\.text), staged.lines.map(\.text))
        let extra = try library.importSongs(from: SongArchive.encode([staged]))
        XCTAssertNotEqual(extra.first?.id, staged.id)
        XCTAssertEqual(library.songs.count, 3)
        XCTAssertEqual(library.duplicates(keeping: [staged.id]), [try XCTUnwrap(extra.first?.id): staged.id])
    }
}

extension B08OperationTests {
    func testTriggerKeyBelongsToOneSlotAndOldClipsStillDecode() throws {
        XCTAssertEqual(StageTrigger.normalizedKey("Q"), "q")
        XCTAssertEqual(StageTrigger.normalizedKey("q7"), "7")
        XCTAssertNil(StageTrigger.normalizedKey(" "))
        XCTAssertNil(StageTrigger.normalizedKey(""))
        var clip = StageTrigger()
        clip.key = "q"
        var clips = StageTrigger.saving(clip, at: 0, in: Array(repeating: StageTrigger(), count: 8))
        clips = StageTrigger.saving(clip, at: 3, in: clips)
        XCTAssertNil(clips[0].key)
        XCTAssertEqual(clips[3].key, "q")
        // Clips saved before keys existed have no such field.
        let old = try JSONEncoder().encode(StageTrigger())
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("\"key\""))
        XCTAssertNil(try JSONDecoder().decode(StageTrigger.self, from: old).key)
    }
}

extension B08OperationTests {
    func testClockFormatsKeepHoursAndCanShowTotalMinutes() {
        let duration = ShowClock.duration(hours: 2, minutes: 4, seconds: 5)
        XCTAssertEqual(ShowClock.label(duration), "02:04:05")
        XCTAssertEqual(ShowClock.label(duration, format: .minutesSeconds), "124:05")
        XCTAssertEqual(ShowClock.label(duration, format: .adaptive), "02:04:05")
        XCTAssertEqual(ShowClock.label(245, format: .adaptive), "04:05")
    }

    func testScrollUsesIntervalsWithoutChangingActivePhrase() throws {
        for rate in FrameRate.allCases {
            var song = Song(title: "Ensayo de movimiento", rate: rate)
            song.lines = [1, 3, 9].enumerated().map { index, second in
                SongLine(time: song.absolute(rate.rawValue * second), text: "Frase \(index)")
            }
            let show = ShowController()
            var rules = LyricPresentation()
            rules.scrollWithTimecode = true
            show.setPresentation(rules, overrides: [:])
            show.activate(song, at: 0)
            show.setSource(.simulation, at: 0)
            show.simulationStart(at: 0)

            let short = show.render(at: 2)
            XCTAssertEqual(short.phraseIndex, 0)
            XCTAssertEqual(short.scrollNext?.id, 1)
            XCTAssertEqual(try XCTUnwrap(short.scrollProgress), 0.5, accuracy: 0.0001)
            XCTAssertEqual(show.render(at: 3).phraseIndex, 1)
            let long = show.render(at: 4)
            XCTAssertEqual(try XCTUnwrap(long.scrollProgress), 1.0 / 6, accuracy: 0.0001)
            XCTAssertNotEqual(short.outputKey(includingTimecode: false), show.render(at: 2.5).outputKey(includingTimecode: false))
            show.selectPhrase(0, at: 4)
            XCTAssertEqual(show.render(at: 8).scrollProgress, 0)
        }
    }

    func testRemainingClockCanBeEditedWhileRunning() {
        var clock = ShowClock()
        clock.reset(mode: .remain, seconds: 60)
        clock.toggle(at: 2)
        XCTAssertEqual(clock.seconds(at: 12), 50)
        clock.setRemaining(130, at: 12)
        XCTAssertTrue(clock.isRunning)
        XCTAssertEqual(clock.seconds(at: 13), 129)
        clock.toggle(at: 14)
        clock.setRemaining(40, at: 16)
        XCTAssertFalse(clock.isRunning)
        XCTAssertEqual(clock.seconds(at: 21), 40)
    }

    func testCueMoveAndAppearanceRoundTrip() throws {
        var song = Song(title: "Prueba")
        let first = SongCue(startFrame: 10, endFrame: 20, text: "Señal")
        song.cues = [first, SongCue(startFrame: 25, endFrame: 40, text: "Segunda")]
        XCTAssertFalse(song.moveCue(first.id, by: 12))
        XCTAssertEqual(song.cues[0], first)
        XCTAssertTrue(song.moveCue(first.id, by: 5))
        XCTAssertEqual(song.cues[0].startFrame, 15)
        XCTAssertEqual(song.cues[0].endFrame, 25)
        XCTAssertNil(try SongArchive.decode(SongArchive.encode([song]))[0].cues[0].appearance)
        var format = SongCue.TextAppearance()
        format.rgb = 0x438ec6
        format.font = "Avenir Next"
        format.size = 7
        song.cues[0].appearance = format
        XCTAssertEqual(try SongArchive.decode(SongArchive.encode([song])), [song])
    }

    func testOlderTriggerKeepsItsColorsWhenDecoding() throws {
        var clip = StageTrigger()
        clip.name = "Prueba"
        clip.key = "1"
        let saved = try JSONEncoder().encode(clip)
        let legacy = try JSONDecoder().decode(StageTrigger.self, from: saved)
        XCTAssertNil(legacy.textAppearance)
        XCTAssertNil(legacy.padRGB)
        XCTAssertEqual(legacy.key, "1")
        var format = StageTrigger.TextAppearance()
        format.size = 12
        format.horizontal = .trailing
        clip.textAppearance = format
        clip.padRGB = 0xff5500
        XCTAssertEqual(try JSONDecoder().decode(StageTrigger.self, from: JSONEncoder().encode(clip)), clip)
    }
}


extension B08OperationTests {
    func testRemoveIndicationPreservesImageSharingItsInterval() {
        var song = Song(title: "Ensayo")
        let cue = SongCue(startFrame: 12, endFrame: 25, text: "Señal",
                          image: Data([0x00, 0x01]))
        song.cues = [cue]
        XCTAssertTrue(song.removeCueContent(cue.id, image: false))
        XCTAssertEqual(song.cues.first?.image, cue.image)
        XCTAssertEqual(song.cues.first?.startFrame, cue.startFrame)
        XCTAssertEqual(song.cues.first?.text, "")
        XCTAssertTrue(song.removeCueContent(cue.id, image: true))
        XCTAssertTrue(song.cues.isEmpty)

        song.cues = [cue]
        XCTAssertTrue(song.removeCueContent(cue.id, image: true))
        XCTAssertEqual(song.cues.first?.text, cue.text)
        XCTAssertNil(song.cues.first?.image)
    }
}
