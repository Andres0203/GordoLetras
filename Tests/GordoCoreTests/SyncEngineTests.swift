import XCTest
@testable import GordoCore

final class SyncEngineTests: XCTestCase {
    private let rate = FrameRate.fps25

    private func event(_ number: Int, at time: Double, drop: Bool = false, reverse: Bool = false) -> LTCFrameEvent {
        LTCFrameEvent(timecode: Timecode(frameNumber: number, rate: rate), endTime: time,
                      dropFrame: drop, reverse: reverse)
    }

    /// Feeds `count` consecutive frames; returns the time of the last one.
    @discardableResult
    private func feed(_ engine: inout SyncEngine, from number: Int, count: Int, at time: Double) -> Double {
        for i in 0..<count { engine.ingest(event(number + i, at: time + Double(i) * 0.04)) }
        return time + Double(count - 1) * 0.04
    }

    func testAcquisitionNeedsThreeCoherentFrames() {
        var engine = SyncEngine()
        feed(&engine, from: 100, count: 2, at: 10)
        XCTAssertEqual(engine.state, .waiting)
        XCTAssertNil(engine.position(at: 10.1))
        engine.ingest(event(102, at: 10.08))
        XCTAssertEqual(engine.state, .locked)
        XCTAssertEqual(engine.position(at: 10.08)!, 103.0 / 25, accuracy: 1e-9)
        XCTAssertEqual(engine.position(at: 10.12)!, 104.0 / 25, accuracy: 1e-9)
    }

    func testIncoherentFramesDoNotAcquire() {
        var engine = SyncEngine()
        for (i, n) in [5, 9, 6, 6, 6, 8, 20].enumerated() {
            engine.ingest(event(n, at: 1 + Double(i) * 0.04))
        }
        XCTAssertEqual(engine.state, .waiting)
        // Right numbers, wrong cadence (30 fps timing with 25 fps configured).
        for i in 0..<10 { engine.ingest(event(i, at: 5 + Double(i) / 30)) }
        XCTAssertEqual(engine.state, .waiting)
    }

    func testRejectsDropFrameReverseAndOutOfRange() {
        var engine = SyncEngine()
        for i in 0..<5 { engine.ingest(event(i, at: Double(i) * 0.04, drop: true)) }
        for i in 0..<5 { engine.ingest(event(i, at: 1 + Double(i) * 0.04, reverse: true)) }
        engine.ingest(LTCFrameEvent(timecode: Timecode(frames: 27), endTime: 2))
        XCTAssertEqual(engine.state, .waiting)
        XCTAssertEqual(engine.counters.rejected, 11)
    }

    func testFreewheelThenHoldThenRecovery() {
        var engine = SyncEngine()
        let last = feed(&engine, from: 0, count: 10, at: 0)
        engine.advance(to: last + 0.05)
        XCTAssertEqual(engine.state, .locked)
        engine.advance(to: last + 0.1)
        XCTAssertEqual(engine.state, .freewheel)
        XCTAssertEqual(engine.position(at: last + 0.1)!, 0.4 + 0.1, accuracy: 1e-9)
        engine.advance(to: last + 0.199)
        XCTAssertEqual(engine.state, .freewheel)
        engine.advance(to: last + 0.201)
        XCTAssertEqual(engine.state, .hold)
        XCTAssertEqual(engine.position(at: last + 5)!, 0.6, accuracy: 1e-9)
        XCTAssertEqual(engine.counters.dropouts, 1)
        // From Hold a single frame is not enough.
        feed(&engine, from: 500, count: 2, at: last + 1)
        XCTAssertEqual(engine.state, .hold)
        engine.ingest(event(502, at: last + 1.08))
        XCTAssertEqual(engine.state, .locked)
    }

    func testOneMatchingFrameEndsFreewheel() {
        var engine = SyncEngine()
        let last = feed(&engine, from: 0, count: 5, at: 0)
        engine.advance(to: last + 0.11)
        XCTAssertEqual(engine.state, .freewheel)
        engine.ingest(event(7, at: last + 0.12))
        XCTAssertEqual(engine.state, .locked)
        XCTAssertEqual(engine.counters.missed, 2)
        XCTAssertEqual(engine.counters.jumps, 0)
    }

    func testFreewheelDurationIsConfigurable() {
        var engine = SyncEngine(configuration: .init(freewheelDuration: 1))
        let last = feed(&engine, from: 0, count: 5, at: 0)
        engine.advance(to: last + 0.9)
        XCTAssertEqual(engine.state, .freewheel)
        engine.advance(to: last + 1.01)
        XCTAssertEqual(engine.state, .hold)
    }

    func testJumpNeedsConfirmationAndSingleGlitchIsIgnored() {
        var engine = SyncEngine()
        var last = feed(&engine, from: 0, count: 10, at: 0)
        engine.ingest(event(9000, at: last + 0.04)) // glitch
        XCTAssertEqual(engine.position(at: last + 0.04)!, 11.0 / 25, accuracy: 1e-9)
        engine.ingest(event(11, at: last + 0.08))
        XCTAssertEqual(engine.counters.jumps, 0)
        last += 0.08
        feed(&engine, from: 5000, count: 2, at: last + 0.04)
        XCTAssertLessThan(engine.position(at: last + 0.08)!, 1)
        engine.ingest(event(5002, at: last + 0.12))
        XCTAssertEqual(engine.state, .locked)
        XCTAssertEqual(engine.counters.jumps, 1)
        XCTAssertEqual(engine.position(at: last + 0.12)!, 5003.0 / 25, accuracy: 1e-9)
    }

    func testMidnightWrap() {
        var engine = SyncEngine()
        let last = feed(&engine, from: rate.framesPerDay - 2, count: 6, at: 0)
        XCTAssertEqual(engine.state, .locked)
        XCTAssertEqual(engine.counters.jumps, 0)
        XCTAssertEqual(engine.position(at: last)!, 4.0 / 25, accuracy: 1e-9)
    }

    func testSourceLossHoldsImmediately() {
        var engine = SyncEngine()
        let last = feed(&engine, from: 0, count: 5, at: 0)
        engine.signalLost(at: last + 0.01)
        XCTAssertEqual(engine.state, .hold)
        engine.reset()
        XCTAssertEqual(engine.state, .waiting)
    }
}
