import XCTest
@testable import MultiviewCore

final class OrcaWorkspaceTests: XCTestCase {
    func testDecodeSkipsArchivedAndMapsKinds() throws {
        let list = try OrcaWorkspaceList.decode(OrcaFixtures.psJSON)
        XCTAssertFalse(list.workspaces.contains { $0.isArchived })
        XCTAssertEqual(list.workspaces.count, 7)
        XCTAssertEqual(list.totalCount, 8)
        XCTAssertFalse(list.truncated)
        XCTAssertEqual(list.workspaces.first { $0.worktreeId == "folder:F1" }?.kind, .folder)
        XCTAssertEqual(list.workspaces.first { $0.worktreeId == "R1::/p/app" }?.kind, .git)
        XCTAssertEqual(list.workspaces.first { $0.worktreeId == "R1::/p/app::workspace:U1" }?.lastActivityAt,
                       Date(timeIntervalSince1970: 1796346466.514))
    }

    func testDecodeKeepsListOrder() throws {
        let ids = try OrcaFixtures.list().workspaces.map(\.worktreeId)
        XCTAssertEqual(ids, OrcaFixtures.allIds.filter { $0 != OrcaFixtures.archived })
    }

    func testDecodeMapsFields() throws {
        let settings = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.wsSettings))
        XCTAssertEqual(settings.worktreeInstanceId, "U1")
        XCTAssertEqual(settings.repoId, "R1")
        XCTAssertEqual(settings.repo, "app")
        XCTAssertEqual(settings.displayName, "画面の設定")
        XCTAssertEqual(settings.path, "/p/app-ws1")
        XCTAssertTrue(settings.unread)
        XCTAssertFalse(settings.isMainWorktree)
        XCTAssertEqual(settings.id, OrcaFixtures.wsSettings)
        XCTAssertEqual(settings.stableKey, "ws:U1")

        let main = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.mainApp))
        XCTAssertTrue(main.isMainWorktree)
        XCTAssertEqual(main.branch, "main")
        XCTAssertEqual(main.worktreeInstanceId, "M1")
        XCTAssertEqual(main.stableKey, "ws:M1")

        let working = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.wsWorking))
        XCTAssertEqual(working.sidebarStatus, "working")
        XCTAssertTrue(working.isActive)
        XCTAssertEqual(working.agentStates, ["working"])

        let folder = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.folderDocs))
        XCTAssertEqual(folder.repoId, "folder-workspace:F2")
        XCTAssertNil(folder.worktreeInstanceId)
        XCTAssertEqual(folder.stableKey, "folder:F1")
    }

    func testSamePathWorkspacesStayDistinct() throws {
        let a = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.wsLabA))
        let b = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.wsLabB))
        XCTAssertEqual(a.path, b.path)
        XCTAssertNotEqual(a.stableKey, b.stableKey)
    }

    func testDecodeAcceptsMissingOptionalFields() throws {
        // worktreeInstanceId・agents・lastActivityAt が無くても読める
        let json = """
        {"ok":true,"result":{"worktrees":[{
          "worktreeId":"R9::/p/min","repoId":"R9","repo":"min","displayName":"min",
          "path":"/p/min","branch":"main","isMainWorktree":true,"isArchived":false,
          "sidebarStatus":"inactive","unread":false,"isActive":false
        }],"totalCount":1,"truncated":false}}
        """
        let list = try OrcaWorkspaceList.decode(Data(json.utf8))
        XCTAssertEqual(list.workspaces.count, 1)
        let w = list.workspaces[0]
        XCTAssertNil(w.worktreeInstanceId)
        XCTAssertNil(w.lastActivityAt)
        XCTAssertEqual(w.agentStates, [])
        XCTAssertEqual(w.kind, .git)
    }

    func testDecodeReportsTruncated() throws {
        let json = #"{"ok":true,"result":{"worktrees":[],"totalCount":1500,"truncated":true}}"#
        let list = try OrcaWorkspaceList.decode(Data(json.utf8))
        XCTAssertTrue(list.truncated)
        XCTAssertEqual(list.totalCount, 1500)
    }

    func testDecodeFailsWhenOkIsFalse() {
        let json = #"{"ok":false,"error":{"code":"runtime_unavailable","message":"x"}}"#
        XCTAssertThrowsError(try OrcaWorkspaceList.decode(Data(json.utf8)))
    }

    func testDecodeFailsOnGarbage() {
        XCTAssertThrowsError(try OrcaWorkspaceList.decode(Data("not json".utf8)))
        XCTAssertThrowsError(try OrcaWorkspaceList.decode(Data(#"{"ok":true}"#.utf8)))
    }

    // MARK: 安定キー（OrcaRef）

    func testMainWorktreeKeyUsesInstanceId() throws {
        let main = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.mainApp))
        XCTAssertEqual(main.stableKey, "ws:M1")
        XCTAssertEqual(main.ref, OrcaRef(worktreeId: OrcaFixtures.mainApp, instanceId: "M1", isMain: true))
    }

    func testGitWorktreeKeyDiffersFromMain() throws {
        let wt = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.wtApp))
        let main = try XCTUnwrap(OrcaFixtures.workspace(OrcaFixtures.mainApp))
        XCTAssertEqual(wt.stableKey, "ws:W1")
        XCTAssertNotEqual(wt.stableKey, main.stableKey)
        XCTAssertFalse(wt.ref.isMain)
    }

    func testRefKeyFallsBackWithoutInstance() {
        XCTAssertEqual(OrcaRef(worktreeId: "R1::/p/x::workspace:U9", instanceId: nil, isMain: false).stableKey, "ws:U9")
        XCTAssertEqual(OrcaRef(worktreeId: "folder:F1", instanceId: nil, isMain: false).stableKey, "folder:F1")
    }

    func testAllFixtureStableKeysAreUnique() throws {
        let keys = try OrcaFixtures.list().workspaces.compactMap(\.stableKey)
        XCTAssertEqual(keys.count, 7)
        XCTAssertEqual(Set(keys).count, keys.count)
    }

    func testRefRoundTripsThroughJSON() throws {
        let ref = OrcaRef(worktreeId: "R1::/p/x", instanceId: "M1", isMain: true)
        let decoded = try JSONDecoder().decode(OrcaRef.self, from: JSONEncoder().encode(ref))
        XCTAssertEqual(decoded, ref)
    }

    // MARK: 安定キー（worktreeId だけから作るフォールバック）

    func testStableKeyForChildWorkspace() {
        XCTAssertEqual(OrcaStableKey.make(worktreeId: "R1::/p/x::workspace:U1"), "ws:U1")
    }

    func testStableKeyForMainWorktree() {
        XCTAssertEqual(OrcaStableKey.make(worktreeId: "R1::/p/x"), "main:R1")
    }

    func testStableKeyForFolderWorkspace() {
        XCTAssertEqual(OrcaStableKey.make(worktreeId: "folder:F1"), "folder:F1")
    }

    func testStableKeyIgnoresPathChange() {
        XCTAssertEqual(OrcaStableKey.make(worktreeId: "R1::/old::workspace:U1"),
                       OrcaStableKey.make(worktreeId: "R1::/new/place::workspace:U1"))
    }

    func testStableKeyForGarbageIsNil() {
        XCTAssertNil(OrcaStableKey.make(worktreeId: ""))
        XCTAssertNil(OrcaStableKey.make(worktreeId: "garbage"))
    }

    // MARK: 最後に使った時刻

    /// agents の中身だけ差し替えた1件の JSON を読む。
    private func decodeOne(agents: String?) throws -> OrcaWorkspace {
        let agentsPart = agents.map { ",\"agents\":\($0)" } ?? ""
        let json = """
        {"ok":true,"result":{"worktrees":[{
          "worktreeId":"R9::/p/min","repoId":"R9","repo":"min","displayName":"min",
          "path":"/p/min","branch":"main","isMainWorktree":true,"isArchived":false,
          "sidebarStatus":"inactive","unread":false,"isActive":false\(agentsPart)
        }],"totalCount":1,"truncated":false}}
        """
        return try XCTUnwrap(try OrcaWorkspaceList.decode(Data(json.utf8)).workspaces.first)
    }

    func testLastAgentStateAtIsLatestStateStartedAt() throws {
        let w = try decodeOne(agents: #"[{"state":"idle","stateStartedAt":1000000000000},{"state":"working","stateStartedAt":1000000500000}]"#)
        XCTAssertEqual(w.lastAgentStateAt, Date(timeIntervalSince1970: 1_000_000_500))
    }

    func testLastAgentStateAtNilWithoutAgents() throws {
        XCTAssertNil(try decodeOne(agents: nil).lastAgentStateAt)
        XCTAssertNil(try decodeOne(agents: "[]").lastAgentStateAt)
        XCTAssertNil(try decodeOne(agents: #"[{"state":"idle"}]"#).lastAgentStateAt)
    }

    func testAgentWithoutStateIsUnknownAndBlocksClosing() throws {
        let w = try decodeOne(agents: #"[{"state":"done","stateStartedAt":1000000000000},{"stateStartedAt":1000000000000}]"#)
        XCTAssertEqual(w.agentStates, ["done", "unknown"])

        let window = MatchedWindow(windowKey: "k", title: "t", workspaceKeys: [w.worktreeId],
                                   handle: WindowHandle(id: 1), frame: .zero)
        let list = OrcaWorkspaceList(workspaces: [w], totalCount: 1, truncated: false)
        let now = Date(timeIntervalSince1970: 1_000_000_000 + Lineup.idleLimit * 2)
        XCTAssertFalse(Lineup.shouldClose(window, callerId: "me", workspaces: list, now: now))
    }

    func testLastUsedAtTakesNewer() {
        func make(activity: Double?, agent: Double?) -> OrcaWorkspace {
            OrcaWorkspace(worktreeId: "R::/p", repoId: "R", repo: "r", displayName: "r", path: "/p",
                          branch: "main", isMainWorktree: false, kind: .git, sidebarStatus: "idle",
                          unread: false, isActive: false, isArchived: false,
                          lastActivityAt: activity.map { Date(timeIntervalSince1970: $0) },
                          lastAgentStateAt: agent.map { Date(timeIntervalSince1970: $0) })
        }
        XCTAssertEqual(make(activity: 100, agent: 200).lastUsedAt, Date(timeIntervalSince1970: 200))
        XCTAssertEqual(make(activity: 200, agent: 100).lastUsedAt, Date(timeIntervalSince1970: 200))
        XCTAssertEqual(make(activity: 100, agent: nil).lastUsedAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(make(activity: nil, agent: 200).lastUsedAt, Date(timeIntervalSince1970: 200))
        XCTAssertNil(make(activity: nil, agent: nil).lastUsedAt)
    }
}
