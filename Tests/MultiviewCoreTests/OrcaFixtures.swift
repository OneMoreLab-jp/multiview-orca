import Foundation
@testable import MultiviewCore

/// `orca worktree ps --json` と同じ形の偽の一覧。名前はすべて架空。
///
/// 載っている8件（6種類 + git worktree の wt-app + アーカイブ済み。lab-a と lab-b は別の件）:
/// ws-settings / main-app / wt-app / ws-lab-a / ws-lab-b / ws-working / folder-docs / archived
/// （archived は一覧に載るが、`OrcaWorkspaceList.decode` では除かれる）
///
/// テストからは次のラベル（worktreeId の文字列）で各件を指す。
/// `OrcaFixtures.workspace(_:)` で、読み込み済みの `OrcaWorkspace` も引ける。
enum OrcaFixtures {
    // MARK: ラベル（worktreeId）
    static let wsSettings = "R1::/p/app::workspace:U1"
    static let mainApp = "R1::/p/app"
    /// main-app と同じリポジトリの git worktree（id の形は main と同じ `<repoId>::<path>`）
    static let wtApp = "R1::/p/app-worktrees/x"
    static let wsLabA = "R2::/p/lab::workspace:U2"
    static let wsLabB = "R2::/p/lab::workspace:U3"
    static let wsWorking = "R3::/p/work::workspace:U4"
    static let folderDocs = "folder:F1"
    static let archived = "R4::/p/old::workspace:U5"

    /// 一覧に載っている全件（アーカイブ済みを含む）の worktreeId
    static let allIds = [wsSettings, mainApp, wtApp, wsLabA, wsLabB, wsWorking, folderDocs, archived]

    /// 読み込み済みの一覧（アーカイブ済みは除かれている）
    static func list() throws -> OrcaWorkspaceList {
        try OrcaWorkspaceList.decode(psJSON)
    }

    /// ラベルで引いた、読み込み済みの1件。無ければテストを失敗させる前提で nil。
    static func workspace(_ worktreeId: String) throws -> OrcaWorkspace? {
        try list().workspaces.first { $0.worktreeId == worktreeId }
    }

    // MARK: 偽の一覧
    static let psJSON: Data = Data(psJSONString.utf8)

    /// worktree 1件ぶんの JSON。本物の出力にある余計な項目も少し混ぜ、読み飛ばせることを確かめる。
    private static func entry(
        worktreeId: String,
        instanceId: String?,
        repoId: String,
        repo: String,
        displayName: String,
        path: String,
        branch: String,
        isMain: Bool = false,
        kind: String = "git",
        sidebarStatus: String = "inactive",
        unread: Bool = false,
        isActive: Bool = false,
        isArchived: Bool = false,
        lastActivityAt: Int = 1796000000000,
        agents: String = "[]"
    ) -> String {
        let instance = instanceId.map { "\"worktreeInstanceId\": \"\($0)\"," } ?? ""
        return """
        {
          "workspaceKind": "\(kind)",
          "worktreeId": "\(worktreeId)",
          "repoId": "\(repoId)",
          "hostId": "local",
          "repo": "\(repo)",
          "path": "\(path)",
          "branch": "\(branch)",
          "isArchived": \(isArchived),
          "isMainWorktree": \(isMain),
          \(instance)
          "parentWorktreeId": null,
          "childWorktreeIds": [],
          "displayName": "\(displayName)",
          "workspaceStatus": "in-progress",
          "lastActivityAt": \(lastActivityAt),
          "linkedIssue": null,
          "comment": "",
          "isPinned": false,
          "isActive": \(isActive),
          "unread": \(unread),
          "preview": "",
          "status": "active",
          "sidebarStatus": "\(sidebarStatus)",
          "agents": \(agents)
        }
        """
    }

    private static let psJSONString: String = {
        let items = [
            entry(worktreeId: wsSettings, instanceId: "U1", repoId: "R1", repo: "app",
                  displayName: "画面の設定", path: "/p/app-ws1", branch: "refs/heads/settings",
                  unread: true, lastActivityAt: 1796346466514),
            entry(worktreeId: mainApp, instanceId: "M1", repoId: "R1", repo: "app",
                  displayName: "main", path: "/p/app", branch: "main", isMain: true),
            entry(worktreeId: wtApp, instanceId: "W1", repoId: "R1", repo: "app",
                  displayName: "worktree x", path: "/p/app-worktrees/x", branch: "refs/heads/x"),
            entry(worktreeId: wsLabA, instanceId: "U2", repoId: "R2", repo: "lab",
                  displayName: "実験A", path: "/p/lab", branch: "refs/heads/lab-a"),
            entry(worktreeId: wsLabB, instanceId: "U3", repoId: "R2", repo: "lab",
                  displayName: "実験B", path: "/p/lab", branch: "refs/heads/lab-b"),
            entry(worktreeId: wsWorking, instanceId: "U4", repoId: "R3", repo: "work",
                  displayName: "作業中", path: "/p/work-ws", branch: "refs/heads/work",
                  sidebarStatus: "working", isActive: true,
                  agents: "[{\"state\":\"working\",\"agentType\":\"claude\"}]"),
            entry(worktreeId: folderDocs, instanceId: nil, repoId: "folder-workspace:F2", repo: "docs",
                  displayName: "資料まとめ", path: "/p/docs", branch: "", kind: "folder-workspace"),
            entry(worktreeId: archived, instanceId: "U5", repoId: "R4", repo: "old",
                  displayName: "古い作業", path: "/p/old-ws", branch: "refs/heads/old",
                  isArchived: true),
        ]
        return """
        {
          "id": "00000000-0000-0000-0000-000000000000",
          "ok": true,
          "result": {
            "worktrees": [\(items.joined(separator: ",\n"))],
            "totalCount": \(items.count),
            "truncated": false
          },
          "_meta": {"runtimeId": "fake"}
        }
        """
    }()
}
