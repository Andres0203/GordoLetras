import Foundation

public enum TimeSource: String, CaseIterable, Sendable {
    case ltc = "LTC"
    case simulation = "Simulación"
}

public enum FollowMode: String, Sendable {
    case automatic = "Auto"
    case manual = "Manual"
}

/// Silent internal clock used to rehearse the timeline without any audio.
public struct SimulationClock: Equatable, Sendable {
    public private(set) var isRunning = false
    private var base = 0.0
    private var startedAt = 0.0

    public func position(at time: Double) -> Double {
        SyncEngine.wrap(isRunning ? base + max(0, time - startedAt) : base)
    }

    public mutating func start(at time: Double) {
        guard !isRunning else { return }
        startedAt = time
        isRunning = true
    }

    public mutating func pause(at time: Double) {
        base = position(at: time)
        isRunning = false
    }

    public mutating func seek(to position: Double, at time: Double) {
        base = SyncEngine.wrap(position)
        startedAt = time
    }
}

public enum StageMode: String, Equatable, Sendable {
    case lyrics
    case blankLyrics
    case standby
}

/// What the output must show for a given presentation time.
public struct RenderState: Equatable, Sendable {
    public var phraseIndex: Int?
    public var text: String
    public var style = LineStyle()
    public var fullBlack: Bool
    public var stageMode: StageMode = .lyrics
    public var cueText = ""
    public var cueID: UUID?
    public var cueImage: Data?
    public var songID: UUID?
    public var triggerSlot: Int?
    public var trigger: StageTrigger?
    public var nextText = ""
    public var previousText = ""
    public var scrollProgress: Double?
    public var scrollNext: Phrase?
    public var cueAppearance: SongCue.TextAppearance?
    public var lyricState = StageLyricState.normal
    public var presentationText: String?
    public var localFormat: [LyricRun]?
    public var presentationRevision = 0
    public var visibleText: String { showsLyrics ? presentationText ?? text : "" }
    public var showsAdjacentPhrases: Bool { showsLyrics && (lyricState == .normal || lyricState == .instrumental) }
    public var showsCue: Bool { !fullBlack && stageMode != .standby }
    public var showsLyrics: Bool { !fullBlack && stageMode == .lyrics }
    public var showsStandby: Bool { !fullBlack && stageMode == .standby }
    public var allowsTimecode: Bool { !fullBlack && stageMode != .standby }
    public var timecode: String
    public var mode: FollowMode
    public var syncState: SyncState
    public var source: TimeSource
    /// Changes when the song does, even if the phrase number stays the same.
    public var contentRevision = 0

    /// The output is redrawn only when this changes.
    public func outputKey(includingTimecode: Bool, includingScroll: Bool = true) -> String {
        "\(contentRevision)|\(fullBlack)|\(stageMode.rawValue)|\(phraseIndex ?? -1)|\(includingTimecode ? timecode : "")|\(showsCue ? cueID?.uuidString ?? "" : "")|\(triggerSlot ?? -1)|\(lyricState.rawValue)|\(presentationRevision)|\(lyricState == .instrumental && !nextText.isEmpty)|\(includingScroll ? scrollProgress ?? -1 : -1)"
    }
}

public struct ShowSnapshot: Equatable, Sendable {
    public var render: RenderState
    public var song: Song?
    public var phrases: [Phrase]
    public var songMatch: SongMatch
    public var songJumps: Int
    public var level: SignalLevel
    public var counters: SyncCounters
    public var residualMilliseconds: Double
    public var measuredFPS: Double?
    public var lastAcquisitionMilliseconds: Double?
    public var simulationRunning: Bool
    public var p95ErrorMilliseconds: Double?
}

