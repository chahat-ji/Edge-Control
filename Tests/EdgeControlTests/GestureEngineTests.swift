import XCTest
@testable import EdgeControl

final class GestureEngineTests: XCTestCase {
    func testClassifyEdgeRespectsWidthAndActiveArea() {
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.05, y: 0.4, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .left
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.94, y: 0.4, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .right
        )
        XCTAssertNil(
            GestureEngine.classifyEdge(x: 0.94, y: 0.70, edgeWidth: 0.12, activeArea: .bottomHalf, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true)
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.50, y: 0.95, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .top
        )
        XCTAssertEqual(
            GestureEngine.classifyEdge(x: 0.50, y: 0.04, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true),
            .bottom
        )
        XCTAssertNil(
            GestureEngine.classifyEdge(x: 0.50, y: 0.50, edgeWidth: 0.12, activeArea: .whole, leftEnabled: true, rightEnabled: true, topEnabled: true, bottomEnabled: true)
        )
    }

    func testClassifyCorners() {
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.05, y: 0.95), .topLeft)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.95, y: 0.95), .topRight)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.05, y: 0.05), .bottomLeft)
        XCTAssertEqual(GestureEngine.classifyCorner(x: 0.95, y: 0.05), .bottomRight)
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.50, y: 0.50))
        // Tighter cornerZone (0.14) keeps outer bottom strip taps clear for Previous/Next track
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.16, y: 0.05))
        XCTAssertNil(GestureEngine.classifyCorner(x: 0.84, y: 0.05))
    }

    func testStepMultiplierQuarterSteps() {
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: false, optionHeld: false), 1.0)
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: false, fineControlEnabled: true, shiftHeld: true, optionHeld: true), 0.25)
        XCTAssertEqual(GestureEngine.stepMultiplier(preciseSliding: true, fineControlEnabled: false, shiftHeld: false, optionHeld: false), 0.25)
    }

    func testElevenCornerActionsPresent() {
        XCTAssertEqual(CornerAction.allCases.count, 11)
    }

    func testUpdateVersionComparison() {
        XCTAssertTrue(UpdateChecker.isNewer(remote: "v1.2.0", current: "1.1.9"))
        XCTAssertTrue(UpdateChecker.isNewer(remote: "2.0.0", current: "1.9.9"))
        XCTAssertFalse(UpdateChecker.isNewer(remote: "v1.0.0", current: "1.0.0"))
        XCTAssertFalse(UpdateChecker.isNewer(remote: "0.9.5", current: "1.0.0"))
    }
}
