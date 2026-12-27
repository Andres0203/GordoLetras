import XCTest
@testable import GordoCore

final class PresentationClockTests: XCTestCase {
    func testImplausibleDisplayTimestampsNeverMoveTheShow() {
        var clock = PresentationClock()
        XCTAssertEqual(clock.target(reported: 1000.047, now: 1000), 1000.047, accuracy: 1e-9)
        // Values observed on a macOS CI display: -72 s, +353 s and -5 s.
        for offset in [-71.9, 353.4, -5.3, 0.218] {
            XCTAssertEqual(clock.target(reported: 1001 + offset, now: 1001), 1001.047, accuracy: 1e-9)
        }
        XCTAssertEqual(clock.target(reported: nil, now: 1002), 1002.047, accuracy: 1e-9)
        XCTAssertEqual(clock.rejected, 5)
    }
}
