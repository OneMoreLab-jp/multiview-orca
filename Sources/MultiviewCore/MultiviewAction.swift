import Foundation

/// Shift 3回で動く1回ぶん。手前のウィンドウを見て、並べるかフォルダを開くかを決めて動かす。
/// CLI と AX を待つので、メインスレッドから呼ばない。
public struct MultiviewAction {
    private let cli: Open49CLI
    private let driver: WindowDriving
    private let openFolder: (String) -> Bool
    private let now: () -> Date
    private let sleep: (TimeInterval) -> Void

    public init(cli: Open49CLI, driver: WindowDriving, openFolder: @escaping (String) -> Bool,
                now: @escaping () -> Date, sleep: @escaping (TimeInterval) -> Void) {
        self.cli = cli
        self.driver = driver
        self.openFolder = openFolder
        self.now = now
        self.sleep = sleep
    }

    public func run() -> Open49Outcome {
        // 許可が無いと手前のウィンドウの位置が読めないので、Orca を呼ぶ前に終わる
        guard driver.isTrusted() else {
            return Open49Outcome(message: Open49.Stop.notTrusted, exitCode: 2)
        }
        let decision = Trigger.resolve(windows: cli.listWindows(),
                                       focusedFrame: driver.focusedOrcaWindowFrame(),
                                       screens: driver.screens(),
                                       workspaces: cli.listWorkspaces)
        switch decision {
        case .arrange(let key):
            return Open49(cli: cli, driver: driver, now: now, sleep: sleep).run(callerWorkspaceId: key)
        case .openFolder(let path, let name):
            return openFolder(path)
                ? Open49Outcome(message: "\(name) のフォルダを開きました", exitCode: 0)
                : Open49Outcome(message: "フォルダを開けませんでした", exitCode: 1)
        case .stop(let message):
            return Open49Outcome(message: message, exitCode: 2)
        }
    }
}
