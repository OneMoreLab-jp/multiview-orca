import XCTest
@testable import MultiviewCore

final class Open49ReportTests: XCTestCase {
    func test_閉じたものがあれば題名を読点でつなぐ() {
        let report = Open49Report(placed: 6, closedTitles: ["A · main", "B · x"])
        XCTAssertEqual(report.message, "49インチに6枚並べました（閉じた: A · main、B · x）")
        XCTAssertEqual(report.exitCode, 0)
    }

    func test_そろわなかったものを決まった順に続ける() {
        let report = Open49Report(placed: 5, closeFailed: 1, unmatched: 1, misplaced: 1, untouched: 1)
        XCTAssertEqual(report.message,
                       "49インチに5枚並べました。閉じられなかった: 1枚。並べられなかった: 2枚（見分けられない 1・位置が合わない 1）。触らなかった: 1枚")
        XCTAssertEqual(report.exitCode, 1)
    }

    func test_16枚を超えるときは上限を知らせる() {
        let report = Open49Report(placed: 16, overCapacity: true)
        XCTAssertEqual(report.message, "49インチに16枚並べました。49インチは16枚までです")
        XCTAssertEqual(report.exitCode, 1)
    }

    func test_触らなかったものだけなら失敗ではない() {
        let report = Open49Report(placed: 3, untouched: 2)
        XCTAssertEqual(report.message, "49インチに3枚並べました。触らなかった: 2枚")
        XCTAssertEqual(report.exitCode, 0)
    }

    func test_並べられなかった理由は3種類をこの順で出す() {
        let report = Open49Report(placed: 2, unmatched: 1, misplaced: 2, fullScreen: 1)
        XCTAssertEqual(report.message, "49インチに2枚並べました。並べられなかった: 4枚（見分けられない 1・位置が合わない 2・全画面 1）")
        XCTAssertEqual(report.exitCode, 1)
    }

    func test_全画面だけでも失敗にする() {
        let report = Open49Report(placed: 2, fullScreen: 1)
        XCTAssertEqual(report.message, "49インチに2枚並べました。並べられなかった: 1枚（全画面 1）")
        XCTAssertEqual(report.exitCode, 1)
    }

    func test_何もなければ見出しだけでexit0() {
        let report = Open49Report(placed: 0)
        XCTAssertEqual(report.message, "49インチに0枚並べました")
        XCTAssertEqual(report.exitCode, 0)
    }
}
