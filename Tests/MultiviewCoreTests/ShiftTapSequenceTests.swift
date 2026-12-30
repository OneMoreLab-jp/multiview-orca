import AppKit
import XCTest
@testable import MultiviewCore

final class ShiftTapSequenceTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)
    private var sequence = ShiftTapSequence()
    private var time = Date()

    override func setUp() {
        sequence = ShiftTapSequence()
        time = t0
    }

    /// 0.1 秒進めてから、イベントを1つ渡す。
    private func send(_ kind: KeyEventKind, _ keyCode: UInt16,
                      _ modifiers: NSEvent.ModifierFlags, after: TimeInterval = 0.1) -> Bool {
        time = time.addingTimeInterval(after)
        return sequence.handle(kind: kind, keyCode: keyCode, modifiers: modifiers, at: time)
    }

    /// Shift を押して離す。それぞれの戻り値を返す。
    private func tap(_ keyCode: UInt16 = 56, after: TimeInterval = 0.1) -> [Bool] {
        [send(.flagsChanged, keyCode, [.shift], after: after),
         send(.flagsChanged, keyCode, [], after: after)]
    }

    func test_threeShiftTaps_firesOnThird() {
        let results = tap() + tap() + tap()
        XCTAssertEqual(results, [false, false, false, false, true, false])
    }

    func test_twoShiftTaps_doesNotFire() {
        XCTAssertFalse((tap() + tap()).contains(true))
    }

    func test_rightShiftCounts() {
        let results = tap(60) + tap(60) + tap(60)
        XCTAssertEqual(results, [false, false, false, false, true, false])
    }

    func test_tapsTooFarApart_doNotFire() {
        var results: [Bool] = []
        for _ in 0..<3 {
            results.append(send(.flagsChanged, 56, [.shift], after: 0.2))
            results.append(send(.flagsChanged, 56, [], after: 0.2))
        }
        XCTAssertFalse(results.contains(true))
    }

    func test_shiftLetterTyping_neverFires() {
        var results: [Bool] = []
        for _ in 0..<5 {
            results.append(send(.flagsChanged, 56, [.shift], after: 0.02))
            results.append(send(.keyDown, 0, [.shift], after: 0.02))
            results.append(send(.flagsChanged, 56, [], after: 0.02))
        }
        XCTAssertFalse(results.contains(true))
    }

    // 修飾キーの2件は 0.05 秒刻みにする。前後の Shift の間隔が閾値内でないと、時間切れだけで通ってしまう。
    func test_commandShift_resets() {
        var results = tap(after: 0.05) + tap(after: 0.05)
        results.append(send(.flagsChanged, 55, [.command], after: 0.05))
        results.append(send(.flagsChanged, 56, [.command, .shift], after: 0.05))
        results.append(send(.flagsChanged, 56, [.command], after: 0.05))
        results.append(send(.flagsChanged, 55, [], after: 0.05))
        results += tap(after: 0.05)
        XCTAssertFalse(results.contains(true))
    }

    func test_shiftThenCommand_resets() {
        var results = [send(.flagsChanged, 56, [.shift], after: 0.05)]
        results.append(send(.flagsChanged, 55, [.shift, .command], after: 0.05))
        results.append(send(.flagsChanged, 55, [.shift], after: 0.05))
        results.append(send(.flagsChanged, 56, [], after: 0.05))
        results += tap(after: 0.05) + tap(after: 0.05)
        XCTAssertFalse(results.contains(true))
    }

    func test_capsLockOn_firesOnThird() {
        var results: [Bool] = []
        for _ in 0..<3 {
            results.append(send(.flagsChanged, 56, [.shift, .capsLock]))
            results.append(send(.flagsChanged, 56, [.capsLock]))
        }
        XCTAssertEqual(results, [false, false, false, false, true, false])
    }

    func test_afterFiring_startsOver() {
        let fired = (1...6).filter { _ in tap().contains(true) }
        XCTAssertEqual(fired, [3, 6])
    }
}
