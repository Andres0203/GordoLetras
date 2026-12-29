import AppKit
import AVFoundation
import GordoAudio
import GordoCore
import ImageIO
import UniformTypeIdentifiers

struct ScreenInfo: Identifiable, Equatable {
    var id: String
    var name: String
    var external: Bool
    var mirrored: Bool
}

@MainActor
final class AppModel: ObservableObject {
    /// Starts empty: phrases come from the active song.
    let show = ShowController(timeline: PhraseTimeline(phrases: []))
    let library: LibraryModel
    private let output: OutputController
    private var captureSupervisor = CaptureSupervisor()
    private var outputSupervisor = OutputSupervisor()
    private var capture: Capture?
    private var halIDs: [String: HALDevice] = [:]
    private var systemListener: HALListener?
    private var deviceListeners: [HALListener] = []
    private var refreshTimer: Timer?
    private var interfaces: [NetworkInterface] = []
    private var lastNetworkCheck = -Double.infinity
    let defaults: UserDefaults
    /// Standby image and the backups made before opening a session.
    let dataFolder: URL
    /// Grows when a session is opened, so that open drafts are dropped.
    @Published var sessionRevision = 0

    @Published var devices: [InputDeviceInfo] = []
    @Published var screens: [ScreenInfo] = []
    @Published var snapshot: ShowSnapshot
    @Published private(set) var presentedState: RenderState?
    private var lastPreviewFrame = -Double.infinity
    @Published var capturing = false { didSet { updateLock() } }
    @Published var outputStatus = OutputSupervisor.Status.closed { didSet { updateLock() } }
    var captureRequested: Bool { captureSupervisor.isWanted }
    private func updateLock() {
        let locked = captureSupervisor.isWanted || outputStatus != .closed
        if library.live != locked { library.live = locked }
    }
    @Published var overruns: UInt64 = 0
    @Published var overloads = 0
    @Published var message = ""
    @Published private(set) var standbyImage: CGImage?
    @Published private(set) var triggers = Array(repeating: StageTrigger(), count: 8)

    func saveTrigger(_ trigger: StageTrigger, at slot: Int) {
        guard triggers.indices.contains(slot) else { return }
        triggers = StageTrigger.saving(trigger, at: slot, in: triggers)
        defaults.set(try? JSONEncoder().encode(triggers), forKey: "showTriggers")
    }

    func fireTrigger(_ slot: Int) {
        guard triggers.indices.contains(slot) else { return }
        let now = HostClock.now()
        show.toggleTrigger(slot, clip: triggers[slot], at: now)
        updatePlayback(at: now)
    }

    @Published private(set) var displayAppearance = DisplayAppearance()
    @Published private(set) var displayProfiles: [NamedDisplayProfile] = []

