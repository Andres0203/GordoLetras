import XCTest
@testable import GordoCore

final class PaneLayoutTests: XCTestCase {
    private let columns = [PaneLayout.Pane(minimum: 158, ideal: 230, maximum: 370),
                           PaneLayout.Pane(minimum: 320, ideal: 510),
                           PaneLayout.Pane(minimum: 205, ideal: 290)]

    func testFlexiblePaneTakesWhatTheOthersLeave() {
        XCTAssertEqual(PaneLayout.sizes(columns, flexible: 1, available: 1030), [230, 510, 290])
        XCTAssertEqual(PaneLayout.sizes(columns, flexible: 1, available: 1430), [230, 910, 290])
    }

    func testChosenSizesSurviveAWindowResize() {
        var panes = columns
        panes[0].chosen = 300
        panes[2].chosen = 400
        XCTAssertEqual(PaneLayout.sizes(panes, flexible: 1, available: 1400), [300, 700, 400])
        // A narrow window shrinks the side panes, the last one first, without forgetting them.
        XCTAssertEqual(PaneLayout.sizes(panes, flexible: 1, available: 900), [300, 320, 280])
        XCTAssertEqual(PaneLayout.sizes(panes, flexible: 1, available: 1400), [300, 700, 400])
    }

    func testBelowTheMinimumsEveryPaneScales() {
        let sizes = PaneLayout.sizes(columns, flexible: 1, available: 341.5)
        XCTAssertEqual(sizes, [79, 160, 102.5])
    }

    func testDividerStopsAtTheLimitsOfBothNeighbours() {
        let sizes = [230.0, 510, 290]
        XCTAssertEqual(PaneLayout.moving(sizes, of: columns, divider: 0, by: 60), [290, 450, 290])
        XCTAssertEqual(PaneLayout.moving(sizes, of: columns, divider: 0, by: 500), [370, 370, 290])
        XCTAssertEqual(PaneLayout.moving(sizes, of: columns, divider: 0, by: -500), [158, 582, 290])
        XCTAssertEqual(PaneLayout.moving(sizes, of: columns, divider: 1, by: 500), [230, 595, 205])
        XCTAssertEqual(PaneLayout.moving(sizes, of: columns, divider: 2, by: 10), sizes)
    }
}
