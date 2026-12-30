import CoreGraphics
import Foundation

/// 画面上のウインドウを指す、実行中だけ有効な目印（AX 側が渡す番号）。
public struct WindowHandle: Hashable, Sendable {
    public let id: Int

    public init(id: Int) {
        self.id = id
    }
}

/// Orca の一覧のウインドウと、画面上のウインドウを突き合わせた1件。
public struct MatchedWindow: Equatable, Sendable {
    public let windowKey: String
    public let title: String
    /// このウインドウが開いているワークスペースの key（`OrcaWorkspace.worktreeId` と同じ値）
    public let workspaceKeys: [String]
    public let handle: WindowHandle
    /// AX 座標（下向きが正）での枠
    public let frame: CGRect

    public init(windowKey: String, title: String, workspaceKeys: [String],
                handle: WindowHandle, frame: CGRect) {
        self.windowKey = windowKey
        self.title = title
        self.workspaceKeys = workspaceKeys
        self.handle = handle
        self.frame = frame
    }
}

/// 49インチに並べるウインドウの選び方と、閉じてよいかの判定。
public enum Lineup {
    /// これより長く使われていないワークスペースだけを閉じる対象にする（秒）。ちょうど同じ長さは対象外。
    public static let idleLimit: TimeInterval = 86_400

    /// 中心が `area` の中にあるウインドウを、上段→下段、段の中では x の小さい順に並べる。
    /// 上段は中心の y が `area.midY` より小さいもの（AX は下向きが正）。x が同じなら入力順を保つ。
    public static func members(_ windows: [MatchedWindow], area: CGRect) -> [MatchedWindow] {
        let inside = windows.enumerated().filter { _, window in
            area.contains(CGPoint(x: window.frame.midX, y: window.frame.midY))
        }
        let sorted = inside.sorted { lhs, rhs in
            let lhsRow = row(of: lhs.element, in: area)
            let rhsRow = row(of: rhs.element, in: area)
            if lhsRow != rhsRow { return lhsRow < rhsRow }
            if lhs.element.frame.minX != rhs.element.frame.minX {
                return lhs.element.frame.minX < rhs.element.frame.minX
            }
            return lhs.offset < rhs.offset
        }
        return sorted.map(\.element)
    }

    /// 閉じてよいなら true。仕事の途中のウインドウを閉じる害が大きいので、
    /// 1つでも確信が持てない点があれば false（閉じない）に倒す。
    ///
    /// 次をすべて満たすときだけ true:
    /// - `workspaceKeys` が1つ以上あり、呼び出し元（`callerId`）のワークスペースを含まない
    /// - 一覧が取れていて、途中で切れていない
    /// - すべての key が一覧にあり、`lastUsedAt` が `now` から `idleLimit` より長く前
    /// - それらのワークスペースの `agentStates` がすべて `"done"`（空なら true）
    public static func shouldClose(_ window: MatchedWindow, callerId: String,
                                   workspaces: OrcaWorkspaceList?, now: Date) -> Bool {
        let keys = window.workspaceKeys
        guard !keys.isEmpty, !keys.contains(callerId) else { return false }
        guard let workspaces, !workspaces.truncated else { return false }

        for key in keys {
            guard let workspace = workspaces.workspaces.first(where: { $0.worktreeId == key }),
                  let lastUsedAt = workspace.lastUsedAt,
                  now.timeIntervalSince(lastUsedAt) > idleLimit,
                  workspace.agentStates.allSatisfy({ $0 == "done" })
            else { return false }
        }
        return true
    }

    /// 0 が上段、1 が下段。
    private static func row(of window: MatchedWindow, in area: CGRect) -> Int {
        window.frame.midY < area.midY ? 0 : 1
    }
}
