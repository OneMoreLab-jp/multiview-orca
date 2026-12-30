import XCTest
@testable import MultiviewCore

@MainActor
final class RunGateTests: XCTestCase {
    func test_secondBeginWhileRunning_isRefused() {
        let gate = RunGate()
        XCTAssertTrue(gate.tryBegin())
        XCTAssertFalse(gate.tryBegin())
    }

    func test_afterEnd_canBeginAgain() {
        let gate = RunGate()
        XCTAssertTrue(gate.tryBegin())
        gate.end()
        XCTAssertTrue(gate.tryBegin())
    }
}
