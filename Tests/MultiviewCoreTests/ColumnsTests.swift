import XCTest
@testable import MultiviewCore

final class ColumnsTests: XCTestCase {
    private let g = #"{"type":"group","groupId":"g","activeTabId":"t","tabs":[]}"#

    private func split(_ direction: String, _ a: String, _ b: String) -> String {
        #"{"type":"split","direction":"\#(direction)","first":\#(a),"second":\#(b)}"#
    }

    private func layout(_ id: String, root: String) -> String {
        #"{"worktreeId":"\#(id)","worktreePath":"/p","root":\#(root)}"#
    }

    private func envelope(_ layouts: [String]) -> Data {
        Data(#"{"ok":true,"result":{"terminals":[],"visualLayouts":[\#(layouts.joined(separator: ","))],"totalCount":0,"truncated":false}}"#.utf8)
    }

    private func counts(root: String) throws -> [String: Int] {
        try ColumnCount.decode(envelope([layout("w1", root: root)]))
    }

    func test_group1つは1列() throws {
        XCTAssertEqual(try counts(root: g), ["w1": 1])
    }

    func test_横に4つ並ぶ木は4列() throws {
        let two = split("horizontal", g, g)
        XCTAssertEqual(try counts(root: split("horizontal", two, two)), ["w1": 4])
    }

    func test_verticalの中のhorizontal2列は2列() throws {
        XCTAssertEqual(try counts(root: split("vertical", split("horizontal", g, g), g)), ["w1": 2])
    }

    func test_知らない向きは大きいほう() throws {
        XCTAssertEqual(try counts(root: split("diagonal", split("horizontal", g, g), g)), ["w1": 2])
    }

    func test_知らないtypeは1列() throws {
        XCTAssertEqual(try counts(root: #"{"type":"browser"}"#), ["w1": 1])
    }

    func test_9列は8になる() throws {
        var root = g
        for _ in 0..<8 { root = split("horizontal", root, g) }
        XCTAssertEqual(try counts(root: root), ["w1": ColumnCount.maxColumns])
        XCTAssertEqual(ColumnCount.maxColumns, 8)
    }

    func test_複数のworktreeを読み分ける() throws {
        let two = split("horizontal", g, g)
        let data = envelope([layout("w1", root: split("horizontal", two, two)), layout("w2", root: g)])
        XCTAssertEqual(try ColumnCount.decode(data), ["w1": 4, "w2": 1])
    }

    func test_同じworktreeIdは先のもの() throws {
        let data = envelope([layout("w1", root: split("horizontal", g, g)), layout("w1", root: g)])
        XCTAssertEqual(try ColumnCount.decode(data), ["w1": 2])
    }

    func test_読めないrootの1件は飛ばす() throws {
        let data = envelope([
            layout("bad", root: #""oops""#),
            #"{"worktreeId":"noroot","worktreePath":"/p"}"#,
            layout("w2", root: split("horizontal", g, g)),
        ])
        XCTAssertEqual(try ColumnCount.decode(data), ["w2": 2])
    }

    func test_片方の子だけ読めればそれを使う() throws {
        let half = #"{"type":"split","direction":"horizontal","first":\#(split("horizontal", g, g))}"#
        XCTAssertEqual(try counts(root: half), ["w1": 2])
        XCTAssertEqual(try counts(root: #"{"type":"split"}"#), ["w1": 1])
        XCTAssertEqual(try counts(root: #"{"type":"split","first":\#(g),"second":\#(g)}"#), ["w1": 1])
    }

    func test_okがfalseならthrow() {
        XCTAssertThrowsError(try ColumnCount.decode(Data(#"{"ok":false}"#.utf8)))
        XCTAssertThrowsError(try ColumnCount.decode(Data(#"{"ok":true}"#.utf8)))
        XCTAssertThrowsError(try ColumnCount.decode(Data("not json".utf8)))
    }

    func test_visualLayoutsが無ければ空() throws {
        XCTAssertEqual(try ColumnCount.decode(Data(#"{"ok":true,"result":{"terminals":[]}}"#.utf8)), [:])
        XCTAssertEqual(try ColumnCount.decode(envelope([])), [:])
    }
}
