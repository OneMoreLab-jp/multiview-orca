import CoreGraphics
import Foundation

/// 手前のウィンドウから決めた「どちらの動きか」。
public enum TriggerDecision: Equatable {
    /// 49インチの右端に足して並べ直す
    case arrange(workspaceKey: String)
    /// ワークスペースのフォルダを開く
    case openFolder(path: String, name: String)
    /// 何もしないで、理由を出す
    case stop(String)
}

public enum Trigger {
    /// 手前のウィンドウが49インチにあればフォルダを開き、ほかの画面にあれば並べる。
    /// `workspaces` は CLI を呼ぶので、フォルダを開くときにだけ呼ぶ。
    public static func resolve(windows: [OrcaWindow]?, focusedFrame: CGRect?, screens: [ScreenInfo],
                               workspaces: () -> OrcaWorkspaceList?) -> TriggerDecision {
        guard let windows else { return .stop(Open49.Stop.orcaSilent) }
        guard let focused = windows.first(where: \.focused) else {
            return .stop("手前の Orca のウィンドウが分かりません")
        }
        guard let key = focused.activeWorkspaceKey else {
            return .stop("このウィンドウにはワークスペースがありません")
        }
        guard let screen = ScreenPicker.pick49(screens) else { return .stop(Open49.Stop.no49) }
        guard let frame = focusedFrame else { return .stop("手前のウィンドウの位置を読めません") }
        guard screen.visibleFrame.contains(CGPoint(x: frame.midX, y: frame.midY)) else {
            return .arrange(workspaceKey: key)
        }
        guard let workspace = workspaces()?.workspaces.first(where: { $0.worktreeId == key }),
              !workspace.path.isEmpty else {
            return .stop("フォルダの場所が分かりません")
        }
        let name = workspace.displayName.isEmpty
            ? (workspace.path as NSString).lastPathComponent
            : workspace.displayName
        return .openFolder(path: workspace.path, name: name)
    }
}
