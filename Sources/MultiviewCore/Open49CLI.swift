import Foundation

/// `Open49` が使う Orca の CLI 呼び出し。どの呼び出しも終わるまで待つので、メインスレッドから呼ばない。
public struct Open49CLI: Sendable {
    private let runner: OrcaCommandRunning

    public init(runner: OrcaCommandRunning) {
        self.runner = runner
    }

    /// ウィンドウの一覧。失敗・タイムアウト・読めない出力は nil。
    public func listWindows() -> [OrcaWindow]? {
        let r = runner.run(["window", "list", "--json"], timeout: 3)
        guard !r.timedOut, r.exitCode == 0 else { return nil }
        return try? OrcaWindowList.decode(r.stdout)
    }

    /// ワークスペースの一覧（`OrcaCLI.listWorkspaces()` と同じ）。
    public func listWorkspaces() -> OrcaWorkspaceList? {
        OrcaCLI(runner: runner).listWorkspaces()
    }

    /// ワークスペースを新しいウィンドウで開き、そのウィンドウの `windowKey` を返す。
    /// `ok: false`・exit≠0・タイムアウト・`windowKey` が無いときは nil。
    public func openNewWindow(worktreeId: String) -> String? {
        let r = runner.run(["open", "--new-window", "--worktree", Self.selector(worktreeId: worktreeId), "--json"],
                           timeout: 15)
        guard !r.timedOut, r.exitCode == 0,
              let reply = try? JSONDecoder().decode(OpenEnvelope.self, from: r.stdout),
              reply.ok, let key = reply.result?.windowKey, !key.isEmpty else { return nil }
        return key
    }

    /// ウィンドウを前面に出す。exit 0 で true。
    /// 空、"-" で始まる（オプションと解釈されうる）、空白・制御文字を含む `windowKey` では CLI を呼ばない。
    public func focus(windowKey: String) -> Bool {
        guard !windowKey.isEmpty, windowKey.utf8.first != UInt8(ascii: "-"),
              !windowKey.unicodeScalars.contains(where: {
                  $0.properties.isWhitespace || $0.properties.generalCategory == .control
              }) else { return false }
        let r = runner.run(["window", "focus", windowKey, "--json"], timeout: 3)
        return !r.timedOut && r.exitCode == 0
    }

    /// ワークスペースごとの列の数（`worktreeId` → 1〜8）。失敗・タイムアウト・読めない出力は nil。
    public func columnCounts() -> [String: Int]? {
        let r = runner.run(["terminal", "list", "--include-visual-layouts", "--limit", "1000", "--json"], timeout: 5)
        guard !r.timedOut, r.exitCode == 0 else { return nil }
        return try? ColumnCount.decode(r.stdout)
    }

    /// `--worktree` に渡す指定。`folder:` で始まる ID はそのまま、それ以外は `id:` を前に付ける。
    public static func selector(worktreeId: String) -> String {
        worktreeId.hasPrefix("folder:") ? worktreeId : "id:" + worktreeId
    }

    // MARK: JSON の中間型

    private struct OpenEnvelope: Decodable {
        let ok: Bool
        let result: Result?
        struct Result: Decodable { let windowKey: String? }
    }
}
