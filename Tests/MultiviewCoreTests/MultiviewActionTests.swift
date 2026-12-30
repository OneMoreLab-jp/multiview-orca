import CoreGraphics
import Foundation
import XCTest
@testable import MultiviewCore

final class MultiviewActionTests: XCTestCase {
    private let key = "r::/Users/example/p::workspace:u1"
    private let windowListArgs = ["window", "list", "--json"]
    private let psArgs = ["worktree", "ps", "--limit", "1000", "--json"]

    private var runner: FakeRunner!
    private var driver: FakeDriver!
    private var opened: [String] = []
    private var openSucceeds = true

    override func setUp() {
        super.setUp()
        runner = FakeRunner()
        driver = FakeDriver()
        driver.screenList = [
            ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                       visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080)),
            ScreenInfo(frame: CGRect(x: 0, y: -1152, width: 4096, height: 1152),
                       visibleFrame: CGRect(x: 0, y: -1122, width: 4096, height: 1122)),
        ]
        opened = []
        openSucceeds = true
        runner.register(windowListArgs, stdout: """
        {"ok":true,"result":{"windows":[{"windowKey":"main","kind":"main","title":"t","claims":[],
          "focused":true,"view":{"activeWorkspace":{"workspaceKey":"\(key)"}}}]}}
        """)
        runner.register(psArgs, stdout: """
        {"ok":true,"result":{"worktrees":[{"worktreeId":"\(key)","path":"/Users/example/p","displayName":"p"}]}}
        """)
    }

    private func act() -> Open49Outcome {
        MultiviewAction(cli: Open49CLI(runner: runner), driver: driver,
                        openFolder: { [unowned self] path in
                            self.opened.append(path)
                            return self.openSucceeds
                        },
                        now: { Date(timeIntervalSince1970: 2_000_000_000) }, sleep: { _ in })
            .run()
    }

    func test_untrusted_stopsWithoutCallingOrca() {
        driver.trusted = false
        XCTAssertEqual(act(), Open49Outcome(message: Open49.Stop.notTrusted, exitCode: 2))
        XCTAssertEqual(runner.calls.count, 0)
    }

    func test_onThe49_opensFolder_message() {
        driver.focusedFrame = CGRect(x: 100, y: -1000, width: 800, height: 600)
        XCTAssertEqual(act(), Open49Outcome(message: "p のフォルダを開きました", exitCode: 0))
        XCTAssertEqual(opened, ["/Users/example/p"])
    }

    func test_openFolderFails_message() {
        driver.focusedFrame = CGRect(x: 100, y: -1000, width: 800, height: 600)
        openSucceeds = false
        XCTAssertEqual(act(), Open49Outcome(message: "フォルダを開けませんでした", exitCode: 1))
    }

    func test_stopDecision_isExit2() {
        driver.focusedFrame = nil
        XCTAssertEqual(act(), Open49Outcome(message: "手前のウィンドウの位置を読めません", exitCode: 2))
    }

    func test_offThe49_runsOpen49WithFocusedKey() {
        driver.focusedFrame = CGRect(x: 100, y: 100, width: 800, height: 600)
        _ = act()
        XCTAssertTrue(runner.calls.map(\.arguments)
            .contains(["open", "--new-window", "--worktree", "id:" + key, "--json"]))
        XCTAssertEqual(opened, [])
    }
}
