import XCTest
@testable import MultiviewCore

final class OrcaCLITests: XCTestCase {
    private let psArgs = ["worktree", "ps", "--limit", "1000", "--json"]
    func testListParsesAndPassesLimit() throws {
        let fake = FakeOrcaRunner()
        fake.register(psArgs, data: OrcaFixtures.psJSON)
        let list = OrcaCLI(runner: fake).listWorkspaces()
        XCTAssertEqual(list, try OrcaFixtures.list())
        XCTAssertEqual(fake.calls, [.init(arguments: psArgs, timeout: 3)])
    }

    func testListNilOnTimeoutOrNonZeroExit() {
        let timedOut = FakeOrcaRunner()
        timedOut.register(psArgs, exitCode: 0, data: OrcaFixtures.psJSON, timedOut: true)
        XCTAssertNil(OrcaCLI(runner: timedOut).listWorkspaces())

        let failed = FakeOrcaRunner()
        failed.register(psArgs, exitCode: 1, data: OrcaFixtures.psJSON)
        XCTAssertNil(OrcaCLI(runner: failed).listWorkspaces())

        let broken = FakeOrcaRunner()
        broken.register(psArgs, stdout: "{ これはJSONではない")
        XCTAssertNil(OrcaCLI(runner: broken).listWorkspaces())

        // ok:false も一覧として扱わない
        let notOk = FakeOrcaRunner()
        notOk.register(psArgs, stdout: #"{"ok":false,"error":{"code":"x"}}"#)
        XCTAssertNil(OrcaCLI(runner: notOk).listWorkspaces())
    }
}

/// `ProcessOrcaRunner` は本物の orca を起動しない。存在しない実行ファイルでの振る舞いだけ確かめる。
final class ProcessOrcaRunnerTests: XCTestCase {
    func testMissingExecutableReturnsMinusOne() {
        let runner = ProcessOrcaRunner(executablePath: "/nonexistent/orca-for-test")
        let r = runner.run(["status"], timeout: 3)
        XCTAssertEqual(r.exitCode, -1)
        XCTAssertFalse(r.timedOut)
        XCTAssertTrue(r.stdout.isEmpty)
    }

    func testReadsLargeStdoutWithoutDeadlock() {
        // パイプ（約64KB）を超える出力を出して終わるプロセスでも詰まらず、全部読める
        let runner = ProcessOrcaRunner(executablePath: "/usr/bin/head")
        let r = runner.run(["-c", "300000", "/dev/zero"], timeout: 5)
        XCTAssertEqual(r.exitCode, 0)
        XCTAssertFalse(r.timedOut)
        XCTAssertEqual(r.stdout.count, 300_000)
    }

    func testTimeoutKeepsOutputReadSoFar() {
        // 終わらないプロセスはタイムアウトで止め、それまでの出力は返す
        let runner = ProcessOrcaRunner(executablePath: "/usr/bin/yes")
        let r = runner.run(["abcdefghij"], timeout: 0.5)
        XCTAssertTrue(r.timedOut)
        XCTAssertGreaterThan(r.stdout.count, 65_536)
    }

    func testTimeoutTerminatesProcess() {
        let runner = ProcessOrcaRunner(executablePath: "/bin/sleep")
        let start = Date()
        let r = runner.run(["30"], timeout: 0.5)
        XCTAssertTrue(r.timedOut)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testStdoutIsCappedAt16MiB() {
        // 上限を超えた分は捨てる。読み続けるのでプロセスは詰まらず終わる
        let runner = ProcessOrcaRunner(executablePath: "/usr/bin/head")
        let r = runner.run(["-c", "17000000", "/dev/zero"], timeout: 10)
        XCTAssertEqual(r.exitCode, 0)
        XCTAssertFalse(r.timedOut)
        XCTAssertEqual(r.stdout.count, 16 * 1024 * 1024)
    }

    func testLockedDataDropsBytesOverLimit() {
        let data = LockedData(limit: 5)
        data.append(Data("abc".utf8))
        data.append(Data("defg".utf8))
        data.append(Data("hij".utf8))
        XCTAssertEqual(data.snapshot(), Data("abcde".utf8))
    }

    func testStillRunningProcessDoesNotReadTerminationStatus() {
        var statusWasRead = false
        func status() -> Int32 { statusWasRead = true; return 9 }
        let r = ProcessOrcaRunner.result(isRunning: true, terminationStatus: status(),
                                         stdout: Data("partial".utf8), timedOut: false)
        XCTAssertFalse(statusWasRead)
        XCTAssertEqual(r, OrcaCommandResult(exitCode: -1, stdout: Data("partial".utf8), timedOut: true))
    }

    func testExitCodeAndStdout() {
        let runner = ProcessOrcaRunner(executablePath: "/bin/echo")
        let r = runner.run(["hello"], timeout: 3)
        XCTAssertEqual(r.exitCode, 0)
        XCTAssertFalse(r.timedOut)
        XCTAssertEqual(String(decoding: r.stdout, as: UTF8.self), "hello\n")
    }
}
