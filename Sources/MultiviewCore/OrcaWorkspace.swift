import Foundation

/// 「どのワークスペースか」を指す値。Orca の一覧の値から作り、照合と安定キーに使う。
public struct OrcaRef: Codable, Equatable, Sendable {
    public var worktreeId: String
    public var instanceId: String?
    public var isMain: Bool

    public init(worktreeId: String, instanceId: String?, isMain: Bool) {
        self.worktreeId = worktreeId
        self.instanceId = instanceId
        self.isMain = isMain
    }

    /// instanceId があれば `ws:<instanceId>`、無ければ `OrcaStableKey.make(worktreeId:)`。
    /// main の worktree も git worktree も `<repoId>::<path>` という同じ形の id になるため、
    /// worktreeId だけでは区別できない。instanceId（Orca が各ワークスペースに振る一意の値）を優先する。
    public var stableKey: String? {
        if let instanceId, !instanceId.isEmpty { return "ws:" + instanceId }
        return OrcaStableKey.make(worktreeId: worktreeId)
    }
}

/// Orca のワークスペースの種類。`folder-workspace` だけがフォルダ、それ以外は git。
public enum OrcaWorkspaceKind: String, Sendable { case git, folder }

/// `orca worktree ps --json` の1件。
/// 同じ `path` に複数のワークスペースが載るので、`path` を一意キーに使わない（一意キーは `stableKey`）。
public struct OrcaWorkspace: Equatable, Identifiable, Sendable {
    public let worktreeId: String
    public let worktreeInstanceId: String?
    public let repoId: String
    public let repo: String
    public let displayName: String
    public let path: String
    public let branch: String
    public let isMainWorktree: Bool
    public let kind: OrcaWorkspaceKind
    public let sidebarStatus: String
    public let unread: Bool
    public let isActive: Bool
    public let isArchived: Bool
    public let lastActivityAt: Date?
    /// `agents[].state` を並び順のまま取り出したもの（`state` が無いものは `"unknown"`）
    public let agentStates: [String]
    /// `agents[].stateStartedAt`(エージェントがその状態に入った時刻)の最新。Claude の動きで進む。
    public let lastAgentStateAt: Date?

    /// 最後に使った時刻。`lastActivityAt` と `lastAgentStateAt` の新しいほう(片方だけならそれ、両方なければ nil)。
    /// `lastActivityAt` だけだと、作業中でも何日も前のままになるため。
    public var lastUsedAt: Date? {
        switch (lastActivityAt, lastAgentStateAt) {
        case let (a?, b?): return max(a, b)
        case let (a?, nil): return a
        case let (nil, b?): return b
        case (nil, nil): return nil
        }
    }

    public var id: String { worktreeId }
    public var stableKey: String? { ref.stableKey }
    /// 「どのワークスペースか」を指す値
    public var ref: OrcaRef {
        OrcaRef(worktreeId: worktreeId, instanceId: worktreeInstanceId, isMain: isMainWorktree)
    }

    public init(worktreeId: String, worktreeInstanceId: String? = nil, repoId: String, repo: String,
                displayName: String, path: String, branch: String, isMainWorktree: Bool,
                kind: OrcaWorkspaceKind, sidebarStatus: String, unread: Bool, isActive: Bool,
                isArchived: Bool, lastActivityAt: Date? = nil, agentStates: [String] = [],
                lastAgentStateAt: Date? = nil) {
        self.worktreeId = worktreeId
        self.worktreeInstanceId = worktreeInstanceId
        self.repoId = repoId
        self.repo = repo
        self.displayName = displayName
        self.path = path
        self.branch = branch
        self.isMainWorktree = isMainWorktree
        self.kind = kind
        self.sidebarStatus = sidebarStatus
        self.unread = unread
        self.isActive = isActive
        self.isArchived = isArchived
        self.lastActivityAt = lastActivityAt
        self.agentStates = agentStates
        self.lastAgentStateAt = lastAgentStateAt
    }
}

/// 読み込んだ一覧。`workspaces` はアーカイブ済みを除いたもので、Orca が返した並びのまま。
public struct OrcaWorkspaceList: Equatable, Sendable {
    public let workspaces: [OrcaWorkspace]
    /// Orca が答えた総数（アーカイブ済みを含みうる）
    public let totalCount: Int
    /// true のときは一覧が途中で切れている。「見つからない」判定に使ってはいけない。
    public let truncated: Bool

