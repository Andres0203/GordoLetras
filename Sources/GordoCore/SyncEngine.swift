import Foundation

public enum SyncState: String, Sendable {
    case waiting = "Waiting"
    case locked = "Locked"
    case freewheel = "Freewheel"
    case hold = "Hold"
}

/// One decoded LTC frame, timestamped with the capture time of its last sample.
public struct LTCFrameEvent: Equatable, Sendable {
    public var timecode: Timecode
    /// Host time, in seconds, at which the frame finished (latency already compensated).
    public var endTime: Double
    public var dropFrame: Bool
    public var reverse: Bool

    public init(timecode: Timecode, endTime: Double, dropFrame: Bool = false, reverse: Bool = false) {
        self.timecode = timecode
        self.endTime = endTime
        self.dropFrame = dropFrame
        self.reverse = reverse
    }
}

public struct SyncConfiguration: Equatable, Sendable {
    public var rate: FrameRate
    /// Time without valid frames, measured from the last accepted one, before Hold.
    public var freewheelDuration: Double
    public var acquisitionFrames: Int
    /// Expected delay between capture and processing (one audio buffer).
    public var deliveryAllowance: Double
    /// How long to keep running, from the last accepted frame, while audio keeps
    /// arriving but cannot be decoded. Silence still holds after `freewheelDuration`.
    public var damagedSignalDuration: Double

    public init(rate: FrameRate = .fps25, freewheelDuration: Double = 0.2,
                acquisitionFrames: Int = 3, deliveryAllowance: Double = 0.012,
                damagedSignalDuration: Double = 12) {
        self.rate = rate
        self.freewheelDuration = freewheelDuration
        self.acquisitionFrames = acquisitionFrames
        self.deliveryAllowance = deliveryAllowance
        self.damagedSignalDuration = damagedSignalDuration
    }
}

public struct SyncCounters: Equatable, Sendable {
    public var accepted = 0
    public var rejected = 0
    public var missed = 0
    public var jumps = 0
    public var dropouts = 0
}

public struct SyncTransition: Equatable, Sendable {
    public var time: Double
    public var from: SyncState
    public var to: SyncState
    public var reason: String
}

/// LTC lock state machine. Pure value type: time is always supplied by the caller.
public struct SyncEngine: Sendable {
    public private(set) var configuration: SyncConfiguration
    public private(set) var state: SyncState = .waiting
    public private(set) var counters = SyncCounters()
    /// Residual of the latest accepted frame against the prediction, in seconds.
    public private(set) var lastResidual: Double = 0

    private var anchorTime = 0.0      // host time
    private var anchorPosition = 0.0  // timecode seconds at anchorTime
    private var heldPosition = 0.0
    private var signalTime = -Double.infinity
    private var candidate: (number: Int, time: Double, count: Int)?
    private var transitions: [SyncTransition] = []

    public init(configuration: SyncConfiguration = SyncConfiguration()) {
        self.configuration = configuration
    }

    public mutating func reset(configuration: SyncConfiguration? = nil, at time: Double = 0) {
        if let configuration { self.configuration = configuration }
        transition(to: .waiting, at: time, reason: "reset")
        candidate = nil
        signalTime = -Double.infinity
        counters = SyncCounters()
        lastResidual = 0
    }

    public mutating func setFreewheelDuration(_ seconds: Double) {
        configuration.freewheelDuration = max(0, seconds)
    }

    public mutating func setDamagedSignalDuration(_ seconds: Double) {
        configuration.damagedSignalDuration = max(0, seconds)
    }

    /// Audio at a level comparable to the timecode arrived up to `time`.
    public mutating func signalPresent(until time: Double) {
        signalTime = time
    }

    public mutating func setDeliveryAllowance(_ seconds: Double) {
        configuration.deliveryAllowance = max(0, seconds)
    }

    /// The source went away (device removed, capture restarted): freeze immediately.
    public mutating func signalLost(at time: Double) {
        candidate = nil
        guard state == .locked || state == .freewheel else { return }
        heldPosition = position(at: time) ?? anchorPosition
        counters.dropouts += 1
        transition(to: .hold, at: time, reason: "source lost")
    }

    public mutating func drainTransitions() -> [SyncTransition] {
        defer { transitions.removeAll() }
        return transitions
    }

    /// Timecode position, in seconds since midnight, predicted for `time`.
    /// Never runs further than the freewheel window past the last accepted frame,
    /// or past the last audio while the signal is only damaged.
    public func position(at time: Double) -> Double? {
        switch state {
        case .waiting:
            return nil
        case .hold:
            return heldPosition
        case .locked, .freewheel:
            let elapsed = min(time - anchorTime, allowedAge)
            return Self.wrap(anchorPosition + elapsed)
        }
    }

