import CoreGraphics
import XCTest
@testable import MultiviewCore

final class TriggerTests: XCTestCase {
    private let key = "r::/Users/example/p::workspace:u1"
    private let screen49 = ScreenInfo(frame: CGRect(x: 0, y: -1152, width: 4096, height: 1152),
                                      visibleFrame: CGRect(x: 0, y: -1122, width: 4096, height: 1122))
    private let mainScreen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                                        visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
    private let on49 = CGRect(x: 100, y: -1000, width: 800, height: 600)
    private let off49 = CGRect(x: 100, y: 100, width: 800, height: 600)

    /// `workspaces` の閉包が呼ばれた回数
    private var reads = 0

    private func window(focused: Bool = true, key: String?, kind: String = "workspace") -> OrcaWindow {
        OrcaWindow(windowKey: "k", kind: kind, title: "t", workspaceKeys: [],
                   focused: focused, activeWorkspaceKey: key)
    }

    private func list(_ worktreeId: String, path: String = "/Users/example/p",
                      displayName: String = "p") -> OrcaWorkspaceList {
        let workspace = OrcaWorkspace(
            worktreeId: worktreeId, repoId: "r", repo: "p", displayName: displayName, path: path,
            branch: "main", isMainWorktree: false, kind: .git, sidebarStatus: "", unread: false,
            isActive: false, isArchived: false)
        return OrcaWorkspaceList(workspaces: [workspace], totalCount: 1, truncated: false)
    }

    private func resolve(_ windows: [OrcaWindow]?, frame: CGRect?, screens: [ScreenInfo]? = nil,
                         workspaces: OrcaWorkspaceList? = nil) -> TriggerDecision {
        Trigger.resolve(windows: windows, focusedFrame: frame, screens: screens ?? [mainScreen, screen49]) {
            reads += 1
            return workspaces
        }
    }

    func test_nilWindows_stopsOrcaSilent() {
        XCTAssertEqual(resolve(nil, frame: on49), .stop("Orca が応答しません"))
    }

    func test_noFocused_stops() {
        XCTAssertEqual(resolve([window(focused: false, key: key)], frame: on49),
                       .stop("手前の Orca のウィンドウが分かりません"))
    }

    func test_focusedWithoutWorkspace_stops() {
        XCTAssertEqual(resolve([window(key: nil)], frame: on49),
                       .stop("このウィンドウにはワークスペースがありません"))
    }

    func test_no49Screen_stops() {
        XCTAssertEqual(resolve([window(key: key)], frame: off49, screens: [mainScreen]),
                       .stop("49インチの画面が見つかりません"))
    }

    func test_nilFrame_stops() {
        XCTAssertEqual(resolve([window(key: key)], frame: nil), .stop("手前のウィンドウの位置を読めません"))
    }

    func test_focusedOffThe49_arranges_withoutReadingWorkspaces() {
        let decision = resolve([window(focused: false, key: "other"), window(key: key, kind: "main")],
                               frame: off49, workspaces: list(key))
        XCTAssertEqual(decision, .arrange(workspaceKey: key))
        XCTAssertEqual(reads, 0)
    }

    func test_focusedOnThe49_opensFolder() {
        XCTAssertEqual(resolve([window(key: key)], frame: on49, workspaces: list(key)),
                       .openFolder(path: "/Users/example/p", name: "p"))
    }

    func test_focusedOnThe49_emptyDisplayName_usesLastPathComponent() {
        let workspaces = list(key, path: "/Users/example/folder", displayName: "")
        XCTAssertEqual(resolve([window(key: key)], frame: on49, workspaces: workspaces),
                       .openFolder(path: "/Users/example/folder", name: "folder"))
    }

    func test_focusedOnThe49_unknownWorkspace_stops() {
        XCTAssertEqual(resolve([window(key: key)], frame: on49, workspaces: list("r::/Users/example/other")),
                       .stop("フォルダの場所が分かりません"))
    }

    func test_focusedOnThe49_nilList_stops() {
        XCTAssertEqual(resolve([window(key: key)], frame: on49, workspaces: nil),
                       .stop("フォルダの場所が分かりません"))
    }

    func test_focusedOnThe49_emptyPath_stops() {
        XCTAssertEqual(resolve([window(key: key)], frame: on49, workspaces: list(key, path: "")),
                       .stop("フォルダの場所が分かりません"))
    }
}