/// Thread safe facade shared by the processing queue, display link and UI.
/// The audio callback never touches it.
public final class ShowController: @unchecked Sendable {
    private let lock = NSLock()
    private var engine = SyncEngine()
    private var decoder: LTCAudioDecoder?
    private var log: DiagnosticsLog
    private var clock = SimulationClock()
    private var source = TimeSource.ltc
    private var mode = FollowMode.automatic
    private var manualIndex: Int?
    private var fullBlack = false
    private var stageMode: StageMode = .lyrics
    private var triggerPlayback = TriggerPlayback()
    private var globalPresentation: LyricPresentation?
    private var presentationOverrides: [UUID: LyricPresentation] = [:]
    private var presentationRevision = 0
    private var manualBoundary: StageLyricState?

    private struct Playback {
        var song: Song?
        var origin: Double
        var timeline: PhraseTimeline
        var revision: Int
        var range: SongRange? = nil
    }
    private var selected: Playback
    private var repertoire: [UUID: Playback]?
    private var ranges: [(id: UUID, range: SongRange)] = []
    private var nextRevision = 0
    private var songJumps = 0

    private static let empty = Playback(song: nil, origin: 0, timeline: PhraseTimeline(phrases: []), revision: -1)

    private var level = SignalLevel()
    private var expectedSampleIndex: Int64?
    private var previousFrameEnd: Double?
    private var frameInterval: Double?
    private var signalStartedAt: Double?
    private var lastAcquisition: Double?
    private var lastPresented: (revision: Int, index: Int)?

    // Audio health, for the exported log.
    private var nextBlockTime: Double?
    private var lastSignalAt: Double?
    /// Block peak of the timecode while locked, to tell a damaged signal from noise.
    private var timecodePeak: Float = 0
    private var signalMissing = false
    private var lastStatusAt: Double?
    private var lastGapNoteAt = -Double.infinity
    private var gaps = 0
    private var worstGap = 0.0
    private var recorder = InputRecorder()
    private var captures: [InputCapture] = []

    /// Manual latency trims, in seconds. Positive input trim means the signal
    /// arrives later than the driver reports.
    private var inputTrim = 0.0
    private var deviceInputLatency = 0.0

    public init(timeline: PhraseTimeline = .synthetic(), logCapacity: Int = 50_000) {
        self.selected = Playback(song: nil, origin: 0, timeline: timeline, revision: 0)
        self.log = DiagnosticsLog(capacity: logCapacity)
    }

    public var phrases: [Phrase] { locked { selected.timeline.phrases } }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    // MARK: Configuration

    public func configure(rate: FrameRate, at time: Double) {
        locked { configureLocked(rate: rate, at: time) }
    }

    private func configureLocked(rate: FrameRate, at time: Double) {
        var configuration = engine.configuration
        configuration.rate = rate
        engine.reset(configuration: configuration, at: time)
        resetInputLocked()
        note(time, "config", "frame rate \(rate.rawValue) NDF")
    }

    /// Loads a song (or none) in one step and returns to automatic following.
    /// Full Black is left as it is. A different frame rate resets the
    /// synchronisation, and the caller must then restart the capture.
    /// The title is not logged: diagnostics get shared.
    public func activate(_ song: Song?, at time: Double) {
        locked {
            if let song, song.rate != engine.configuration.rate { configureLocked(rate: song.rate, at: time) }
            selectLocked(makePlayback(song), at: time)
            mode = .automatic
        }
    }

    /// Stages saved timelines. An active manual selection retains its loaded version.
    public func setRepertoire(_ songs: [Song], applying editID: UUID? = nil) {
        locked {
            var playback: [UUID: Playback] = [:]
            var entries: [(id: UUID, range: SongRange)] = []
            for song in songs where playback[song.id] == nil {
                if let previous = repertoire?[song.id], previous.song == song {
                    playback[song.id] = previous
                } else {
                    playback[song.id] = makePlayback(song)
                }
                if let range = playback[song.id]?.range { entries.append((song.id, range)) }
            }
            repertoire = playback
            ranges = entries
            if let editID, selected.song?.id == editID, let updated = playback[editID] {
                let current = manualIndex.flatMap { index in
                    selected.timeline.phrases.indices.contains(index) ? selected.timeline.phrases[index] : nil
                }
                if let current {
                    manualIndex = updated.timeline.phrases.firstIndex {
                        $0.start == current.start && $0.text == current.text
                    } ?? updated.timeline.phrases.firstIndex { $0.text == current.text }
                        ?? updated.timeline.phrases.indices.last.map { min(current.id, $0) }
                }
                selected = updated
                lastPresented = nil
            }
        }
    }