    func saveProfile(named name: String, appearance: DisplayAppearance, clock: ClockAppearance?) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        displayProfiles.append(NamedDisplayProfile(name: name, appearance: appearance, clock: clock))
        defaults.set(try? JSONEncoder().encode(displayProfiles), forKey: "namedDisplayProfiles")
    }
    @Published private(set) var songAppearances: [UUID: DisplayAppearance] = [:]
    @Published private(set) var clockAppearance = ClockAppearance()
    // An override of the existing stage message for this session. Profiles keep their saved text.
    @Published private var quickClockMessage: String?

    var programClockAppearance: ClockAppearance {
        guard let quickClockMessage else { return clockAppearance }
        var appearance = clockAppearance
        var style = appearance.message ?? ClockAppearance.ClockMessage()
        style.text = quickClockMessage
        appearance.message = style
        return appearance
    }

    func setQuickClockMessage(_ text: String) {
        quickClockMessage = text.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        output.clockAppearance = programClockAppearance
    }
    @Published private(set) var clockLabel = "00:00:00"
    @Published private(set) var clockRunning = false
    @Published var clockMode = ShowClock.Mode.elapsed { didSet { defaults.set(clockMode.rawValue, forKey: "clockMode") } }
    @Published var clockHours = 0 { didSet { defaults.set(clockHours, forKey: "clockHours") } }
    @Published var clockMinutes = 10 { didSet { defaults.set(clockMinutes, forKey: "clockMinutes") } }
    @Published var clockSeconds = 0 { didSet { defaults.set(clockSeconds, forKey: "clockSeconds") } }
    private var showClock = ShowClock()
    private var displayedClockSeconds: Int?
    private var displayedClockFormat: ShowClock.Format?

    func appearance(for songID: UUID?) -> DisplayAppearance {
        songID.flatMap { songAppearances[$0] } ?? displayAppearance
    }

    func saveDisplayAppearance(_ appearance: DisplayAppearance?, songID: UUID?, clock: ClockAppearance?) {
        if let songID {
            songAppearances[songID] = appearance
            defaults.set(try? JSONEncoder().encode(songAppearances), forKey: "songAppearances")
            output.songAppearances = songAppearances
        } else if let appearance {
            defaults.set(try? JSONEncoder().encode(appearance), forKey: "displayAppearance")
            displayAppearance = appearance
            output.appearance = appearance
        }
        if let clock {
            // A message saved in the profile replaces the quick one of this session.
            if clock.message != clockAppearance.message { quickClockMessage = nil }
            clockAppearance = clock
            defaults.set(try? JSONEncoder().encode(clock), forKey: "clockAppearance")
            output.clockAppearance = programClockAppearance
            updateClock(at: HostClock.now())
        }
        updatePresentationRules()
    }

    private func updatePresentationRules() {
        show.setPresentation(displayAppearance.effectiveRules, overrides: songAppearances.mapValues(\.effectiveRules))
        updatePlayback(at: HostClock.now())
    }

    func showSongBoundary(closing: Bool) {
        let now = HostClock.now()
        show.presentBoundary(closing: closing, at: now)
        updatePlayback(at: now)
    }

    /// Shows or hides the show clock on the output with a single action.
    func toggleClockOnOutput() {
        var clock = clockAppearance
        clock.visible.toggle()
        saveDisplayAppearance(nil, songID: nil, clock: clock)
    }

    func setClockFormat(_ format: ShowClock.Format) {
        var clock = clockAppearance
        clock.format = format
        saveDisplayAppearance(nil, songID: nil, clock: clock)
    }

    func resetClock() {
        let duration = ShowClock.duration(hours: clockHours, minutes: clockMinutes, seconds: clockSeconds)
        showClock.reset(mode: clockMode, seconds: duration)
        updateClock(at: HostClock.now())
    }

    func adjustRemainingClock() {
        let duration = ShowClock.duration(hours: clockHours, minutes: clockMinutes, seconds: clockSeconds)
        let now = HostClock.now()
        showClock.setRemaining(duration, at: now)
        updateClock(at: now)
    }

    func toggleClock() {
        let now = HostClock.now()
        showClock.toggle(at: now)
        updateClock(at: now)
    }

    private func updateClock(at now: Double) {
        showClock.stopAtEnd(at: now)
        let seconds = showClock.seconds(at: now)
        let format = clockAppearance.format ?? .hoursMinutesSeconds
        if seconds != displayedClockSeconds || format != displayedClockFormat {
            displayedClockSeconds = seconds
            displayedClockFormat = format
            clockLabel = ShowClock.label(seconds, format: format)
        }
        if clockRunning != showClock.isRunning { clockRunning = showClock.isRunning }
        let visibleLabel = clockAppearance.visible ? clockLabel : ""
        if output.clockText != visibleLabel { output.clockText = visibleLabel }
    }

    @Published var deviceUID: String { didSet { defaults.set(deviceUID, forKey: "device"); selectionChanged() } }
    @Published var channel: Int { didSet { defaults.set(channel, forKey: "channel"); selectionChanged() } }
    @Published var screenID: String { didSet { defaults.set(screenID, forKey: "screen") } }
    @Published var rate: FrameRate {
        didSet {
            defaults.set(rate.rawValue, forKey: "rate")
            guard oldValue != rate else { return }
            show.configure(rate: rate, at: HostClock.now())
            // Restart so the decoder is rebuilt for the new rate.
            restartCapture()
        }
    }
    @Published var freewheelMs: Double {
        didSet { defaults.set(freewheelMs, forKey: "freewheel"); show.setFreewheel(seconds: freewheelMs / 1000, at: HostClock.now()) }
    }
    @Published var damagedSeconds: Double {
        didSet { defaults.set(damagedSeconds, forKey: "damagedSignal"); show.setDamagedSignal(seconds: damagedSeconds, at: HostClock.now()) }
    }
    @Published var inputTrimMs: Double { didSet { defaults.set(inputTrimMs, forKey: "inputTrim"); applyLatency() } }
    @Published var outputOffsetMs: Double {
        didSet { defaults.set(outputOffsetMs, forKey: "outputOffset"); output.offset = outputOffsetMs / 1000 }
    }
    @Published var showOutputTimecode = false { didSet { output.showTimecode = showOutputTimecode } }
    @Published var source = TimeSource.ltc { didSet { show.setSource(source, at: HostClock.now()) } }

    init(defaults: UserDefaults = .standard, songsDirectory: URL? = nil) {
        self.defaults = defaults
        dataFolder = songsDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GordoLetras", isDirectory: true)
        output = OutputController(show: show)
        library = LibraryModel(defaults: defaults, songsDirectory: songsDirectory)
        snapshot = show.snapshot(at: HostClock.now())
        deviceUID = defaults.string(forKey: "device") ?? ""
        channel = defaults.integer(forKey: "channel")
        screenID = defaults.string(forKey: "screen") ?? ""
        rate = FrameRate(rawValue: defaults.integer(forKey: "rate")) ?? .fps25
        freewheelMs = defaults.object(forKey: "freewheel") as? Double ?? 200
        damagedSeconds = defaults.object(forKey: "damagedSignal") as? Double ?? 12
        inputTrimMs = defaults.double(forKey: "inputTrim")
        outputOffsetMs = defaults.double(forKey: "outputOffset")
    }

    func launch() {
        show.configure(rate: rate, at: HostClock.now())
        show.setFreewheel(seconds: freewheelMs / 1000, at: HostClock.now())
        show.setDamagedSignal(seconds: damagedSeconds, at: HostClock.now())
        library.onApplyToStage = { [weak self] songs, id in
            guard let self else { return }
            self.show.setRepertoire(songs, applying: id)
            self.updatePlayback(at: HostClock.now())
        }
        library.onSongsChanged = { [weak self] songs in self?.show.setRepertoire(songs) }
        library.captureTimecode = { [weak self] rate in
            guard let self, self.source == .ltc, self.rate == rate else { return nil }
            let state = self.show.render(at: HostClock.now())
            guard state.syncState == .locked else { return nil }
            return Timecode(state.timecode, rate: rate)
        }
        library.onSelectSong = { [weak self] id in self?.selectSong(id) }
        show.setRepertoire(library.songs)
        library.restoreSelection()
        loadSettings()
        output.onProgramState = { [weak self] state in
            guard let self, self.presentedState != state else { return }
            let now = HostClock.now()
            if let state, state.scrollProgress != nil, let previous = self.presentedState,
               state.outputKey(includingTimecode: false, includingScroll: false)
               == previous.outputKey(includingTimecode: false, includingScroll: false),
               now - self.lastPreviewFrame < 1.0 / 25 { return }
            self.lastPreviewFrame = now
            self.presentedState = state
        }
        output.onEscape = { [weak self] in self?.closeOutput() }

        systemListener = .devices { [weak self] in self?.refreshDevices() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        refreshDevices()
        refreshScreens()

        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    /// Everything kept in the preferences, at launch and after opening a session.
    /// A missing value means the default one.
    func loadSettings() {
        func stored<Value: Decodable>(_ type: Value.Type, _ key: String) -> Value? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
        }
        let device = defaults.string(forKey: "device") ?? ""
        if deviceUID != device { deviceUID = device }
        let input = defaults.integer(forKey: "channel")
        if channel != input { channel = input }
        screenID = defaults.string(forKey: "screen") ?? ""
        rate = FrameRate(rawValue: defaults.integer(forKey: "rate")) ?? .fps25
        freewheelMs = defaults.object(forKey: "freewheel") as? Double ?? 200
        damagedSeconds = defaults.object(forKey: "damagedSignal") as? Double ?? 12
        inputTrimMs = defaults.double(forKey: "inputTrim")
        outputOffsetMs = defaults.double(forKey: "outputOffset")
        applyLatency()
        output.offset = outputOffsetMs / 1000

        let clips = stored([StageTrigger].self, "showTriggers")
        triggers = clips?.count == 8 ? clips! : Array(repeating: StageTrigger(), count: 8)
        displayProfiles = stored([NamedDisplayProfile].self, "namedDisplayProfiles") ?? []
        displayAppearance = stored(DisplayAppearance.self, "displayAppearance") ?? DisplayAppearance()
        output.appearance = displayAppearance
        songAppearances = stored([UUID: DisplayAppearance].self, "songAppearances") ?? [:]
        output.songAppearances = songAppearances
        quickClockMessage = nil
        clockAppearance = stored(ClockAppearance.self, "clockAppearance") ?? ClockAppearance()
        output.clockAppearance = clockAppearance
        clockMode = defaults.string(forKey: "clockMode").flatMap(ShowClock.Mode.init(rawValue:)) ?? .elapsed
        clockHours = defaults.integer(forKey: "clockHours")
        clockMinutes = defaults.object(forKey: "clockMinutes") as? Int ?? 10
        clockSeconds = defaults.integer(forKey: "clockSeconds")
        resetClock()
        updatePresentationRules()

        standbyImage = CGImageSourceCreateWithURL(standbyURL as CFURL, nil)
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        output.standbyImage = standbyImage
    }

    private func refresh() {
        let now = HostClock.now()
        show.tick(at: now)
        updatePlayback(at: now)
        updateClock(at: now)
        let updatedOverruns = capture?.overruns ?? 0
        if overruns != updatedOverruns { overruns = updatedOverruns }
        for failure in show.takeCaptures() { save(failure) }
        if now - lastNetworkCheck >= 2 { checkNetwork(at: now) }
    }

    private func checkNetwork(at now: Double) {
        lastNetworkCheck = now
        let found = NetworkStatus.interfaces().map {
            NetworkInterface(name: $0.name, isActive: $0.isActive, megabits: $0.megabits,
                             inputErrors: $0.inputErrors, outputErrors: $0.outputErrors, inputDrops: $0.inputDrops)
        }
        for change in NetworkInterface.changes(from: interfaces, to: found) {
            show.note("network", change, at: now)
        }
        interfaces = found
    }

    // MARK: Audio

    var selectedDevice: InputDeviceInfo? { devices.first { $0.uid == deviceUID } }

    func startCapture() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            Task { @MainActor in
                guard granted else {
                    self.message = "Sin permiso de entrada de audio: Ajustes del Sistema › Privacidad › Micrófono."
                    return
                }
                self.message = ""
                self.captureSupervisor.setWanted(true)
                self.selectionChanged()
            }
        }
    }

    func stopCapture() {
        captureSupervisor.setWanted(false)
        reconcile()
    }

    private func restartCapture() {
        guard captureSupervisor.isWanted else { return }
        captureSupervisor.setWanted(false)
        reconcile()
        captureSupervisor.setWanted(true)
        reconcile()
    }

    private func selectionChanged() {
        captureSupervisor.select(uid: deviceUID, channel: channel)
        applyLatency()
        reconcile()
    }

    func refreshDevices() {
        let found = HAL.inputDevices()
        halIDs = Dictionary(found.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        let previous = devices
        devices = found.map {
            InputDeviceInfo(uid: $0.uid, name: $0.name, inputChannels: $0.inputChannels,
                            sampleRate: $0.sampleRate, bufferFrames: $0.bufferFrames,
                            latencyFrames: $0.latencyFrames)
        }
        for change in InputDeviceInfo.changes(from: previous, to: devices) {
            show.note("device", change, at: HostClock.now())
        }
        captureSupervisor.select(uid: deviceUID, channel: channel)
        applyLatency()
        reconcile()
    }

    private func reconcile() {
        for action in captureSupervisor.reconcile(devices: devices) {
            switch action {
            case .none:
                break
            case .stop(let reason):
                deviceListeners = []
                capture?.stop()
                capture = nil
                show.inputStopped(reason: reason, at: HostClock.now())
                message = "Captura detenida: \(reason)"
            case .start(let info, let channel):
                start(info, channel: channel)
            }
        }
        capturing = capture != nil
    }

    private func start(_ info: InputDeviceInfo, channel: Int) {
        guard let device = halIDs[info.uid] else {
            captureSupervisor.startFailed()
            return
        }
        show.inputStarted(sampleRate: info.sampleRate, bufferFrames: info.bufferFrames, at: HostClock.now())
        let show = self.show
        do {
            capture = try Capture(
                device: device.id, channel: channel,
                onBlock: { samples, index, time in show.process(samples, sampleIndex: index, time: time) },
                onIdle: { show.tick(at: HostClock.now()) })
            deviceListeners = HALListener.changes(
                of: device.id,
                changed: { [weak self] in Task { @MainActor in self?.refreshDevices() } },
                overload: { [weak self] in
                    Task { @MainActor in
                        self?.overloads += 1
                        show.note("overload", "Core Audio processor overload", at: HostClock.now())
                    }
                })
            message = ""
        } catch {
            captureSupervisor.startFailed()
            show.inputStopped(reason: "\(error)", at: HostClock.now())
            message = "No se pudo iniciar la captura: \(error)"
        }
    }

    private func applyLatency() {
        let latency = selectedDevice.map { $0.sampleRate > 0 ? Double($0.latencyFrames) / $0.sampleRate : 0 } ?? 0
        show.setLatency(deviceInput: latency, inputTrim: inputTrimMs / 1000)
    }

    // MARK: Song

    func selectSong(_ id: UUID?) {
        let now = HostClock.now()
        show.selectSong(id, at: now)
        library.rememberSelection(id)
        updatePlayback(at: now)
    }

    private func updatePlayback(at now: Double) {
        let next = show.snapshot(at: now)
        if library.active != next.song { library.setOnStage(next.song) }
        if snapshot != next { snapshot = next }
    }

    // MARK: Output

    func refreshScreens() {
        screens = NSScreen.screens.compactMap { screen in
            guard let id = screen.stableID, let display = screen.displayID else { return nil }
            return ScreenInfo(id: id, name: screen.localizedName,
                              external: CGDisplayIsBuiltin(display) == 0,
                              mirrored: CGDisplayIsInMirrorSet(display) != 0)
        }
        // Preselect an external, non primary display when nothing was chosen yet.
        if screenID.isEmpty {
            screenID = NSScreen.screens.dropFirst().compactMap(\.stableID).first ?? ""
        }
    }

    func openOutput() {
        guard !screenID.isEmpty else { return }
        apply(outputSupervisor.open(id: screenID, available: screens.map(\.id)))
    }

    func closeOutput() { apply(outputSupervisor.close()) }

    private func screensChanged() {
        refreshScreens()
        apply(outputSupervisor.screensChanged(available: screens.map(\.id)))
    }

    private func apply(_ action: OutputSupervisor.Action) {
        switch action {
        case .none:
            break
        case .hide:
            output.hide()
        case .show(let id):
            if let screen = NSScreen.screens.first(where: { $0.stableID == id }) {
                output.present(on: screen)
            }
        }
        if outputStatus != outputSupervisor.status {
            outputStatus = outputSupervisor.status
            show.note("output", outputStatus.rawValue, at: HostClock.now())
        }
    }

    // MARK: Operator

    func previous() { show.previousPhrase(at: HostClock.now()) }
    func next() { show.nextPhrase(at: HostClock.now()) }
    func select(phrase index: Int, revision: Int) {
        show.selectPhrase(index, revision: revision, at: HostClock.now())
    }
    func toggleBlack() {
        let now = HostClock.now()
        show.setFullBlack(!snapshot.render.fullBlack, at: now)
        updatePlayback(at: now)
    }

    func showLyrics() {
        let now = HostClock.now()
        show.setStageMode(.lyrics, at: now)
        show.setFullBlack(false, at: now)
        updatePlayback(at: now)
    }

    func toggleStageMode(_ mode: StageMode) {
        let now = HostClock.now()
        show.setStageMode(snapshot.render.stageMode == mode ? .lyrics : mode, at: now)
        updatePlayback(at: now)
    }

    var standbyURL: URL { dataFolder.appendingPathComponent("Standby.png") }

    func chooseStandbyImage() {
        guard !library.live else {
            message = "Para cambiar la imagen de Standby, detén la captura y cierra la salida."
            return
        }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.begin { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, result == .OK, !self.library.live, let url = panel.url else { return }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 3840
                ]
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else {
                    self.message = "No se pudo leer la imagen de Standby."
                    return
                }
                do {
                    let destination = self.standbyURL
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)
                    try data.write(to: destination, options: .atomic)
                    self.standbyImage = image
                    self.output.standbyImage = image
                    self.message = "Imagen de Standby guardada."
                } catch {
                    self.message = "No se pudo guardar la imagen de Standby: \(error.localizedDescription)"
                }
            }
        }
    }
    func resync() {
        message = show.resync(at: HostClock.now()) ? "" : "Resincronización rechazada: sin LTC activo."
    }
    func toggleSimulation() {
        let now = HostClock.now()
        snapshot.simulationRunning ? show.simulationPause(at: now) : show.simulationStart(at: now)
    }
    func seekSimulation(to seconds: Double) { show.simulationSeek(to: seconds, at: HostClock.now()) }

    func exportDiagnostics() {
        // Not modal: the show keeps running behind the panel.
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "gordoletras-log-\(Self.stamp("yyyyMMdd-HHmm", Date())).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.begin { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                do {
                    try self.logText().write(to: url, atomically: true, encoding: .utf8)
                    self.message = "Log exportado."
                } catch {
                    self.message = "No se pudo exportar: \(error.localizedDescription)"
                }
            }
        }
    }

    static var capturesFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GordoLetras/Captures", isDirectory: true)
    }

    /// Writes the audio around a failure without holding up the interface.
    private func save(_ failure: InputCapture) {
        let name = "fallo-\(Self.stamp("yyyyMMdd-HHmmss", Date()))"
        let folder = Self.capturesFolder
        show.note("capture", "saving \(name)", at: HostClock.now())
        message = "Fallo de sincronización grabado: \(name)"
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try failure.wav().write(to: folder.appendingPathComponent("\(name).wav"), options: .atomic)
                try failure.blockList().write(to: folder.appendingPathComponent("\(name)-bloques.csv"),
                                              atomically: true, encoding: .utf8)
            } catch {
                Task { @MainActor in self?.message = "No se pudo grabar el fallo: \(error.localizedDescription)" }
            }
        }
    }

    func showCaptures() {
        try? FileManager.default.createDirectory(at: Self.capturesFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Self.capturesFolder)
    }

    /// The log lives in memory: keep a copy of the last session when quitting.
    func saveSessionLog() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = support.appendingPathComponent("GordoLetras/Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("sesion-\(Self.stamp("yyyyMMdd-HHmmss", Date())).csv")
        try? logText().write(to: file, atomically: true, encoding: .utf8)
    }

    private static func stamp(_ format: String, _ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private func logText() -> String {
        let device = selectedDevice
        let screen = screens.first { $0.id == screenID }
        let host = HostClock.now(), date = Date()
        // Built in steps: a single literal is too much for the Swift type checker.
        var metadata: [(String, String)] = [
            ("exported_at", Self.stamp("yyyy-MM-dd HH:mm:ss Z", date)),
            ("app", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"),
            ("build", Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev"),
            ("macos", ProcessInfo.processInfo.operatingSystemVersionString),
            ("device", device?.name ?? "n/a"),
            ("channel", "\(channel + 1)"),
            ("sample_rate", device.map { "\(Int($0.sampleRate))" } ?? "n/a"),
            ("buffer_frames", device.map { "\($0.bufferFrames)" } ?? "n/a"),
            ("screen", screen?.name ?? "n/a"),
            ("output_offset_ms", "\(outputOffsetMs)"),
            ("song_loaded", library.active == nil ? "no" : "yes"),
            ("ring_overruns", "\(overruns)"),
            ("device_overloads", "\(overloads)")
        ]
        for input in devices { metadata.append(("audio_input", input.summary)) }
        for interface in interfaces { metadata.append(("network_interface", interface.summary)) }
        return show.exportCSV(metadata: metadata) { time in
            Self.stamp("HH:mm:ss.SSS", date.addingTimeInterval(time - host))
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Survives reconnection, unlike the display ID.
    var stableID: String? {
        guard let displayID else { return nil }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return "display-\(displayID)"
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
