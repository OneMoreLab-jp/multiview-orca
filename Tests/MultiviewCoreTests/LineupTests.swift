import CoreGraphics
import Foundation
import XCTest
@testable import MultiviewCore

final class LineupTests: XCTestCase {
    // MARK: members

    private let area = CGRect(x: 0, y: -1122, width: 4096, height: 1122)

    private func window(_ key: String, x: CGFloat, y: CGFloat, width: CGFloat = 500, height: CGFloat = 500)
        -> MatchedWindow {
        MatchedWindow(windowKey: key, title: key, workspaceKeys: [],
                      handle: WindowHandle(id: 0), frame: CGRect(x: x, y: y, width: width, height: height))
    }

    func test_membersは上段から下段へ段ごとにxの小さい順で並べる() {
        let windows = [
            window("下右", x: 2000, y: -400),
            window("上右", x: 1500, y: -1100),
            window("下左", x: 100, y: -400),
            window("上左", x: 300, y: -1100),
        ]
        let result = Lineup.members(windows, area: area)
        XCTAssertEqual(result.map(\.windowKey), ["上左", "上右", "下左", "下右"])
    }

    func test_membersは中心が画面の外のウインドウを入れない() {
        let windows = [
            window("中", x: 100, y: -1000),
            window("左の別画面", x: -3000, y: -1000),
            window("右の別画面", x: 5000, y: -1000),
            window("上の別画面", x: 100, y: -2500),
            window("下の別画面", x: 100, y: 500),
        ]
        let result = Lineup.members(windows, area: area)
        XCTAssertEqual(result.map(\.windowKey), ["中"])
    }

    func test_membersは中心が内側ならはみ出していても入れる() {
        // 中心は (2048, -561) で area の中。枠は area の左右にはみ出している
        let wide = window("はみ出し", x: -500, y: -1500, width: 5096, height: 1878)
        XCTAssertEqual(Lineup.members([wide], area: area).map(\.windowKey), ["はみ出し"])
    }

    func test_membersは同じ段で同じxなら入力順を保つ() {
        let windows = [
            window("a", x: 100, y: -1000),
            window("b", x: 100, y: -1000),
            window("c", x: 100, y: -1000),
        ]
        XCTAssertEqual(Lineup.members(windows, area: area).map(\.windowKey), ["a", "b", "c"])
    }

    func test_membersは空なら空を返す() {
        XCTAssertEqual(Lineup.members([], area: area), [])
    }

    // MARK: shouldClose

    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func workspace(_ id: String, idleSeconds: TimeInterval?, agentStates: [String] = [])
        -> OrcaWorkspace {
        OrcaWorkspace(
            worktreeId: id, repoId: "r", repo: "r", displayName: id, path: "/p/\(id)", branch: "main",
            isMainWorktree: false, kind: .git, sidebarStatus: "", unread: false, isActive: false,
            isArchived: false, lastActivityAt: idleSeconds.map { now.addingTimeInterval(-$0) },
            agentStates: agentStates)
    }

    private func list(_ workspaces: [OrcaWorkspace], truncated: Bool = false) -> OrcaWorkspaceList {
        OrcaWorkspaceList(workspaces: workspaces, totalCount: workspaces.count, truncated: truncated)
    }

    private func target(_ keys: [String]) -> MatchedWindow {
        MatchedWindow(windowKey: "w", title: "w", workspaceKeys: keys,
                      handle: WindowHandle(id: 1), frame: .zero)
    }

    private func shouldClose(_ keys: [String], caller: String = "me", _ workspaces: OrcaWorkspaceList?) -> Bool {
        Lineup.shouldClose(target(keys), callerId: caller, workspaces: workspaces, now: now)
    }

    func test_idleLimitは24時間() {
        XCTAssertEqual(Lineup.idleLimit, 86_400)
    }

    func test_24時間を超えて全部doneなら閉じる() {
        let ws = list([workspace("a", idleSeconds: 86_401, agentStates: ["done"])])
        XCTAssertTrue(shouldClose(["a"], ws))
    }

    func test_ちょうど24時間は閉じない() {
        let ws = list([workspace("a", idleSeconds: 86_400, agentStates: ["done"])])
        XCTAssertFalse(shouldClose(["a"], ws))
    }

    func test_86401秒は閉じる() {
        let ws = list([workspace("a", idleSeconds: 86_401)])
        XCTAssertTrue(shouldClose(["a"], ws))
    }

    func test_agentStatesが空なら閉じてよい() {
        let ws = list([workspace("a", idleSeconds: 200_000, agentStates: [])])
        XCTAssertTrue(shouldClose(["a"], ws))
    }

    func test_自分のワークスペースを含むなら閉じない() {
        let ws = list([workspace("me", idleSeconds: 200_000), workspace("a", idleSeconds: 200_000)])
        XCTAssertFalse(shouldClose(["a", "me"], caller: "me", ws))
    }

    func test_workspaceKeysが空なら閉じない() {
        let ws = list([workspace("a", idleSeconds: 200_000)])
        XCTAssertFalse(shouldClose([], ws))
    }

    func test_一覧がnilなら閉じない() {
        XCTAssertFalse(shouldClose(["a"], nil))
    }

    func test_一覧が切れているなら閉じない() {
        let ws = list([workspace("a", idleSeconds: 200_000)], truncated: true)
        XCTAssertFalse(shouldClose(["a"], ws))
    }

    func test_一覧に見つからないkeyがあれば閉じない() {
        let ws = list([workspace("a", idleSeconds: 200_000)])
        XCTAssertFalse(shouldClose(["a", "missing"], ws))
        XCTAssertFalse(shouldClose(["missing"], ws))
    }

    func test_lastUsedAtがnilなら閉じない() {
        let ws = list([workspace("a", idleSeconds: nil)])
        XCTAssertFalse(shouldClose(["a"], ws))
    }

    func test_agentStatesにdone以外が1つでもあれば閉じない() {
        for state in ["working", "blocked", "waiting", "unknown-state", ""] {
            let ws = list([workspace("a", idleSeconds: 200_000, agentStates: ["done", state])])
            XCTAssertFalse(shouldClose(["a"], ws), "state=\(state)")
        }
    }

    func test_keyが2つで片方だけ24時間以内なら閉じない() {
        let ws = list([workspace("a", idleSeconds: 200_000), workspace("b", idleSeconds: 3_600)])
        XCTAssertFalse(shouldClose(["a", "b"], ws))
    }

    func test_keyが2つで両方24時間超ならどちらもdoneのとき閉じる() {
        let ws = list([workspace("a", idleSeconds: 200_000, agentStates: ["done"]),
                       workspace("b", idleSeconds: 90_000, agentStates: ["done", "done"])])
        XCTAssertTrue(shouldClose(["a", "b"], ws))
    }

    func test_keyが2つで片方だけworkingなら閉じない() {
        let ws = list([workspace("a", idleSeconds: 200_000, agentStates: ["done"]),
                       workspace("b", idleSeconds: 200_000, agentStates: ["working"])])
        XCTAssertFalse(shouldClose(["a", "b"], ws))
    }

    func test_lastUsedAtが未来でも閉じない() {
        let ws = list([workspace("a", idleSeconds: -100)])
        XCTAssertFalse(shouldClose(["a"], ws))
    }
}
