import XCTest
@testable import MultiviewCore

final class OrcaWindowsTests: XCTestCase {
    private let sample = """
    {"ok":true,"result":{"windows":[
      {"windowKey":"main","kind":"main","title":"メインウィンドウ","claims":[]},
      {"windowKey":"k1","kind":"workspace","title":"A · main","claims":[
        {"kind":"workspace","hostId":"local","workspaceKey":"r::/p::workspace:u1"},
        {"kind":"terminal","hostId":"local","workspaceKey":"global-floating-terminal"}]}
    ]}}
    """

    func testDecodeReadsWindowsAndKeepsOnlyWorkspaceClaims() throws {
        let windows = try OrcaWindowList.decode(Data(sample.utf8))
        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows[0].windowKey, "main")
        XCTAssertEqual(windows[0].workspaceKeys, [])
        XCTAssertEqual(windows[1].windowKey, "k1")
        XCTAssertEqual(windows[1].kind, "workspace")
        XCTAssertEqual(windows[1].title, "A · main")
        XCTAssertEqual(windows[1].workspaceKeys, ["r::/p::workspace:u1"])
    }

    func testDecodeToleratesMissingFieldsExceptWindowKey() throws {
        let windows = try OrcaWindowList.decode(Data(#"{"ok":true,"result":{"windows":[{"windowKey":"x"}]}}"#.utf8))
        XCTAssertEqual(windows, [OrcaWindow(windowKey: "x", kind: "", title: "", workspaceKeys: [])])
    }

    func testDecodeThrowsWhenNotOk() {
        XCTAssertThrowsError(try OrcaWindowList.decode(Data(#"{"ok":false}"#.utf8)))
    }

    func testDecodeThrowsOnWrongShape() {
        XCTAssertThrowsError(try OrcaWindowList.decode(Data(#"{"ok":true,"result":{"windows":[{"title":"x"}]}}"#.utf8)))
        XCTAssertThrowsError(try OrcaWindowList.decode(Data(#"{"ok":true}"#.utf8)))
        XCTAssertThrowsError(try OrcaWindowList.decode(Data("not json".utf8)))
    }

    func testCandidatesStripsOrcaSuffixAndLeadingSymbol() {
        XCTAssertEqual(AXTitle.candidates("◌ SampleApp · 仕様設計 — Orca"),
                       ["◌ SampleApp · 仕様設計", "SampleApp · 仕様設計"])
    }

    func testCandidatesWithoutLeadingSymbol() {
        XCTAssertEqual(AXTitle.candidates("サンプル_Sample ワークスペース — Orca"),
                       ["サンプル_Sample ワークスペース"])
    }

    func testCandidatesDoesNotStripSymbolWithoutSpace() {
        XCTAssertEqual(AXTitle.candidates("☑️メモ · x — Orca"), ["☑️メモ · x"])
    }

    func testCandidatesWithoutSuffix() {
        XCTAssertEqual(AXTitle.candidates("Orca"), ["Orca"])
    }

    func testCandidatesDoesNotStripLeadingLetterOrDigit() {
        XCTAssertEqual(AXTitle.candidates("A b — Orca"), ["A b"])
        XCTAssertEqual(AXTitle.candidates("1 b — Orca"), ["1 b"])
    }

    func test_decode_readsFocusedAndActiveWorkspace() throws {
        let json = #"""
        {"ok":true,"result":{"windows":[{"windowKey":"x","focused":true,
          "view":{"activeWorkspace":{"workspaceKey":"r::/Users/example/p::workspace:u1"}}}]}}
        """#
        let window = try XCTUnwrap(OrcaWindowList.decode(Data(json.utf8)).first)
        XCTAssertTrue(window.focused)
        XCTAssertEqual(window.activeWorkspaceKey, "r::/Users/example/p::workspace:u1")
    }

    func test_decode_missingViewAndFocused_defaults() throws {
        let json = #"{"ok":true,"result":{"windows":[{"windowKey":"x"}]}}"#
        let window = try XCTUnwrap(OrcaWindowList.decode(Data(json.utf8)).first)
        XCTAssertFalse(window.focused)
        XCTAssertNil(window.activeWorkspaceKey)
    }

    func test_decode_emptyWorkspaceKey_isNil() throws {
        let json = #"""
        {"ok":true,"result":{"windows":[{"windowKey":"x","view":{"activeWorkspace":{"workspaceKey":""}}}]}}
        """#
        let window = try XCTUnwrap(OrcaWindowList.decode(Data(json.utf8)).first)
        XCTAssertNil(window.activeWorkspaceKey)
    }
}
