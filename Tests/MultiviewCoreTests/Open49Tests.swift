import CoreGraphics
import Foundation
import XCTest
@testable import MultiviewCore

final class Open49Tests: XCTestCase {
    // MARK: 舞台

    /// 呼んだワークスペース（`worktreeId` と同じ形の生の値）
    private let caller = "r1::/p/me::workspace:me"
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    /// 49インチの使える範囲（AX 座標）
    private let area = CGRect(x: 0, y: -1122, width: 4096, height: 1122)
    private lazy var screen49 = ScreenInfo(frame: CGRect(x: 0, y: -1152, width: 4096, height: 1152),
                                           visibleFrame: area)
    private let mainScreen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 2560, height: 1080),
                                        visibleFrame: CGRect(x: 0, y: 25, width: 2560, height: 1055))

    private let windowListArgs = ["window", "list", "--json"]
    private let psArgs = ["worktree", "ps", "--limit", "1000", "--json"]
    private var openArgs: [String] { ["open", "--new-window", "--worktree", "id:" + caller, "--json"] }

    private var runner: FakeRunner!
    private var driver: FakeDriver!
    private var sleeps: [TimeInterval] = []

    override func setUp() {
        super.setUp()
        runner = FakeRunner()
        driver = FakeDriver()
        driver.screenList = [mainScreen, screen49]
        sleeps = []
    }

    private func open49(caller callerId: String?) -> Open49Outcome {
        Open49(cli: Open49CLI(runner: runner), driver: driver,
               now: { [now] in now }, sleep: { [unowned self] in self.sleeps.append($0) })
            .run(callerWorkspaceId: callerId)
    }

    private func open49() -> Open49Outcome { open49(caller: caller) }

    // MARK: 偽の Orca の答え

    /// `window list` の1件。workspace に nil を渡すと claim 無し。
    private func orca(_ key: String, _ title: String, _ workspace: String?, kind: String = "workspace")
        -> [String: Any] {
        ["windowKey": key, "kind": kind, "title": title,
         "claims": workspace.map { [["kind": "workspace", "hostId": "local", "workspaceKey": $0]] } ?? []]
    }

    private func registerWindowList(_ windows: [[String: Any]]) {
        let json: [String: Any] = ["ok": true, "result": ["windows": windows]]
        let data = try! JSONSerialization.data(withJSONObject: json)
        runner.register(windowListArgs, stdout: String(decoding: data, as: UTF8.self))
    }

    /// `worktree ps` の一覧。idle は最後に使ってからの秒数。
    private func registerWorkspaces(_ entries: [(id: String, idle: TimeInterval, states: [String])]) {
        let worktrees: [[String: Any]] = entries.map { entry in
            let ms = (now.timeIntervalSince1970 - entry.idle) * 1000
            return ["worktreeId": entry.id, "lastActivityAt": ms,
                    "agents": entry.states.map { ["state": $0, "stateStartedAt": ms] }]
        }
        let json: [String: Any] = ["ok": true,
                                   "result": ["totalCount": worktrees.count, "truncated": false,
                                              "worktrees": worktrees]]
        let data = try! JSONSerialization.data(withJSONObject: json)
        runner.register(psArgs, stdout: String(decoding: data, as: UTF8.self))
    }

    private let terminalListArgs = ["terminal", "list", "--include-visual-layouts", "--limit", "1000", "--json"]

    /// `terminal list` の答え。ワークスペースごとに、指定の列の数だけ group を横に割って並べる。
    private func registerColumns(_ columns: [String: Int]) {
        func root(_ n: Int) -> [String: Any] {
            n <= 1 ? ["type": "group"]
                : ["type": "split", "direction": "horizontal", "first": ["type": "group"], "second": root(n - 1)]
        }
        let layouts: [[String: Any]] = columns.map { ["worktreeId": $0.key, "root": root($0.value)] }
        let json: [String: Any] = ["ok": true, "result": ["visualLayouts": layouts]]
        let data = try! JSONSerialization.data(withJSONObject: json)
        runner.register(terminalListArgs, stdout: String(decoding: data, as: UTF8.self))
    }

    private func registerOpen(windowKey: String) {
        runner.register(openArgs, stdout: #"{"ok":true,"result":{"windowKey":"\#(windowKey)"}}"#)
    }

    private func registerFocus(_ key: String) {
        runner.register(["window", "focus", key, "--json"], stdout: #"{"ok":true}"#)
    }

    /// AX のウィンドウ1枚。題名は `<title> — Orca`。既定は49インチの上段いっぱいの高さ。
    private func ax(_ id: Int, _ title: String, x: CGFloat, y: CGFloat = -1122,
                    width: CGFloat = 500, height: CGFloat = 1122,
                    minimized: Bool = false, fullScreen: Bool = false) -> AXWindowInfo {
        AXWindowInfo(handle: WindowHandle(id: id), title: title + " \u{2014} Orca",
                     frame: CGRect(x: x, y: y, width: width, height: height),
                     isMinimized: minimized, isFullScreen: fullScreen)
    }

    private func h(_ id: Int) -> WindowHandle { WindowHandle(id: id) }

    /// 49インチ（4096×1122、y = -1122）の1段の枠
    private func slot(x: CGFloat, width: CGFloat) -> CGRect {
        CGRect(x: x, y: -1122, width: width, height: 1122)
    }

    private func calls(_ args: [String]) -> Int {
        runner.calls.filter { $0.arguments == args }.count
    }

    private var openCalls: Int {
        runner.calls.filter { $0.arguments.first == "open" }.count
    }

    private var focusKeys: [String] {
        runner.calls.filter { $0.arguments.starts(with: ["window", "focus"]) }.map { $0.arguments[2] }
    }

    private func assertNothingTouched(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(openCalls, 0, "open", file: file, line: line)
        XCTAssertEqual(focusKeys, [], "focus", file: file, line: line)
        XCTAssertEqual(driver.pressed, [], "pressClose", file: file, line: line)
        XCTAssertEqual(driver.unminimized, [], "unminimize", file: file, line: line)
        XCTAssertTrue(driver.placeCalls.isEmpty, "place", file: file, line: line)
    }

    /// 49インチに A・B の2枚、呼んだワークスペースの別ウィンドウは無い、という基本の舞台
    private func stageTwoOnScreen() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB")])
        registerWorkspaces([("wsA", 60, ["working"]), ("wsB", 60, []), (caller, 10, ["working"])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000)]]
    }

    // MARK: 1. 前提

    func test_呼んだワークスペースが無ければ何もしない() {
        stageTwoOnScreen()
        for id in [nil, ""] as [String?] {
            let outcome = open49(caller: id)
            XCTAssertEqual(outcome, Open49Outcome(message: "Orca のワークスペースの中で呼んでください", exitCode: 2))
        }
        XCTAssertEqual(runner.calls, [])
        XCTAssertEqual(driver.orcaWindowsCalls, 0)
        assertNothingTouched()
    }

    func test_アクセシビリティの許可が無ければ何もしない() {
        stageTwoOnScreen()
        driver.trusted = false
        XCTAssertEqual(open49(), Open49Outcome(
            message: "アクセシビリティの許可がありません（メニューバーの Multiview →『アクセシビリティ』から許可してください）",
            exitCode: 2))
        assertNothingTouched()
    }

    func test_49インチが無ければ何もしない() {
        stageTwoOnScreen()
        driver.screenList = [mainScreen]
        XCTAssertEqual(open49(), Open49Outcome(message: "49インチの画面が見つかりません", exitCode: 2))
        assertNothingTouched()
    }

    func test_window_listが読めなければ何もしない() {
        stageTwoOnScreen()
        runner.register(windowListArgs, exitCode: 1)
        XCTAssertEqual(open49(), Open49Outcome(message: "Orca が応答しません", exitCode: 2))
        assertNothingTouched()
    }

    func test_AXでOrcaが見つからなければ何もしない() {
        stageTwoOnScreen()
        driver.windowSnapshots = [nil]
        XCTAssertEqual(open49(), Open49Outcome(message: "Orca が応答しません", exitCode: 2))
        assertNothingTouched()
    }

    // MARK: 5. 呼んだワークスペースのウィンドウ

    func test_別ウィンドウが無ければ開いて右端に足す() {
        stageTwoOnScreen()
        registerOpen(windowKey: "new1")
        registerFocus("new1")
        let before = [ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000)]
        driver.windowSnapshots = [before, before, before + [ax(99, "Me · main", x: 28)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました", exitCode: 0))
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1365),
            h(2): slot(x: 1365, width: 1365),
            h(99): slot(x: 2730, width: 1366),
        ]])
        XCTAssertEqual(focusKeys, ["new1"])
        XCTAssertEqual(sleeps, [0.2])
    }

    func test_別の画面にある呼んだワークスペースのウィンドウは開かずに右端へ() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, []), ("wsB", 60, [])])
        registerFocus("kMe")
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000),
                                   ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました", exitCode: 0))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1365),
            h(2): slot(x: 1365, width: 1365),
            h(9): slot(x: 2730, width: 1366),
        ]])
        XCTAssertEqual(focusKeys, ["kMe"])
        XCTAssertEqual(sleeps, [])
    }

    func test_並びの左端にある呼んだワークスペースは右端へ移る() {
        registerWindowList([orca("kMe", "Me · main", caller), orca("kA", "A · main", "wsA"),
                            orca("kB", "B · x", "wsB")])
        registerWorkspaces([("wsA", 60, []), ("wsB", 60, [])])
        registerFocus("kMe")
        driver.windowSnapshots = [[ax(9, "Me · main", x: 0), ax(1, "A · main", x: 1500),
                                   ax(2, "B · x", x: 3000)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました", exitCode: 0))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1365),
            h(2): slot(x: 1365, width: 1365),
            h(9): slot(x: 2730, width: 1366),
        ]])
        XCTAssertEqual(focusKeys, ["kMe"])
    }

    func test_呼んだワークスペースのウィンドウが見分けられなければ開かずに残りを並べる() {
        // 同じ題名の AX ウィンドウが2枚あり、どちらが呼んだワークスペースか分からない
        registerWindowList([orca("kMe", "Me · main", caller), orca("kA", "A · main", "wsA")])
        registerWorkspaces([("wsA", 60, [])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0),
                                   ax(8, "Me · main", x: 100, y: 100), ax(9, "Me · main", x: 900, y: 100)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに1枚並べました。並べられなかった: 1枚（見分けられない 1）", exitCode: 1))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 4096)]])
        XCTAssertEqual(focusKeys, ["kMe"])
    }

    func test_49インチにある見分けられない呼んだウィンドウは見分けられないにだけ数える() {
        // 同じ題名の AX ウィンドウが2枚とも49インチにある。1枚は呼んだワークスペース、もう1枚は分からないもの
        registerWindowList([orca("kMe", "Me · main", caller), orca("kA", "A · main", "wsA")])
        registerWorkspaces([("wsA", 60, [])])
        registerFocus("kMe")
        driver.windowSnapshots = [[ax(1, "A · main", x: 0),
                                   ax(8, "Me · main", x: 1000), ax(9, "Me · main", x: 2000)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに1枚並べました。並べられなかった: 1枚（見分けられない 1）。触らなかった: 1枚", exitCode: 1))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 4096)]])
    }

    func test_並べるものが無ければ列の数を読まない() {
        registerWindowList([orca("kMe", "Me · main", caller)])
        registerColumns([caller: 4])
        driver.windowSnapshots = [[ax(8, "Me · main", x: 100, y: 100), ax(9, "Me · main", x: 900, y: 100)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに0枚並べました。並べられなかった: 1枚（見分けられない 1）", exitCode: 1))
        XCTAssertEqual(calls(terminalListArgs), 0)
        XCTAssertTrue(driver.placeCalls.isEmpty)
    }

    func test_メインウィンドウだけが呼んだワークスペースを出していても別ウィンドウとして開く() {
        registerWindowList([orca("kMain", "Orca", caller, kind: "main"), orca("kA", "A · main", "wsA")])
        registerWorkspaces([("wsA", 60, [])])
        registerOpen(windowKey: "new1")
        let before = [AXWindowInfo(handle: h(50), title: "◌ Orca", frame: CGRect(x: 0, y: 25, width: 2560, height: 1055),
                                   isMinimized: false, isFullScreen: false),
                      ax(1, "A · main", x: 0)]
        driver.windowSnapshots = [before, before, before + [ax(99, "Me · main", x: 28)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに2枚並べました", exitCode: 0))
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 2048), h(99): slot(x: 2048, width: 2048)]])
        XCTAssertEqual(focusKeys, ["new1"])
    }

    func test_新しいウィンドウが5秒見えず題名でも見つからなければ残りを並べる() {
        stageTwoOnScreen()
        registerOpen(windowKey: "new1")

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに2枚並べました。並べられなかった: 1枚（見分けられない 1）", exitCode: 1))
        // 初回 + 開く直前の読み直し + 待つ間の 25 回
        XCTAssertEqual(driver.orcaWindowsCalls, 2 + 25)
        XCTAssertEqual(sleeps, Array(repeating: 0.2, count: 25))
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 2048), h(2): slot(x: 2048, width: 2048)]])
        XCTAssertEqual(focusKeys, ["new1"])
    }

    func test_増えたウィンドウが2枚でも題名で見分けられれば右端に置く() {
        stageTwoOnScreen()
        registerOpen(windowKey: "new1")
        let before = [ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000)]
        driver.windowSnapshots = [before, before, before + [ax(98, "Other", x: 100, y: 100), ax(99, "Me · main", x: 28)]]
        driver.onOrcaWindows = { [unowned self] in
            // 開いたあとは window list にも新しいウィンドウが載る
            if self.driver.orcaWindowsCalls >= 3 {
                self.registerWindowList([self.orca("kA", "A · main", "wsA"), self.orca("kB", "B · x", "wsB"),
                                         self.orca("new1", "Me · main", self.caller)])
            }
        }

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました", exitCode: 0))
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1365),
            h(2): slot(x: 1365, width: 1365),
            h(99): slot(x: 2730, width: 1366),
        ]])
    }

    func test_閉じるのを待つ間に増えたウィンドウは新しいウィンドウとみなさない() {
        // A（古い）を閉じて待つ間に、Orca の別の AX ウィンドウ（確認の画面など）が1枚増える
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB")])
        registerWorkspaces([("wsA", 100_000, ["done"]), ("wsB", 60, [])])
        registerOpen(windowKey: "new1")
        registerFocus("new1")
        driver.onPressClose = { [unowned self] _ in
            self.registerWindowList([self.orca("kB", "B · x", "wsB")])
        }
        let initial = [ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000)]
        let afterClose = [ax(2, "B · x", x: 2000), ax(77, "確認", x: 1000, y: -900, width: 400, height: 300)]
        driver.windowSnapshots = [initial, afterClose, afterClose + [ax(99, "Me · main", x: 28)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに2枚並べました（閉じた: A · main）", exitCode: 0))
        XCTAssertEqual(driver.pressed, [h(1)])
        XCTAssertEqual(driver.placeCalls, [[h(2): slot(x: 0, width: 2048), h(99): slot(x: 2048, width: 2048)]])
        XCTAssertEqual(focusKeys, ["new1"])
    }

    func test_開けなかったら待たずに残りを並べる() {
        stageTwoOnScreen()
        runner.register(openArgs, stdout: #"{"ok":false}"#)

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに2枚並べました。並べられなかった: 1枚（見分けられない 1）", exitCode: 1))
        XCTAssertEqual(openCalls, 1)
        XCTAssertEqual(sleeps, [])
        XCTAssertEqual(focusKeys, [])
    }

    // MARK: 4. 閉じる

    /// 49インチに A（古い）と B（新しい）、呼んだワークスペースは別の画面
    private func stageOldWindow() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 100_000, ["done"]), ("wsB", 60, []), (caller, 100_000, [])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000),
                                   ax(9, "Me · main", x: 100, y: 100, height: 800)]]
    }

    func test_24時間を過ぎたウィンドウを閉じて残りを並べる() {
        stageOldWindow()
        driver.onPressClose = { [unowned self] _ in
            self.registerWindowList([self.orca("kB", "B · x", "wsB"), self.orca("kMe", "Me · main", self.caller)])
        }

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに2枚並べました（閉じた: A · main）", exitCode: 0))
        XCTAssertEqual(driver.pressed, [h(1)])
        XCTAssertEqual(driver.placeCalls, [[h(2): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
        XCTAssertEqual(sleeps, [0.2])
    }

    func test_閉じてもwindow_listから消えなければ15回で諦めて並びに残す() {
        stageOldWindow()

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました。閉じられなかった: 1枚", exitCode: 1))
        XCTAssertEqual(driver.pressed, [h(1)])
        XCTAssertEqual(calls(windowListArgs), 1 + 15)
        XCTAssertEqual(sleeps, Array(repeating: 0.2, count: 15))
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1365),
            h(2): slot(x: 1365, width: 1365),
            h(9): slot(x: 2730, width: 1366),
        ]])
    }

    func test_閉じるのを待つのは回数でなく経過時間3秒で打ち切る() {
        stageOldWindow()
        // window list が1回ごとに 3 秒かかる（タイムアウトに当たる）時計
        let start = now
        let outcome = Open49(cli: Open49CLI(runner: runner), driver: driver,
                             now: { [unowned self] in
                                 start.addingTimeInterval(3 * TimeInterval(self.calls(self.windowListArgs)))
                             },
                             sleep: { [unowned self] in self.sleeps.append($0) })
            .run(callerWorkspaceId: caller)

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました。閉じられなかった: 1枚", exitCode: 1))
        XCTAssertEqual(driver.pressed, [h(1)])
        // 初回 + 待つ間の 1 回（その 1 回で 3 秒たつ）
        XCTAssertEqual(calls(windowListArgs), 1 + 1)
        XCTAssertEqual(sleeps, [0.2])
    }

    func test_閉じるボタンが押せなければ待たずに並びに残す() {
        stageOldWindow()
        driver.closeButtonFails = [h(1)]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに3枚並べました。閉じられなかった: 1枚", exitCode: 1))
        XCTAssertEqual(sleeps, [])
        XCTAssertEqual(driver.placeCalls.first?.count, 3)
    }

    // MARK: 2・3. 照らし合わせと「触らなかった」

    func test_同じ題名のAXウィンドウが2枚あればどちらも触らない() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 100_000, ["done"]), ("wsB", 60, [])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "A · main", x: 600),
                                   ax(3, "B · x", x: 2000), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに2枚並べました。触らなかった: 2枚", exitCode: 0))
        XCTAssertEqual(driver.pressed, [])
        XCTAssertEqual(driver.placeCalls, [[h(3): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
    }

    func test_Orcaの一覧に同じ題名が2枚あればそのAXウィンドウは触らない() {
        registerWindowList([orca("kA1", "A · main", "wsA"), orca("kA2", "A · main", "wsA2"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 100_000, ["done"]), ("wsA2", 100_000, ["done"])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに1枚並べました。触らなかった: 1枚", exitCode: 0))
        XCTAssertEqual(driver.pressed, [])
        XCTAssertEqual(driver.placeCalls, [[h(9): slot(x: 0, width: 4096)]])
    }

    func test_49インチのメインウィンドウは並べずに触らなかったに数える() {
        registerWindowList([orca("kMain", "Orca", nil, kind: "main"), orca("kA", "A · main", "wsA"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, [])])
        let main = AXWindowInfo(handle: h(50), title: "◌ Orca", frame: CGRect(x: 3000, y: -1122, width: 1000, height: 1122),
                                isMinimized: false, isFullScreen: false)
        driver.windowSnapshots = [[main, ax(1, "A · main", x: 0), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに2枚並べました。触らなかった: 1枚", exitCode: 0))
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
    }

    func test_題名が空のものどうしは結び付けない() {
        // 「◌ — Orca」の候補には空文字があり、題名が空の window list の1件と一致してしまわないこと
        registerWindowList([orca("kE", "", "wsE"), orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsE", 100_000, ["done"])])
        let blank = AXWindowInfo(handle: h(7), title: "◌ \u{2014} Orca", frame: CGRect(x: 0, y: -1122, width: 500, height: 1122),
                                 isMinimized: false, isFullScreen: false)
        driver.windowSnapshots = [[blank, ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに1枚並べました。触らなかった: 1枚", exitCode: 0))
        XCTAssertEqual(driver.pressed, [])
        XCTAssertEqual(driver.placeCalls, [[h(9): slot(x: 0, width: 4096)]])
    }

    func test_記号付きのAX題名でも結び付ける() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, [])])
        let marked = AXWindowInfo(handle: h(1), title: "◌ A · main \u{2014} Orca",
                                  frame: CGRect(x: 0, y: -1122, width: 500, height: 1122),
                                  isMinimized: false, isFullScreen: false)
        driver.windowSnapshots = [[marked, ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        XCTAssertEqual(open49(), Open49Outcome(message: "49インチに2枚並べました", exitCode: 0))
        XCTAssertEqual(driver.placeCalls, [[h(1): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
    }

    // MARK: 16枚の上限

    /// 49インチに count 枚（2段、上段から）並んでいる舞台。
    /// `callerWindow` を渡すと、それを呼んだワークスペースの別ウィンドウ（`kMe`・`Me · main`）として足す。
    private func stageFull(count: Int, callerWindow: AXWindowInfo? = nil) {
        let columns = (count + 1) / 2
        let width = (4096 / CGFloat(columns)).rounded(.down)
        var list: [[String: Any]] = []
        var windows: [AXWindowInfo] = []
        var workspaces: [(id: String, idle: TimeInterval, states: [String])] = []
        for index in 0..<count {
            let title = "W\(index)"
            list.append(orca("k\(index)", title, "ws\(index)"))
            workspaces.append(("ws\(index)", 60, []))
            let column = CGFloat(index % columns), row = CGFloat(index / columns)
            windows.append(ax(index + 1, title, x: column * width, y: -1122 + row * 561, width: width, height: 561))
        }
        if let callerWindow {
            list.append(orca("kMe", "Me · main", caller))
            windows.append(callerWindow)
        }
        registerWindowList(list)
        registerWorkspaces(workspaces)
        driver.windowSnapshots = [windows]
        registerOpen(windowKey: "new1")
    }

    func test_並びがすでに16枚なら開かずに上限を知らせる() {
        stageFull(count: 16)

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに16枚並べました。49インチは16枚までです", exitCode: 1))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls.count, 1)
        XCTAssertEqual(driver.placeCalls.first?.count, 16)
        XCTAssertEqual(focusKeys, [])
    }

    func test_呼んだウィンドウが49インチにありほかに16枚あれば呼んだウィンドウは並べずに残す() {
        stageFull(count: 16, callerWindow: ax(99, "Me · main", x: 100, width: 500, height: 561))
        registerFocus("kMe")

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに16枚並べました。49インチは16枚までです", exitCode: 1))
        XCTAssertEqual(openCalls, 0)
        XCTAssertEqual(driver.placeCalls.count, 1)
        XCTAssertEqual(driver.placeCalls.first.map { Set($0.keys) }, Set((1...16).map(h)))
        XCTAssertEqual(focusKeys, ["kMe"])
    }

    func test_並びが16枚を超えていたら並べ直さない() {
        stageFull(count: 17)

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに0枚並べました。49インチは16枚までです", exitCode: 1))
        XCTAssertEqual(openCalls, 0)
        XCTAssertTrue(driver.placeCalls.isEmpty)
    }

    // MARK: 6. 並べる

    func test_placeが1枚だけ着かなければ位置が合わないに数える() {
        stageTwoOnScreen()
        registerOpen(windowKey: "new1")
        let before = [ax(1, "A · main", x: 0), ax(2, "B · x", x: 2000)]
        driver.windowSnapshots = [before, before, before + [ax(99, "Me · main", x: 28)]]
        driver.placeFails = [h(2)]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに2枚並べました。並べられなかった: 1枚（位置が合わない 1）", exitCode: 1))
        XCTAssertEqual(driver.placeCalls.first?.count, 3)
    }

    func test_全画面は並べずに数え最小化は戻して並べる() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"),
                            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, []), ("wsB", 60, [])])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0, fullScreen: true), ax(2, "B · x", x: 2000, minimized: true),
                                   ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(
            message: "49インチに2枚並べました。並べられなかった: 1枚（全画面 1）", exitCode: 1))
        XCTAssertEqual(driver.unminimized, [h(2)])
        XCTAssertEqual(driver.placeCalls, [[h(2): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
    }

    // MARK: 6. 列の数に比例した幅

    private func stageFourWithColumns() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"),
                            orca("kC", "C · y", "wsC"), orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, []), ("wsB", 60, []), ("wsC", 60, [])])
        registerFocus("kMe")
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "B · x", x: 1000), ax(3, "C · y", x: 2000),
                                   ax(9, "Me · main", x: 100, y: 100, height: 800)]]
    }

    func test_4列のワークスペースは4枚分の幅になる() {
        stageFourWithColumns()
        registerColumns(["wsA": 1, "wsB": 1, "wsC": 4])

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに4枚並べました", exitCode: 0))
        XCTAssertEqual(calls(terminalListArgs), 1)
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 585),
            h(2): slot(x: 585, width: 585),
            h(3): slot(x: 1170, width: 2340),
            h(9): slot(x: 3510, width: 586),
        ]])
    }

    func test_重みの合計が8を超えると上下2段に列の数で分ける() {
        registerWindowList([orca("kA", "A · main", "wsA"), orca("kB", "B · x", "wsB"), orca("kC", "C · y", "wsC"),
                            orca("kD", "D · z", "wsD"), orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsA", 60, []), ("wsB", 60, []), ("wsC", 60, []), ("wsD", 60, [])])
        registerFocus("kMe")
        registerColumns(["wsA": 4, "wsB": 4, "wsC": 1, "wsD": 1])
        driver.windowSnapshots = [[ax(1, "A · main", x: 0), ax(2, "B · x", x: 1000), ax(3, "C · y", x: 2000),
                                   ax(4, "D · z", x: 3000), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに5枚並べました", exitCode: 0))
        // 重み [4, 4, 1, 1, 1] → 上段 [4]・下段 [4, 1, 1, 1]
        XCTAssertEqual(driver.placeCalls, [[
            h(1): CGRect(x: 0, y: -1122, width: 4096, height: 561),
            h(2): CGRect(x: 0, y: -561, width: 2340, height: 561),
            h(3): CGRect(x: 2340, y: -561, width: 585, height: 561),
            h(4): CGRect(x: 2925, y: -561, width: 585, height: 561),
            h(9): CGRect(x: 3510, y: -561, width: 586, height: 561),
        ]])
    }

    func test_どう切っても1段が8列を超えるなら等幅で並べる() {
        let names = ["A", "B", "C", "D", "E"]
        registerWindowList(names.map { orca("k\($0)", "\($0) · main", "ws\($0)") } + [orca("kMe", "Me · main", caller)])
        registerWorkspaces(names.map { ("ws\($0)", 60, []) })
        registerFocus("kMe")
        registerColumns(["wsA": 4, "wsB": 1, "wsC": 4, "wsD": 1, "wsE": 4])
        driver.windowSnapshots = [names.enumerated().map { ax($0.offset + 1, "\($0.element) · main", x: CGFloat($0.offset) * 800) }
                                  + [ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに6枚並べました", exitCode: 0))
        // 重み [4, 1, 4, 1, 4, 1] は、どこで切っても片方の段が 9 以上になる → 等幅（どれも 480 以上）
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 682),
            h(2): slot(x: 682, width: 682),
            h(3): slot(x: 1364, width: 682),
            h(4): slot(x: 2046, width: 682),
            h(5): slot(x: 2728, width: 682),
            h(9): slot(x: 3410, width: 686),
        ]])
    }

    func test_列の数が読めなければ等幅() {
        stageFourWithColumns()

        let outcome = open49()

        XCTAssertEqual(outcome, Open49Outcome(message: "49インチに4枚並べました", exitCode: 0))
        XCTAssertEqual(driver.placeCalls, [[
            h(1): slot(x: 0, width: 1024),
            h(2): slot(x: 1024, width: 1024),
            h(3): slot(x: 2048, width: 1024),
            h(9): slot(x: 3072, width: 1024),
        ]])
    }

    func test_workspaceKeyが2つ当たるウィンドウは重み1() {
        registerWindowList([
            ["windowKey": "kC", "kind": "workspace", "title": "C · y",
             "claims": [["kind": "workspace", "hostId": "local", "workspaceKey": "wsC"],
                        ["kind": "workspace", "hostId": "local", "workspaceKey": "wsD"]]],
            orca("kMe", "Me · main", caller)])
        registerWorkspaces([("wsC", 60, []), ("wsD", 60, [])])
        registerFocus("kMe")
        registerColumns(["wsC": 4, "wsD": 4])
        driver.windowSnapshots = [[ax(3, "C · y", x: 2000), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        _ = open49()

        XCTAssertEqual(driver.placeCalls, [[h(3): slot(x: 0, width: 2048), h(9): slot(x: 2048, width: 2048)]])
    }

    func test_weightは当たる列の数がちょうど1つのときだけ使う() {
        let columns = ["a": 4, "b": 2]
        XCTAssertEqual(Open49.weight(workspaceKeys: ["a"], columns: columns), 4)
        XCTAssertEqual(Open49.weight(workspaceKeys: ["a", "zzz"], columns: columns), 4)
        XCTAssertEqual(Open49.weight(workspaceKeys: ["a", "b"], columns: columns), 1)
        XCTAssertEqual(Open49.weight(workspaceKeys: ["zzz"], columns: columns), 1)
        XCTAssertEqual(Open49.weight(workspaceKeys: [], columns: columns), 1)
        XCTAssertEqual(Open49.weight(workspaceKeys: ["a"], columns: nil), 1)
    }

    func test_浮いているターミナルのclaimは列の数に数えない() {
        let key = "R1::/p/SampleApp"
        registerWindowList([
            ["windowKey": "kSample", "kind": "workspace", "title": "SampleApp · main",
             "claims": [["kind": "workspace", "hostId": "local", "workspaceKey": key],
                        ["kind": "workspace", "hostId": "local", "workspaceKey": "global-floating-terminal"]]],
            orca("kMe", "Me · main", caller)])
        registerWorkspaces([(key, 60, [])])
        registerFocus("kMe")
        registerColumns([key: 4, "global-floating-terminal": 1])
        driver.windowSnapshots = [[ax(3, "SampleApp · main", x: 2000), ax(9, "Me · main", x: 100, y: 100, height: 800)]]

        _ = open49()

        XCTAssertEqual(driver.placeCalls, [[h(3): slot(x: 0, width: 3276), h(9): slot(x: 3276, width: 820)]])
    }

    func test_weightは浮いているターミナルのキーを無視する() {
        let key = "R1::/p/SampleApp"
        let columns = [key: 4, "global-floating-terminal": 1]
        XCTAssertEqual(Open49.weight(workspaceKeys: [key, "global-floating-terminal"], columns: columns), 4)
        XCTAssertEqual(Open49.weight(workspaceKeys: ["global-floating-terminal"], columns: columns), 1)
    }
}