    /// Chooses a saved song without changing the decoder, even for a different fps.
    public func selectSong(_ id: UUID?, at time: Double) {
        locked {
            guard let id else {
                selectLocked(Self.empty, at: time)
                mode = .manual
                return
            }
            guard let playback = repertoire?[id] else { return }
            selectLocked(playback, at: time)
            let current = source == .ltc && playback.song?.rate == engine.configuration.rate
                ? relativePosition(absolutePosition(at: time), in: playback)
                    .flatMap { playback.timeline.index(at: $0) }
                : nil
            manualIndex = current ?? playback.timeline.phrases.indices.first
            if globalPresentation != nil { manualBoundary = .title }
            mode = .manual
        }
    }

    private func makePlayback(_ song: Song?) -> Playback {
        nextRevision += 1
        // Validate timing before building even a manually selectable timeline.
        guard let song, song.problems().allSatisfy({
            switch $0 {
            case .emptyTitle, .invalidText: return true
            default: return false
            }
        }) else {
            return Playback(song: song, origin: 0, timeline: Self.empty.timeline, revision: nextRevision)
        }
        return Playback(song: song, origin: song.startSeconds, timeline: song.timeline(), revision: nextRevision, range: SongRange(song))
    }

    private func selectLocked(_ playback: Playback, at time: Double) {
        triggerPlayback.advance(to: time, songID: playback.song?.id)
        selected = playback
        clock.pause(at: time)
        clock.seek(to: playback.origin, at: time)
        manualIndex = nil
        manualBoundary = nil
        lastPresented = nil
        note(time, "operator", playback.song == nil ? "song deactivated"
             : "song selected, \(playback.timeline.phrases.count) phrases")
    }

    public func setFreewheel(seconds: Double, at time: Double) {
        locked {
            engine.setFreewheelDuration(seconds)
            note(time, "config", "freewheel \(Int(seconds * 1000)) ms")
        }
    }

    public func setDamagedSignal(seconds: Double, at time: Double) {
        locked {
            engine.setDamagedSignalDuration(seconds)
            note(time, "config", "damaged signal \(Int(seconds)) s")
        }
    }

    public func setLatency(deviceInput: Double, inputTrim: Double) {
        locked {
            self.deviceInputLatency = deviceInput
            self.inputTrim = inputTrim
        }
    }

    public func setOrigin(_ timecode: Timecode) {
        locked { selected.origin = Double(timecode.frameNumber(at: engine.configuration.rate)) * engine.configuration.rate.frameDuration }
    }

    // MARK: Audio input

    /// A capture (re)started with this format. Forces a fresh acquisition.
    public func inputStarted(sampleRate: Double, bufferFrames: Int, at time: Double) {
        locked {
            engine.signalLost(at: time)
            resetInputLocked()
            recorder.restart()
            decoder = LTCAudioDecoder(sampleRate: sampleRate, rate: engine.configuration.rate)
            engine.setDeliveryAllowance(Double(bufferFrames) / sampleRate + 0.008)
            note(time, "input", "started \(Int(sampleRate)) Hz, buffer \(bufferFrames)")
        }
    }

    public func inputStopped(reason: String, at time: Double) {
        locked {
            engine.signalLost(at: time)
            resetInputLocked()
            if let capture = recorder.finish() { captures.append(capture) }
            note(time, "input", "stopped: \(reason)")
        }
    }

    private func resetInputLocked() {
        decoder = nil
        level = SignalLevel()
        expectedSampleIndex = nil
        previousFrameEnd = nil
        frameInterval = nil
        signalStartedAt = nil
        nextBlockTime = nil
        timecodePeak = 0
        lastSignalAt = nil
        signalMissing = false
        lastStatusAt = nil
    }

