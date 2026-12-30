import CoreGraphics
import Foundation
import XCTest
@testable import MultiviewCore

final class StatusBoardTests: XCTestCase {
    private let windowListArgs = ["window", "list", "--json"]
    private let psArgs = ["worktree", "ps", "--limit", "1000", "--json"]
    private let mainScreen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                        visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    private let screen49 = ScreenInfo(frame: CGRect(x: 0, y: -1152, width: 4096, height: 1152),
                                      visibleFrame: CGRect(x: 0, y: -1122, width: 4096, height: 1122))

    private var runner: FakeRunner!
    private var driver: FakeDriver!

    /// 基本形: 49インチに別ウィンドウ `alpha · main`(作業中)が1枚
    override func setUp() {
        super.setUp()
        runner = FakeRunner()
        driver = FakeDriver()
        driver.screenList = [mainScreen, screen49]
        registerWindows([orca("alpha · main", "k1")])
        registerWorkspaces([workspace("k1")])
        driver.windowSnapshots = [[alphaAX]]
    }

    // MARK: 見本

    private var alphaAX: AXWindowInfo { ax(1, "◌ alpha · main — Orca", x: 0) }
    private var alphaCell: StatusCell {
        StatusCell(project: "alpha", detail: "main", status: "作業中", colorIndex: 3,
                   frame: CGRect(x: 0, y: -1122, width: 682, height: 1122))
    }

    private func ax(_ id: Int, _ title: String, x: CGFloat, y: CGFloat = -1122,
                    minimized: Bool = false) -> AXWindowInfo {
        AXWindowInfo(handle: WindowHandle(id: id), title: title,
                     frame: CGRect(x: x, y: y, width: 682, height: 1122),
                     isMinimized: minimized, isFullScreen: false)
    }

    private func orca(_ title: String, _ key: String?, kind: String = "workspace") -> [String: Any] {
        var window: [String: Any] = ["windowKey": "w-" + title, "kind": kind, "title": title, "claims": []]
        if let key { window["view"] = ["activeWorkspace": ["workspaceKey": key]] }
        return window
    }

    private func workspace(_ key: String, repo: String = "alpha", displayName: String = "main",
                           path: String = "/Users/example/alpha", status: String = "working") -> [String: Any] {
        ["worktreeId": key, "repo": repo, "displayName": displayName, "path": path, "sidebarStatus": status]
    }

    private func registerWindows(_ windows: [[String: Any]]) {
        register(windowListArgs, ["windows": windows])
    }

    private func registerWorkspaces(_ worktrees: [[String: Any]]) {
        register(psArgs, ["worktrees": worktrees])
    }

    private func register(_ arguments: [String], _ result: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: ["ok": true, "result": result] as [String: Any])
        runner.register(arguments, stdout: String(decoding: data, as: UTF8.self))
    }

    private func read() -> StatusBoardResult {
        StatusBoard(cli: Open49CLI(runner: runner), driver: driver).read()
    }

    private func cells(file: StaticString = #filePath, line: UInt = #line) -> [StatusCell] {
        guard case .cells(let cells) = read() else {
            XCTFail("マスが返らない", file: file, line: line)
            return []
        }
        return cells
    }

    // MARK: 中身

    func test_cell_hasProjectDetailStatusFrame() {
        XCTAssertEqual(read(), .cells([alphaCell]))
    }

    func test_detail_isNil_whenSameAsProjectOrEmpty() {
        for name in ["alpha", ""] {
            registerWorkspaces([workspace("k1", displayName: name)])
            let result = cells()
            XCTAssertEqual(result.map(\.project), ["alpha"])
            XCTAssertEqual(result.map(\.detail), [nil])
        }
    }

    func test_statusText() {
        XCTAssertEqual(["working", "permission", "active", "inactive", ""].map(StatusBoard.statusText),
                       ["作業中", "確認待ち", "入力待ち", "入力待ち", "入力待ち"])
    }

    func test_emptyRepo_usesFolderName() {
        registerWorkspaces([workspace("k1", repo: "", path: "/Users/example/folder")])
        XCTAssertEqual(cells().map(\.project), ["folder"])
    }

    func test_unknownWorkspace_showsTitleAndUnknown() {
        registerWorkspaces([workspace("other")])
        let result = cells()
        XCTAssertEqual(result.map(\.project), ["alpha · main"])
        XCTAssertEqual(result.map(\.detail), [nil])
        XCTAssertEqual(result.map(\.status), ["状態不明"])
    }

    // MARK: どのウィンドウに出すか

    func test_mainWindow_isMatchedByOrcaTitle() {
        registerWindows([orca("メインウィンドウ", "k1", kind: "main")])
        driver.windowSnapshots = [[ax(1, "Orca Agent ダッシュボード", x: 0), ax(2, "Orca", x: 682)]]
        XCTAssertEqual(cells().map(\.frame.minX), [682])
    }

    func test_mainWindow_ambiguous_isSkipped() {
        registerWindows([orca("メインウィンドウ", "k1", kind: "main"), orca("alpha · main", "k1")])
        driver.windowSnapshots = [[ax(2, "Orca", x: 682), ax(3, "Orca", x: 1364), alphaAX]]
        XCTAssertEqual(read(), .cells([alphaCell]))
    }

    func test_windowOff49_orMinimized_isSkipped() {
        registerWindows([orca("alpha · main", "k1"), orca("off", "k1"), orca("minimized", "k1")])
        driver.windowSnapshots = [[alphaAX, ax(2, "off — Orca", x: 0, y: 0),
                                   ax(3, "minimized — Orca", x: 682, minimized: true)]]
        XCTAssertEqual(read(), .cells([alphaCell]))
    }

    func test_noActiveWorkspace_isSkipped() {
        registerWindows([orca("alpha · main", "k1"), orca("empty", nil)])
        driver.windowSnapshots = [[alphaAX, ax(2, "empty — Orca", x: 682)]]
        XCTAssertEqual(read(), .cells([alphaCell]))
    }

    func test_order_followsAXOrder() {
        registerWindows([orca("alpha · main", "k1"), orca("beta", "k2")])
        registerWorkspaces([workspace("k1"), workspace("k2", repo: "beta")])
        driver.windowSnapshots = [[ax(2, "beta — Orca", x: 682), alphaAX]]
        XCTAssertEqual(cells().map(\.project), ["beta", "alpha"])
    }

    // MARK: 出せないとき

    func test_noCells_stops() {
        driver.windowSnapshots = [[ax(1, "alpha · main — Orca", x: 0, y: 0)]]
        XCTAssertEqual(read(), .stop("49インチに状態を出せる Orca のウィンドウがありません"))
    }

    func test_untrusted_and_no49_stopWithoutCallingOrca() {
        driver.trusted = false
        XCTAssertEqual(read(), .stop(Open49.Stop.notTrusted))
        driver.trusted = true
        driver.screenList = [mainScreen]
        XCTAssertEqual(read(), .stop("49インチの画面が見つかりません"))
        XCTAssertEqual(runner.calls.count, 0)
    }

    func test_orcaSilent_stops() {
        let silent = StatusBoardResult.stop("Orca が応答しません")
        driver.windowSnapshots = [nil]
        XCTAssertEqual(read(), silent)
        driver.windowSnapshots = [[alphaAX]]
        runner.register(psArgs, exitCode: 1)
        XCTAssertEqual(read(), silent)
        registerWorkspaces([workspace("k1")])
        runner.register(windowListArgs, timedOut: true)
        XCTAssertEqual(read(), silent)
    }
}
