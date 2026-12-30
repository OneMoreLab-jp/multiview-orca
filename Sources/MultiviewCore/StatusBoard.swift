import CoreGraphics
import Foundation

/// 状態のマス1枚の中身。
public struct StatusCell: Equatable, Sendable {
    /// 大きく出すプロジェクト名
    public let project: String
    /// 小さく添えるワークスペースの名前。プロジェクト名と同じか空なら nil
    public let detail: String?
    public let status: String
    /// `ProjectColor` の番号
    public let colorIndex: Int
    /// ウィンドウの枠（AX の座標）
    public let frame: CGRect

    public init(project: String, detail: String?, status: String, colorIndex: Int, frame: CGRect) {
        self.project = project
        self.detail = detail
        self.status = status
        self.colorIndex = colorIndex
        self.frame = frame
    }
}

public enum StatusBoardResult: Equatable, Sendable {
    /// 手前のウィンドウから順
    case cells([StatusCell])
    /// 出さないで、理由を知らせる
    case stop(String)
}

/// 49インチにある Orca のウィンドウそれぞれの、プロジェクト名と状態を読む。
/// CLI と AX を待つので、メインスレッドから呼ばない。
public struct StatusBoard {
    static let noCells = "49インチに状態を出せる Orca のウィンドウがありません"
    /// メインウィンドウの AX の題名（`window list` では「メインウィンドウ」なので、題名では照合できない）
    private static let mainAXTitle = "Orca"

    private let cli: Open49CLI
    private let driver: WindowDriving

    public init(cli: Open49CLI, driver: WindowDriving) {
        self.cli = cli
        self.driver = driver
    }

    public func read() -> StatusBoardResult {
        guard driver.isTrusted() else { return .stop(Open49.Stop.notTrusted) }
        guard let screen = ScreenPicker.pick49(driver.screens()) else { return .stop(Open49.Stop.no49) }
        guard let orcaList = cli.listWindows(), let axList = driver.orcaWindows(),
              let workspaces = cli.listWorkspaces()?.workspaces else {
            return .stop(Open49.Stop.orcaSilent)
        }
        let area = screen.visibleFrame
        let windows = Self.windowsByHandle(orcaList, axList)
        let cells = axList.compactMap { ax -> StatusCell? in
            guard !ax.isMinimized, area.contains(CGPoint(x: ax.frame.midX, y: ax.frame.midY)),
                  let window = windows[ax.handle], let key = window.activeWorkspaceKey else { return nil }
            return Self.cell(window: window, workspace: workspaces.first { $0.worktreeId == key }, frame: ax.frame)
        }
        return cells.isEmpty ? .stop(Self.noCells) : .cells(cells)
    }

    /// AX のウィンドウがどの `window list` の1件か。見分けられないものは入らない。
    private static func windowsByHandle(_ orcaList: [OrcaWindow], _ axList: [AXWindowInfo])
        -> [WindowHandle: OrcaWindow] {
        var result: [WindowHandle: OrcaWindow] = [:]
        for matched in Open49.match(orcaList, axList) {
            result[matched.handle] = orcaList.first { $0.windowKey == matched.windowKey }
        }
        let mains = axList.filter {
            !$0.title.hasSuffix(AXTitle.orcaSuffix) && AXTitle.candidates($0.title).contains(mainAXTitle)
        }
        if mains.count == 1, let main = orcaList.first(where: { $0.kind == "main" }) {
            result[mains[0].handle] = main
        }
        return result
    }

    private static func cell(window: OrcaWindow, workspace: OrcaWorkspace?, frame: CGRect) -> StatusCell {
        guard let workspace else {
            // 一覧に無いものを「入力待ち」と言い切らない
            return StatusCell(project: window.title, detail: nil, status: "状態不明",
                              colorIndex: ProjectColor.index(for: window.title), frame: frame)
        }
        let project = workspace.repo.isEmpty ? (workspace.path as NSString).lastPathComponent : workspace.repo
        let name = workspace.displayName
        return StatusCell(project: project, detail: name.isEmpty || name == project ? nil : name,
                          status: statusText(workspace.sidebarStatus),
                          colorIndex: ProjectColor.index(for: project), frame: frame)
    }

    static func statusText(_ sidebarStatus: String) -> String {
        switch sidebarStatus {
        case "working": return "作業中"
        case "permission": return "確認待ち"
        default: return "入力待ち"
        }
    }
}