    /// `time` is the host time, in seconds, of the first sample of the block.
    public func process(_ samples: UnsafeBufferPointer<Float>, sampleIndex: Int64, time: Double) {
        locked {
            let rate = engine.configuration.rate
            // The rate may have been reconfigured while the capture kept running.
            if let current = decoder, current.rate != rate {
                decoder = LTCAudioDecoder(sampleRate: current.sampleRate, rate: rate)
            }
            guard let decoder else { return }
            if let expected = expectedSampleIndex, expected != sampleIndex {
                note(time, "overrun", "\(sampleIndex - expected) samples lost")
            } else if let next = nextBlockTime {
                noteGapLocked(time - next, block: Double(samples.count) / decoder.sampleRate, at: time)
            }
            nextBlockTime = time + Double(samples.count) / decoder.sampleRate
            expectedSampleIndex = sampleIndex + Int64(samples.count)
            // Acquisition is timed from the first block carrying signal while unlocked.
            // At least -50 dBFS and no more than 12 dB under the timecode heard so far.
            let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
            let hasSignal = peak > max(0.003, timecodePeak * 0.25)
            noteSignalLocked(hasSignal, at: time)
            if !hasSignal {
                signalStartedAt = nil
            } else if signalStartedAt == nil, engine.state == .waiting || engine.state == .hold {
                signalStartedAt = time
            }
            let compensation = deviceInputLatency + inputTrim
            if hasSignal {
                engine.signalPresent(until: time + Double(samples.count) / decoder.sampleRate - compensation)
            }
            decoder.process(samples, sampleIndex: sampleIndex) { timecode, endSample, dropFrame, reverse in
                let end = time + Double(endSample - sampleIndex) / decoder.sampleRate - compensation
                if let previous = previousFrameEnd {
                    let interval = end - previous
                    if interval > 0, interval < 0.1 {
                        frameInterval = frameInterval.map { $0 * 0.95 + interval * 0.05 } ?? interval
                    }
                }
                previousFrameEnd = end
                let jumps = engine.counters.jumps
                let previousPosition = engine.position(at: end)
                engine.ingest(LTCFrameEvent(timecode: timecode, endTime: end,
                                            dropFrame: dropFrame, reverse: reverse))
                if engine.counters.jumps != jumps,
                   let previous = match(at: previousPosition).uniqueID,
                   let next = match(at: engine.position(at: end)).uniqueID, previous != next {
                    songJumps += 1
                    note(end, "song", "LTC jump between songs")
                }
                recordTransitions()
            }
            level = decoder.level
            if hasSignal, engine.state == .locked {
                timecodePeak = timecodePeak == 0 ? peak : timecodePeak * 0.9 + peak * 0.1
            }
            noteStatusLocked(at: time)
            if let capture = recorder.add(samples, sampleIndex: sampleIndex, time: time,
                                          sampleRate: decoder.sampleRate, state: engine.state,
                                          hasSignal: hasSignal) {
                captures.append(capture)
            }
        }
    }

    /// The driver delivered audio later or earlier than the previous block implied.
    private func noteGapLocked(_ gap: Double, block: Double, at time: Double) {
        guard abs(gap) > max(0.005, block * 0.5) else { return }
        gaps += 1
        worstGap = max(worstGap, abs(gap))
        // A broken network can do this on every block: one line per second is enough.
        guard time - lastGapNoteAt >= 1 else { return }
        lastGapNoteAt = time
        note(time, "gap", String(format: "audio timing off by %.1f ms (total %d)", gap * 1000, gaps))
    }

    private func noteSignalLocked(_ present: Bool, at time: Double) {
        if present {
            if signalMissing, let last = lastSignalAt {
                note(time, "signal", String(format: "audio back after %.1f s", time - last))
            }
            lastSignalAt = time
            signalMissing = false
        } else if !signalMissing, let last = lastSignalAt, time - last > 0.5 {
            signalMissing = true
            note(time, "signal", "input silent")
        }
    }