    public mutating func ingest(_ event: LTCFrameEvent) {
        let rate = configuration.rate
        advance(to: event.endTime)
        guard !event.dropFrame, !event.reverse, event.timecode.isValid(at: rate) else {
            counters.rejected += 1
            candidate = nil
            return
        }
        let number = event.timecode.frameNumber(at: rate)
        // The frame ends where the next one begins.
        let framePosition = Self.wrap(Double(number + 1) * rate.frameDuration)

        if state == .locked || state == .freewheel {
            let predicted = Self.wrap(anchorPosition + (event.endTime - anchorTime))
            let residual = Self.difference(framePosition, predicted)
            if abs(residual) < rate.frameDuration * 0.5 {
                let gap = Int(((event.endTime - anchorTime) / rate.frameDuration).rounded())
                counters.missed += max(0, gap - 1)
                counters.accepted += 1
                lastResidual = residual
                anchor(at: event.endTime, position: framePosition)
                candidate = nil
                transition(to: .locked, at: event.endTime, reason: "signal recovered")
                return
            }
        }

        // Acquisition, or a time jump: require consecutive coherent frames.
        if let previous = candidate,
           number == (previous.number + 1) % rate.framesPerDay,
           abs(event.endTime - previous.time - rate.frameDuration) < rate.frameDuration * 0.1 {
            candidate = (number, event.endTime, previous.count + 1)
        } else {
            candidate = (number, event.endTime, 1)
            if state != .waiting { counters.rejected += 1 }
        }
        var required = configuration.acquisitionFrames
        // Coasting over a damaged signal, the driver can replay audio a fraction of
        // a second old: a small jump then needs half a second of agreement.
        if state == .freewheel, event.endTime - anchorTime > coastLimit,
           abs(Self.difference(framePosition, Self.wrap(anchorPosition + (event.endTime - anchorTime)))) < 1 {
            required = rate.rawValue / 2
        }
        guard let current = candidate, current.count >= required else { return }

        var reason = "acquired"
        if state != .waiting {
            let reference = state == .hold ? heldPosition
                : Self.wrap(anchorPosition + (event.endTime - anchorTime))
            if abs(Self.difference(framePosition, reference)) > rate.frameDuration * 1.5 {
                counters.jumps += 1
                reason = "time jump"
            } else {
                reason = "reacquired"
            }
        }
        counters.accepted += current.count
        lastResidual = 0
        anchor(at: event.endTime, position: framePosition)
        candidate = nil
        if state == .locked {
            transitions.append(SyncTransition(time: event.endTime, from: .locked, to: .locked, reason: reason))
        } else {
            transition(to: .locked, at: event.endTime, reason: reason)
        }
    }

    /// Applies the time based transitions. Call periodically, also without audio.
    public mutating func advance(to time: Double) {
        guard state == .locked || state == .freewheel else { return }
        let age = time - anchorTime
        if age > allowedAge {
            heldPosition = Self.wrap(anchorPosition + allowedAge)
            if state == .locked { counters.dropouts += 1 }
            transition(to: .hold, at: time, reason: "freewheel expired")
        } else if age > lateThreshold, state == .locked {
            counters.dropouts += 1
            transition(to: .freewheel, at: time, reason: "frames late")
        }
    }

    /// Coasting limit, stretched while audio keeps arriving after the last frame.
    private var allowedAge: Double {
        let heard = signalTime - anchorTime
        guard heard > 0 else { return coastLimit }
        return min(heard + coastLimit, max(coastLimit, configuration.damagedSignalDuration))
    }

    /// Age at which the next frame is considered overdue.
    private var lateThreshold: Double {
        configuration.rate.frameDuration * 1.5 + configuration.deliveryAllowance
    }

    /// The freewheel window can never be shorter than the normal delivery delay.
    private var coastLimit: Double {
        max(configuration.freewheelDuration, lateThreshold)
    }

    private mutating func anchor(at time: Double, position: Double) {
        anchorTime = time
        anchorPosition = position
    }

    private mutating func transition(to new: SyncState, at time: Double, reason: String) {
        guard new != state else { return }
        transitions.append(SyncTransition(time: time, from: state, to: new, reason: reason))
        state = new
    }

    static func wrap(_ position: Double) -> Double {
        let r = position.truncatingRemainder(dividingBy: 86_400)
        return r < 0 ? r + 86_400 : r
    }

    /// Signed shortest difference a - b on the 24 h circle.
    static func difference(_ a: Double, _ b: Double) -> Double {
        var d = wrap(a - b)
        if d > 43_200 { d -= 86_400 }
        return d
    }
}
