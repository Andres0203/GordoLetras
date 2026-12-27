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

/// What the output must show for a given presentation time.
public struct RenderState: Equatable, Sendable {
    public var phraseIndex: Int?
    public var text: String
    public var style = LineStyle()
    public var fullBlack: Bool
    public var timecode: String
    public var mode: FollowMode
    public var syncState: SyncState
    public var source: TimeSource
    /// Changes when the song does, even if the phrase number stays the same.
    public var contentRevision = 0

    /// The output is redrawn only when this changes.
    public func outputKey(includingTimecode: Bool) -> String {
        "\(contentRevision)|\(fullBlack)|\(phraseIndex ?? -1)|\(includingTimecode ? timecode : "")"
    }
}

public struct ShowSnapshot: Equatable, Sendable {
    public var render: RenderState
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
    private var origin = 0.0
    private var timeline: PhraseTimeline
    private var contentRevision = 0

    private var level = SignalLevel()
    private var expectedSampleIndex: Int64?
    private var previousFrameEnd: Double?
    private var frameInterval: Double?
    private var signalStartedAt: Double?
    private var lastAcquisition: Double?
    private var lastPresented: Int?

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
        self.timeline = timeline
        self.log = DiagnosticsLog(capacity: logCapacity)
    }

    public var phrases: [Phrase] { locked { timeline.phrases } }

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
            timeline = song?.timeline() ?? PhraseTimeline(phrases: [])
            origin = song?.startSeconds ?? 0
            clock.pause(at: time)
            clock.seek(to: origin, at: time)
            contentRevision += 1
            mode = .automatic
            manualIndex = nil
            lastPresented = nil
            note(time, "operator", song == nil ? "song deactivated"
                 : "song activated, \(timeline.phrases.count) phrases")
        }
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
        locked { origin = Double(timecode.frameNumber(at: engine.configuration.rate)) * engine.configuration.rate.frameDuration }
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
                engine.ingest(LTCFrameEvent(timecode: timecode, endTime: end,
                                            dropFrame: dropFrame, reverse: reverse))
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
            source = new
            if new == .ltc { clock.pause(at: time) }
            lastPresented = nil
            note(time, "operator", "source \(new.rawValue)")
        }
    }

    public func simulationStart(at time: Double) { locked { clock.start(at: time) } }
    public func simulationPause(at time: Double) { locked { clock.pause(at: time) } }

    /// Seeks relative to the timeline origin.
    public func simulationSeek(to seconds: Double, at time: Double) {
        locked { clock.seek(to: origin + seconds, at: time) }
    }

    /// The operator picked a phrase from the list: same priority as stepping.
    public func selectPhrase(_ index: Int, at time: Double) {
        locked {
            guard timeline.phrases.indices.contains(index) else { return }
            manualIndex = index
            mode = .manual
            note(time, "operator", "manual phrase \(index + 1)")
        }
    }

    /// Manual navigation always wins over the time source until resync.
    public func nextPhrase(at time: Double) { step(1, at: time) }
    public func previousPhrase(at time: Double) { step(-1, at: time) }

    private func step(_ delta: Int, at time: Double) {
        locked {
            guard !timeline.phrases.isEmpty else { return }
            let current: Int
            if mode == .manual {
                current = manualIndex ?? -1
            } else if let position = relativePosition(at: time), let i = timeline.lastStarted(at: position) {
                // In a gap "previous" returns to the phrase just heard.
                current = delta < 0 && timeline.index(at: position) == nil ? i + 1 : i
            } else {
                current = -1
            }
            manualIndex = min(max(current + delta, 0), timeline.phrases.count - 1)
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
                lastPresented = nil
            }
            note(time, "operator", available ? "resync" : "resync refused: \(engine.state.rawValue)")
            return available
        }
    }

    public func setFullBlack(_ on: Bool, at time: Double) {
        locked {
            fullBlack = on
            note(time, "operator", on ? "full black on" : "full black off")
        }
    }

    // MARK: Output

    private func absolutePosition(at time: Double) -> Double? {
        source == .simulation ? clock.position(at: time) : engine.position(at: time)
    }

    private func relativePosition(at time: Double) -> Double? {
        absolutePosition(at: time).map { SyncEngine.difference($0, origin) }
    }

    private func renderLocked(at time: Double) -> RenderState {
        let position = relativePosition(at: time)
        let index = mode == .manual ? manualIndex : position.flatMap { timeline.index(at: $0) }
        return RenderState(
            phraseIndex: index,
            text: index.map { timeline.phrases[$0].text } ?? "",
            style: index.map { timeline.phrases[$0].style } ?? LineStyle(),
            fullBlack: fullBlack,
            timecode: absolutePosition(at: time)
                .map { Timecode(seconds: $0, rate: engine.configuration.rate).description } ?? "--:--:--:--",
            mode: mode,
            syncState: engine.state,
            source: source,
            contentRevision: contentRevision)
    }

    public func render(at time: Double) -> RenderState {
        locked { renderLocked(at: time) }
    }

    /// Call when the output has been given a new frame to present at `time`.
    /// Records the software scheduling error of each automatic phrase onset.
    public func presented(_ state: RenderState, at time: Double) {
        locked {
            guard state.mode == .automatic, !state.fullBlack, let index = state.phraseIndex else {
                lastPresented = nil
                return
            }
            defer { lastPresented = index }
            // Only natural advances: not the first frame after a seek, jump or resync.
            guard lastPresented != index, index > 0,
                  let position = relativePosition(at: time) else { return }
            let error = position - timeline.phrases[index].start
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
            ShowSnapshot(render: renderLocked(at: time), level: level, counters: engine.counters,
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