    private func noteStatusLocked(at time: Double) {
        guard let last = lastStatusAt else {
            lastStatusAt = time
            return
        }
        guard time - last >= 10 else { return }
        lastStatusAt = time
        let c = engine.counters
        note(time, "status", String(format: "peak %.1f dBFS, rms %.1f, fps %.3f, accepted %d, rejected %d, "
            + "missed %d, jumps %d, dropouts %d, gaps %d", level.peakDBFS, level.rmsDBFS,
            frameInterval.map { 1 / $0 } ?? 0, c.accepted, c.rejected, c.missed, c.jumps, c.dropouts, gaps))
    }

    /// Audio recorded around failures, for the caller to write to disk.
    public func takeCaptures() -> [InputCapture] {
        locked {
            defer { captures = [] }
            return captures
        }
    }

    public func tick(at time: Double) {
        locked {
            engine.advance(to: time)
            if triggerPlayback.slot != nil {
                let songID = playback(for: match(at: absolutePosition(at: time))).song?.id
                triggerPlayback.advance(to: time, songID: songID)
            }
            recordTransitions()
        }
    }

    private func recordTransitions() {
        for t in engine.drainTransitions() {
            if t.to == .locked, let started = signalStartedAt {
                lastAcquisition = t.time - started
                signalStartedAt = nil
            }
            note(t.time, "sync", "\(t.from.rawValue)->\(t.to.rawValue) (\(t.reason))")
        }
    }

    // MARK: Operator

    public func setSource(_ new: TimeSource, at time: Double) {
        locked {
            if new == .ltc {
                clock.pause(at: time)
            } else if source != new, repertoire != nil {
                clock.seek(to: selected.origin, at: time)
            }
            source = new
            lastPresented = nil
            note(time, "operator", "source \(new.rawValue)")
        }
    }

    public func simulationStart(at time: Double) { locked { clock.start(at: time) } }
    public func simulationPause(at time: Double) { locked { clock.pause(at: time) } }

    /// Seeks relative to the timeline origin.
    public func simulationSeek(to seconds: Double, at time: Double) {
        locked { clock.seek(to: selected.origin + seconds, at: time) }
    }

    /// The operator picked a phrase from the list: same priority as stepping.
    public func selectPhrase(_ index: Int, revision: Int? = nil, at time: Double) {
        locked {
            let playback = playback(for: match(at: absolutePosition(at: time)))
            guard revision == nil || revision == playback.revision,
                  playback.timeline.phrases.indices.contains(index) else { return }
            selected = playback
            manualIndex = index
            manualBoundary = nil
            mode = .manual
            note(time, "operator", "manual phrase \(index + 1)")
        }
    }

    /// Manual navigation always wins over the time source until resync.
    public func nextPhrase(at time: Double) { step(1, at: time) }
    public func previousPhrase(at time: Double) { step(-1, at: time) }

    private func step(_ delta: Int, at time: Double) {
        locked {
            let absolute = absolutePosition(at: time)
            let playback = playback(for: match(at: absolute))
            let timeline = playback.timeline
            guard !timeline.phrases.isEmpty else { return }
            let current: Int
            if mode == .manual {
                if manualBoundary == .title { current = -1 }
                else if manualBoundary == .closingLine { current = timeline.phrases.count }
                else { current = manualIndex ?? -1 }
            } else if let position = relativePosition(absolute, in: playback), let i = timeline.lastStarted(at: position) {
                // In a gap "previous" returns to the phrase just heard.
                current = delta < 0 && timeline.index(at: position) == nil ? i + 1 : i
            } else {
                current = -1
            }
            selected = playback
            let target = current + delta
            manualBoundary = globalPresentation == nil ? nil
                : target < 0 ? .title : target >= timeline.phrases.count ? .closingLine : nil
            manualIndex = min(max(target, 0), timeline.phrases.count - 1)
            mode = .manual
            note(time, "operator", "manual phrase \(manualIndex! + 1)")
        }
    }

