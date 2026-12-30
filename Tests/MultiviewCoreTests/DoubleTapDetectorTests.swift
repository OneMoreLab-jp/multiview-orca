import XCTest
@testable import MultiviewCore

final class DoubleTapDetectorTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    func testTwoTapsWithinThresholdFires() {
        var detector = DoubleTapDetector(threshold: 0.35)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertTrue(detector.registerTap(at: base.addingTimeInterval(0.2)))
    }

    func testTwoTapsBeyondThresholdDoesNotFire() {
        var detector = DoubleTapDetector(threshold: 0.35)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.5)))
        // 2回目は新しい1回目として扱われ、そこから閾値内なら成立する
        XCTAssertTrue(detector.registerTap(at: base.addingTimeInterval(0.7)))
    }

    func testResetClearsPendingTap() {
        var detector = DoubleTapDetector(threshold: 0.35)
        XCTAssertFalse(detector.registerTap(at: base))
        detector.reset() // 他のキー入力・他の修飾キー
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.2)))
    }

    func testFiringResetsSequence() {
        var detector = DoubleTapDetector(threshold: 0.35)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertTrue(detector.registerTap(at: base.addingTimeInterval(0.2)))
        // 3回目は新しい系列の1回目
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.4)))
    }
}

/// 3回押し。ダブルタップでの誤作動が多い人向けに、回数を増やせるようにしたもの。
final class TripleTapDetectorTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    func testThreeTapsWithinThresholdFires() {
        var detector = DoubleTapDetector(threshold: 0.35, requiredTaps: 3)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.2)))
        XCTAssertTrue(detector.registerTap(at: base.addingTimeInterval(0.4)))
    }

    /// 2回で止めても発動しない。これが誤作動を減らす肝。
    func testTwoTapsDoNotFire() {
        var detector = DoubleTapDetector(threshold: 0.35, requiredTaps: 3)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.2)))
    }

    /// 途中で間が空いたら、そこから数え直す。
    func testGapRestartsTheSequence() {
        var detector = DoubleTapDetector(threshold: 0.35, requiredTaps: 3)
        XCTAssertFalse(detector.registerTap(at: base))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.2)))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(0.9)))
        XCTAssertFalse(detector.registerTap(at: base.addingTimeInterval(1.1)))
        XCTAssertTrue(detector.registerTap(at: base.addingTimeInterval(1.3)))
    }
}
