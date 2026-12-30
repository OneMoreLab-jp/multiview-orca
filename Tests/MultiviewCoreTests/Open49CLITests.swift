import XCTest
@testable import MultiviewCore

final class Open49CLITests: XCTestCase {
    private let windowsJSON = #"{"ok":true,"result":{"windows":[{"windowKey":"k1","kind":"workspace","title":"A","claims":[{"kind":"workspace","hostId":"local","workspaceKey":"w1"}]}]}}"#

    func testSelector() {
        XCTAssertEqual(Open49CLI.selector(worktreeId: "folder:abc"), "folder:abc")
        XCTAssertEqual(Open49CLI.selector(worktreeId: "r::/p::workspace:u1"), "id:r::/p::workspace:u1")
    }

    func testListWindowsCallsWindowListWith3SecondTimeout() {
        let runner = FakeRunner()
        runner.register(["window", "list", "--json"], stdout: windowsJSON)
        let windows = Open49CLI(runner: runner).listWindows()
        XCTAssertEqual(windows?.map(\.windowKey), ["k1"])
        XCTAssertEqual(windows?.first?.workspaceKeys, ["w1"])
        XCTAssertEqual(runner.calls, [.init(arguments: ["window", "list", "--json"], timeout: 3)])
    }

    func testListWindowsIsNilOnFailure() {
        let args = ["window", "list", "--json"]
        let failing: [(Int32, String, Bool)] = [
            (1, windowsJSON, false),            // exit≠0
            (0, windowsJSON, true),             // タイムアウト
            (0, "not json", false),             // 読めない出力
            (0, #"{"ok":false}"#, false),       // ok: false
        ]
        for (code, out, timedOut) in failing {
            let runner = FakeRunner()
            runner.register(args, exitCode: code, stdout: out, timedOut: timedOut)
            XCTAssertNil(Open49CLI(runner: runner).listWindows(), "exit=\(code) timedOut=\(timedOut) out=\(out)")
        }
    }

    func testOpenNewWindowReturnsWindowKey() {
        let runner = FakeRunner()
        let args = ["open", "--new-window", "--worktree", "id:r::/p::workspace:u1", "--json"]
        runner.register(args, stdout: #"{"ok":true,"result":{"windowKey":"new1"}}"#)
        XCTAssertEqual(Open49CLI(runner: runner).openNewWindow(worktreeId: "r::/p::workspace:u1"), "new1")
        XCTAssertEqual(runner.calls, [.init(arguments: args, timeout: 15)])
    }

    func testOpenNewWindowUsesFolderIdAsIs() {
        let runner = FakeRunner()
        let args = ["open", "--new-window", "--worktree", "folder:abc", "--json"]
        runner.register(args, stdout: #"{"ok":true,"result":{"windowKey":"f1"}}"#)
        XCTAssertEqual(Open49CLI(runner: runner).openNewWindow(worktreeId: "folder:abc"), "f1")
    }

    func testOpenNewWindowIsNilOnFailure() {
        let args = ["open", "--new-window", "--worktree", "id:w", "--json"]
        let failing: [(Int32, String, Bool)] = [
            (0, #"{"ok":false}"#, false),
            (1, #"{"ok":true,"result":{"windowKey":"k"}}"#, false),
            (0, #"{"ok":true,"result":{"windowKey":"k"}}"#, true),
            (0, #"{"ok":true,"result":{}}"#, false),
            (0, "garbage", false),
        ]
        for (code, out, timedOut) in failing {
            let runner = FakeRunner()
            runner.register(args, exitCode: code, stdout: out, timedOut: timedOut)
            XCTAssertNil(Open49CLI(runner: runner).openNewWindow(worktreeId: "w"), "exit=\(code) timedOut=\(timedOut) out=\(out)")
        }
    }

    func testFocus() {
        let args = ["window", "focus", "k1", "--json"]
        let ok = FakeRunner()
        ok.register(args, stdout: #"{"ok":true}"#)
        XCTAssertTrue(Open49CLI(runner: ok).focus(windowKey: "k1"))
        XCTAssertEqual(ok.calls, [.init(arguments: args, timeout: 3)])

        let bad = FakeRunner()
        bad.register(args, exitCode: 1)
        XCTAssertFalse(Open49CLI(runner: bad).focus(windowKey: "k1"))

        let slow = FakeRunner()
        slow.register(args, timedOut: true)
        XCTAssertFalse(Open49CLI(runner: slow).focus(windowKey: "k1"))
    }

    func testFocusRejectsUnsafeWindowKeyWithoutCallingCLI() {
        for key in ["", "-x", "--help", "-\u{0301}x", "a b", " k1", "k1\n", "a\tb", "a\u{3000}b", "a\u{0}b", "a\u{1B}b"] {
            let runner = FakeRunner()
            runner.register(["window", "focus", key, "--json"], stdout: #"{"ok":true}"#)
            XCTAssertFalse(Open49CLI(runner: runner).focus(windowKey: key), key.debugDescription)
            XCTAssertTrue(runner.calls.isEmpty, key.debugDescription)
        }
    }

    func testListWorkspacesUsesSameArgumentsAsOrcaCLI() {
        let runner = FakeRunner()
        let json = #"{"ok":true,"result":{"totalCount":1,"truncated":false,"worktrees":[{"worktreeId":"w1"}]}}"#
        runner.register(["worktree", "ps", "--limit", "1000", "--json"], stdout: json)
        let list = Open49CLI(runner: runner).listWorkspaces()
        XCTAssertEqual(list?.workspaces.map(\.worktreeId), ["w1"])
        XCTAssertEqual(runner.calls, [.init(arguments: ["worktree", "ps", "--limit", "1000", "--json"], timeout: 3)])
    }

    private let columnArgs = ["terminal", "list", "--include-visual-layouts", "--limit", "1000", "--json"]
    private let columnsJSON = #"{"ok":true,"result":{"visualLayouts":[{"worktreeId":"w1","worktreePath":"/p","root":{"type":"split","direction":"horizontal","first":{"type":"group"},"second":{"type":"group"}}}]}}"#

    func test_columnCountsは決まった引数とtimeout5で呼ぶ() {
        let runner = FakeRunner()
        runner.register(columnArgs, stdout: columnsJSON)
        XCTAssertEqual(Open49CLI(runner: runner).columnCounts(), ["w1": 2])
        XCTAssertEqual(runner.calls, [.init(arguments: columnArgs, timeout: 5)])
    }

    func test_columnCountsは失敗でnil() {
        XCTAssertNil(Open49CLI(runner: FakeRunner()).columnCounts())  // 未登録
        let failing: [(Int32, String, Bool)] = [
            (0, columnsJSON, true),             // タイムアウト
            (1, columnsJSON, false),            // exit≠0
            (0, "not json", false),             // 読めない出力
            (0, #"{"ok":false}"#, false),       // ok: false
        ]
        for (code, out, timedOut) in failing {
            let runner = FakeRunner()
            runner.register(columnArgs, exitCode: code, stdout: out, timedOut: timedOut)
            XCTAssertNil(Open49CLI(runner: runner).columnCounts(), "exit=\(code) timedOut=\(timedOut) out=\(out)")
        }
    }
}