    /// Explicit return to automatic following. Refused without a live time reference.
    @discardableResult
    public func resync(at time: Double) -> Bool {
        locked {
            engine.advance(to: time)
            recordTransitions()
            let available = source == .simulation || engine.state == .locked || engine.state == .freewheel
            if available {
                mode = .automatic
                manualIndex = nil
                manualBoundary = nil
                lastPresented = nil
            }
            note(time, "operator", available ? "resync" : "resync refused: \(engine.state.rawValue)")
            return available
        }
    }

    public func setFullBlack(_ on: Bool, at time: Double) {
        locked {
            fullBlack = on
            if on { triggerPlayback = TriggerPlayback() }
            note(time, "operator", on ? "full black on" : "full black off")
        }
    }

    public func setStageMode(_ mode: StageMode, at time: Double) {
        locked {
            guard stageMode != mode else { return }
            stageMode = mode
            if mode == .standby { triggerPlayback = TriggerPlayback() }
            note(time, "operator", "stage mode: \(mode.rawValue)")
        }
    }

    public func setPresentation(_ global: LyricPresentation, overrides: [UUID: LyricPresentation]) {
        locked {
            globalPresentation = global
            presentationOverrides = overrides
            presentationRevision += 1
        }
    }

    public func presentBoundary(closing: Bool, at time: Double) {
        locked {
            let playback = playback(for: match(at: absolutePosition(at: time)))
            guard playback.song != nil else { return }
            selected = playback
            mode = .manual
            manualBoundary = closing ? .closingLine : .title
            manualIndex = closing ? playback.timeline.phrases.indices.last : playback.timeline.phrases.indices.first
        }
    }

    public func toggleTrigger(_ slot: Int, clip: StageTrigger, at time: Double) {
        locked {
            guard !fullBlack, stageMode != .standby else { return }
            let songID = playback(for: match(at: absolutePosition(at: time))).song?.id
            triggerPlayback.toggle(slot, clip: clip, at: time, songID: songID)
        }
    }

    // MARK: Output

    private func absolutePosition(at time: Double) -> Double? {
        source == .simulation ? clock.position(at: time) : engine.position(at: time)
    }

    private func match(at position: Double?) -> SongMatch {
        guard repertoire != nil, source == .ltc else { return .inactive }
        guard let position else { return .waiting }
        let rate = engine.configuration.rate
        let frame = Timecode(seconds: position, rate: rate).frameNumber(at: rate)
        var first: UUID?
        var overlaps: [UUID] = []
        for entry in ranges where entry.range.rate == rate && entry.range.contains(frame: frame) {
            if let first {
                if overlaps.isEmpty { overlaps.append(first) }
                overlaps.append(entry.id)
            } else {
                first = entry.id
            }
        }
        if !overlaps.isEmpty { return .ambiguous(overlaps) }
        return first.map(SongMatch.unique) ?? .outsideRanges
    }

    private func playback(for match: SongMatch) -> Playback {
        if mode == .manual || match == .inactive { return selected }
        return match.uniqueID.flatMap { repertoire?[$0] } ?? Self.empty
    }

    private func relativePosition(_ position: Double?, in playback: Playback) -> Double? {
        position.map { SyncEngine.difference($0, playback.origin) }
    }