    public init(workspaces: [OrcaWorkspace], totalCount: Int, truncated: Bool) {
        self.workspaces = workspaces
        self.totalCount = totalCount
        self.truncated = truncated
    }

    public enum DecodeError: Error, Equatable {
        /// `ok` が false（Orca がエラーを返した）
        case notOk
    }

    /// `orca worktree ps --json` の出力を読む。`ok: false` や形の違うものは throw する。
    public static func decode(_ data: Data) throws -> OrcaWorkspaceList {
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.ok else { throw DecodeError.notOk }
        guard let result = envelope.result else {
            throw DecodingError.keyNotFound(
                Envelope.CodingKeys.result,
                .init(codingPath: [], debugDescription: "result がありません"))
        }
        let workspaces = result.worktrees.map(\.workspace).filter { !$0.isArchived }
        return OrcaWorkspaceList(workspaces: workspaces,
                                 totalCount: result.totalCount ?? result.worktrees.count,
                                 truncated: result.truncated ?? false)
    }

    // MARK: JSON の中間型（足りない項目に寛容。worktreeId だけは必須）

    private struct Envelope: Decodable {
        let ok: Bool
        let result: Result?

        enum CodingKeys: String, CodingKey { case ok, result }

        struct Result: Decodable {
            let worktrees: [Item]
            let totalCount: Int?
            let truncated: Bool?
        }
    }

    private struct Item: Decodable {
        let worktreeId: String
        let worktreeInstanceId: String?
        let repoId: String?
        let repo: String?
        let displayName: String?
        let path: String?
        let branch: String?
        let isMainWorktree: Bool?
        let workspaceKind: String?
        let sidebarStatus: String?
        let unread: Bool?
        let isActive: Bool?
        let isArchived: Bool?
        let lastActivityAt: Double?
        let agents: [Agent]?

        struct Agent: Decodable {
            let state: String?
            let stateStartedAt: Double?
        }

        var workspace: OrcaWorkspace {
            OrcaWorkspace(
                worktreeId: worktreeId,
                worktreeInstanceId: worktreeInstanceId,
                repoId: repoId ?? "",
                repo: repo ?? "",
                displayName: displayName ?? "",
                path: path ?? "",
                branch: branch ?? "",
                isMainWorktree: isMainWorktree ?? false,
                kind: workspaceKind == "folder-workspace" ? .folder : .git,
                sidebarStatus: sidebarStatus ?? "",
                unread: unread ?? false,
                isActive: isActive ?? false,
                isArchived: isArchived ?? false,
                // Orca はミリ秒のエポックで返す
                lastActivityAt: lastActivityAt.map { Date(timeIntervalSince1970: $0 / 1000) },
                // state が無いものも数える（閉じてよいかの判定で「done でない」に倒す）
                agentStates: (agents ?? []).map { $0.state ?? "unknown" },
                lastAgentStateAt: (agents ?? []).compactMap(\.stateStartedAt).max()
                    .map { Date(timeIntervalSince1970: $0 / 1000) })
        }
    }
}

/// `worktreeId` だけから作る、パスを含まない識別子。`worktreeInstanceId` が無いとき（フォルダ等）の代わり。
/// 通常は `OrcaRef.stableKey`（instanceId 優先）を使う。
public enum OrcaStableKey {
    private static let workspaceSeparator = "::workspace:"

    /// - `folder:…` はそのまま
    /// - `…::workspace:<UUID>` は `ws:<UUID>`
    /// - `<repoId>::<path>`（メインの worktree）は `main:<repoId>`
    /// - どれにも当てはまらなければ nil
    public static func make(worktreeId: String) -> String? {
        if worktreeId.hasPrefix("folder:") {
            return worktreeId.count > "folder:".count ? worktreeId : nil
        }
        if let range = worktreeId.range(of: workspaceSeparator, options: .backwards) {
            let uuid = worktreeId[range.upperBound...]
            return uuid.isEmpty ? nil : "ws:" + uuid
        }
        if let range = worktreeId.range(of: "::") {
            let repoId = worktreeId[..<range.lowerBound]
            return repoId.isEmpty ? nil : "main:" + repoId
        }
        return nil
    }
}
