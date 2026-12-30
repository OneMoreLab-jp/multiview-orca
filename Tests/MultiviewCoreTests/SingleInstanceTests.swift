import XCTest
@testable import MultiviewCore

final class SingleInstanceTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    func testKeepsRunningWhenNoOtherInstance() {
        let own = RunningInstance(processID: 100, launchDate: base)
        XCTAssertFalse(SingleInstance.shouldTerminate(own: own, others: []))
    }

    func testTerminatesWhenAnotherInstanceLaunchedEarlier() {
        let own = RunningInstance(processID: 200, launchDate: base)
        let other = RunningInstance(processID: 100, launchDate: base.addingTimeInterval(-60))
        XCTAssertTrue(SingleInstance.shouldTerminate(own: own, others: [other]))
    }

    func testKeepsRunningWhenOtherInstanceLaunchedLater() {
        let own = RunningInstance(processID: 100, launchDate: base)
        let other = RunningInstance(processID: 200, launchDate: base.addingTimeInterval(60))
        XCTAssertFalse(SingleInstance.shouldTerminate(own: own, others: [other]))
    }

    /// 同時起動でも双方が終了しないよう、勝者は一意に決まる。
    func testSimultaneousLaunchTerminatesExactlyOne() {
        let first = RunningInstance(processID: 100, launchDate: base)
        let second = RunningInstance(processID: 200, launchDate: base)

        XCTAssertFalse(SingleInstance.shouldTerminate(own: first, others: [second]))
        XCTAssertTrue(SingleInstance.shouldTerminate(own: second, others: [first]))
    }

    /// 起動時刻を取得できない相手には道を譲る(既に動いている側を残す)。
    func testTerminatesWhenOnlyOtherLaunchDateIsUnknown() {
        let own = RunningInstance(processID: 100, launchDate: base)
        let other = RunningInstance(processID: 200, launchDate: nil)
        XCTAssertTrue(SingleInstance.shouldTerminate(own: own, others: [other]))
    }

    /// 両方とも起動時刻が不明でも、双方が終了して誰も残らない事態を避ける。
    func testBothLaunchDatesUnknownTerminatesExactlyOne() {
        let lower = RunningInstance(processID: 100, launchDate: nil)
        let higher = RunningInstance(processID: 200, launchDate: nil)

        XCTAssertFalse(SingleInstance.shouldTerminate(own: lower, others: [higher]))
        XCTAssertTrue(SingleInstance.shouldTerminate(own: higher, others: [lower]))
    }

    /// 実行ファイルを直接起動するとLaunchServices経由でないため自分の起動時刻が取れない。
    /// 判定するのは常に「今起動した側」なので、不明なら自分が新しいとみなして譲る。
    func testTerminatesWhenOwnLaunchDateIsUnknown() {
        let own = RunningInstance(processID: 500, launchDate: nil)
        let other = RunningInstance(processID: 100, launchDate: base)
        XCTAssertTrue(SingleInstance.shouldTerminate(own: own, others: [other]))
    }

    func testKeepsRunningWhenOwnLaunchDateIsUnknownAndAloneOnMachine() {
        let own = RunningInstance(processID: 500, launchDate: nil)
        XCTAssertFalse(SingleInstance.shouldTerminate(own: own, others: []))
    }
}