    private func renderLocked(position: Double?, playback: Playback, at time: Double) -> RenderState {
        let timeline = playback.timeline
        let relative = relativePosition(position, in: playback)
        let index = mode == .manual ? manualIndex : relative.flatMap { timeline.index(at: $0) }
        let cue = relative.flatMap { offset -> SongCue? in
            guard let song = playback.song, !song.cues.isEmpty,
                  offset >= 0, offset < Song.maximumLength else { return nil }
            return song.cue(atFrame: Timecode(seconds: offset, rate: song.rate).frameNumber(at: song.rate))
        }
        let clip = triggerPlayback.visible(at: time, songID: playback.song?.id)
        let active = index.map { timeline.phrases[$0] }
        let previous = index.flatMap { timeline.phrases.indices.contains($0 - 1) ? timeline.phrases[$0 - 1] : nil }
        var next = index.flatMap { timeline.phrases.indices.contains($0 + 1) ? timeline.phrases[$0 + 1] : nil }
        var lyricState = StageLyricState.normal
        var replacement: String?
        var scrollProgress: Double?
        if let song = playback.song, let rules = presentationOverrides[song.id] ?? globalPresentation {
            let closing = song.timing?.lyricsEnd.map {
                SyncEngine.difference(Double($0.frameNumber(at: song.rate)) * song.rate.frameDuration, playback.origin)
            }
            let inClosing = relative.flatMap { value in closing.map { value >= $0 } } ?? false
            if mode == .manual && manualBoundary == .title {
                lyricState = .title
                replacement = song.title
            } else if (mode == .manual && manualBoundary == .closingLine) || (mode == .automatic && inClosing) {
                switch rules.closing {
                case .hold:
                    lyricState = .lastPhrase
                    let last = closing.flatMap { timeline.lastStarted(at: $0 - song.rate.frameDuration) }
                        ?? timeline.phrases.indices.last
                    replacement = last.map { timeline.phrases[$0].text } ?? ""
                case .hide:
                    lyricState = .hidden
                    replacement = ""
                case .line:
                    lyricState = .closingLine
                    replacement = ""
                }
            } else if mode == .automatic, let relative {
                let firstStart = timeline.phrases.first?.start ?? 0
                let titleStart = playback.range.map {
                    SyncEngine.difference(Double($0.start.frameNumber(at: song.rate)) * song.rate.frameDuration, playback.origin)
                } ?? 0
                let titleEnd = rules.title == .firstPhrase ? firstStart
                    : min(firstStart, titleStart + Double(max(0, rules.titleSeconds)))
                if relative >= titleStart, relative < titleEnd {
                    lyricState = .title
                    replacement = song.title
                } else if let active, rules.isInstrumental(position: relative, phrase: active, next: next) {
                    lyricState = .instrumental
                    replacement = ""
                    if let following = next, following.start - relative > Double(max(0, rules.anticipationSeconds)) {
                        next = nil
                    }
                }
            }
            if rules.scrollWithTimecode == true {
                if lyricState == .normal, let active {
                    scrollProgress = 0
                    if mode == .automatic, let relative, let next, !next.text.isEmpty {
                        scrollProgress = LyricPresentation.scrollProgress(position: relative, from: active.start, to: next.start)
                    }
                } else if lyricState == .instrumental, let relative, let next, rules.anticipationSeconds > 0 {
                    scrollProgress = LyricPresentation.scrollProgress(
                        position: relative, from: next.start - Double(rules.anticipationSeconds), to: next.start)
                }
            }
        }
        return RenderState(
            phraseIndex: index,
            text: index.map { timeline.phrases[$0].text } ?? "",
            style: index.map { timeline.phrases[$0].style } ?? LineStyle(),
            fullBlack: fullBlack,
            stageMode: stageMode,
            cueText: cue?.text ?? "",
            cueID: cue?.id,
            cueImage: cue?.image,
            songID: playback.song?.id,
            triggerSlot: clip == nil ? nil : triggerPlayback.slot,
            trigger: clip,
            nextText: next?.text ?? "",
            previousText: lyricState == .normal ? previous?.text ?? "" : "",
            scrollProgress: scrollProgress,
            scrollNext: scrollProgress == nil ? nil : next,
            cueAppearance: cue?.appearance,
            lyricState: lyricState,
            presentationText: replacement,
            localFormat: replacement == nil ? active?.localFormat : nil,
            presentationRevision: presentationRevision,
            timecode: position.map {
                let rate = source == .simulation ? playback.song?.rate ?? engine.configuration.rate : engine.configuration.rate
                return Timecode(seconds: $0, rate: rate).description
            } ?? "--:--:--:--",
            mode: mode,
            syncState: engine.state,
            source: source,
            contentRevision: playback.revision)
    }

    public func render(at time: Double) -> RenderState {
        locked {
            let position = absolutePosition(at: time)
            return renderLocked(position: position, playback: playback(for: match(at: position)), at: time)
        }
    }

    /// Call when the output has been given a new frame to present at `time`.
    /// Records the software scheduling error of each automatic phrase onset.
    public func presented(_ state: RenderState, at time: Double) {
        locked {
            guard state.mode == .automatic, state.showsLyrics, let index = state.phraseIndex else {
                lastPresented = nil
                return
            }
            let absolute = absolutePosition(at: time)
            let playback = playback(for: match(at: absolute))
            guard state.contentRevision == playback.revision,
                  playback.timeline.phrases.indices.contains(index) else { return }
            defer { lastPresented = (playback.revision, index) }
            // Only natural advances: not the first frame after a seek, jump or resync.
            guard lastPresented?.index != index, index > 0,
                  lastPresented == nil || lastPresented?.revision == playback.revision,
                  let position = relativePosition(absolute, in: playback) else { return }
            let error = position - playback.timeline.phrases[index].start
            guard error >= 0, error < 0.5 else { return }
            log.append(.init(time: time, kind: "onset", state: state.syncState.rawValue,
                             timecode: state.timecode, errorMilliseconds: error * 1000,
                             detail: "phrase \(index + 1)"))
        }
    }

    public func note(_ kind: String, _ detail: String, at time: Double) {
        locked { note(time, kind, detail) }
    }

    private func note(_ time: Double, _ kind: String, _ detail: String) {
        let timecode = absolutePosition(at: time)
            .map { Timecode(seconds: $0, rate: engine.configuration.rate).description } ?? ""
        log.append(.init(time: time, kind: kind, state: engine.state.rawValue,
                         timecode: timecode, errorMilliseconds: nil, detail: detail))
    }

    public func snapshot(at time: Double) -> ShowSnapshot {
        locked {
            let position = absolutePosition(at: time)
            let songMatch = match(at: position)
            let playback = playback(for: songMatch)
            return ShowSnapshot(render: renderLocked(position: position, playback: playback, at: time),
                         song: playback.song, phrases: playback.timeline.phrases, songMatch: songMatch,
                         songJumps: songJumps, level: level, counters: engine.counters,
                         residualMilliseconds: engine.lastResidual * 1000,
                         measuredFPS: frameInterval.map { 1 / $0 },
                         lastAcquisitionMilliseconds: lastAcquisition.map { $0 * 1000 },
                         simulationRunning: clock.isRunning,
                         p95ErrorMilliseconds: log.percentileError(0.95))
        }
    }

    public var logEntries: [DiagnosticsLog.Entry] { locked { log.entries } }

    /// `clock` turns a host time of the log into a wall clock time.
    public func exportCSV(metadata: [(String, String)], clock: ((Double) -> String)? = nil) -> String {
        locked {
            let c = engine.counters
            let p95 = log.percentileError(0.95).map { String(format: "%.1f", $0) } ?? "n/a"
            return log.csv(summary: metadata + [
                ("rate", "\(engine.configuration.rate.rawValue) NDF"),
                ("freewheel_ms", "\(Int(engine.configuration.freewheelDuration * 1000))"),
                ("damaged_signal_s", "\(Int(engine.configuration.damagedSignalDuration))"),
                ("device_input_latency_ms", String(format: "%.2f", deviceInputLatency * 1000)),
                ("input_trim_ms", String(format: "%.2f", inputTrim * 1000)),
                ("frames_accepted", "\(c.accepted)"), ("frames_rejected", "\(c.rejected)"),
                ("frames_missed", "\(c.missed)"), ("jumps", "\(c.jumps)"), ("dropouts", "\(c.dropouts)"),
                ("software_onset_error_p95_ms", p95),
                ("software_onset_error_max_ms", String(format: "%.1f", log.maximumErrorMilliseconds)),
                ("onset_samples", "\(log.errorSamples)"),
                ("log_entries_discarded", "\(log.discarded)"),
                ("audio_timing_gaps", "\(gaps)"),
                ("audio_timing_worst_gap_ms", String(format: "%.1f", worstGap * 1000)),
                ("note", "onset error is software scheduling only, not measured on the display")
            ], clock: clock)
        }
    }
}
