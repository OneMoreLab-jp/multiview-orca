import CoreGraphics
import Foundation

/// 「右端に足して並べ直す」手順。呼んだワークスペースを別ウィンドウにして49インチの右端に足し、
/// 49インチにある Orca のウィンドウを列の数に比例した幅で並べ直す。24時間以上使っていないものは閉じる。
/// CLI と AX を待つので、メインスレッドから呼ばない。
public struct Open49 {
    /// 何もせずに終わるときの文言（どれも exit 2）
    enum Stop {
        static let notInWorkspace = "Orca のワークスペースの中で呼んでください"
        static let notTrusted = "アクセシビリティの許可がありません（メニューバーの Multiview →『アクセシビリティ』から許可してください）"
        static let no49 = "49インチの画面が見つかりません"
        static let orcaSilent = "Orca が応答しません"
    }

    /// 閉じた・開いたを確かめに読む間隔（秒）
    static let pollInterval: TimeInterval = 0.2
    /// 閉じたあと `window list` を読む最大の回数（0.2 秒 × 15 = 3 秒）
    static let closePolls = 15
    /// 閉じたあと待つ時間の上限（秒）。`window list` は1回で最大 3 秒かかるので、回数だけでは止まらない
    static let closeWaitLimit: TimeInterval = 3
    /// 開いたあと AX のウィンドウを読む最大の回数（0.2 秒 × 25 = 5 秒）
    static let openPolls = 25

    private let cli: Open49CLI
    private let driver: WindowDriving
    private let now: () -> Date
    private let sleep: (TimeInterval) -> Void

    public init(cli: Open49CLI, driver: WindowDriving, now: @escaping () -> Date,
                sleep: @escaping (TimeInterval) -> Void) {
        self.cli = cli
        self.driver = driver
        self.now = now
        self.sleep = sleep
    }

    /// - Parameter callerWorkspaceId: 呼んだワークスペース（`worktreeId` と同じ形）
    public func run(callerWorkspaceId: String?) -> Open49Outcome {
        // 1. 前提。どれかが欠けたら、ほかに何も呼ばずに終わる
        guard let callerId = callerWorkspaceId, !callerId.isEmpty else { return Self.stop(Stop.notInWorkspace) }
        guard driver.isTrusted() else { return Self.stop(Stop.notTrusted) }
        guard let screen = ScreenPicker.pick49(driver.screens()) else { return Self.stop(Stop.no49) }
        guard let orcaList = cli.listWindows(), let axList = driver.orcaWindows() else {
            return Self.stop(Stop.orcaSilent)
        }
        let area = screen.visibleFrame
        var report = Open49Report()
        var axInfo = Dictionary(axList.map { ($0.handle, $0) }, uniquingKeysWith: { first, _ in first })

        // 2. 照らし合わせ
        let matched = Self.match(orcaList, axList)
        let matchedHandles = Set(matched.map(\.handle))

        // 3. 49インチにあるが見分けられないもの（メインウィンドウを含む）は触らない
        let untouched = axList.filter {
            !matchedHandles.contains($0.handle) && Self.centerIsInside($0.frame, area)
        }
        report.untouched = untouched.count

        // 4. 並びを決め、24時間以上使っていないものを閉じる
        var lineup = Lineup.members(matched, area: area)
        let closing = closeIdleWindows(in: lineup, callerId: callerId)
        report.closedTitles = closing.closed.map(\.title)
        report.closeFailed = closing.failed
        let closedHandles = Set(closing.closed.map(\.handle))
        lineup.removeAll { closedHandles.contains($0.handle) }

        // 5. 呼んだワークスペースのウィンドウを末尾に置く
        var callerKey: String?
        if let mine = matched.first(where: { $0.workspaceKeys.contains(callerId) }) {
            callerKey = mine.windowKey
            lineup.removeAll { $0.handle == mine.handle }
            if lineup.count >= TileGeometry.maxCount {
                report.overCapacity = true
            } else {
                lineup.append(mine)
            }
        } else if let mine = orcaList.first(where: { Self.isWorkspace($0) && $0.workspaceKeys.contains(callerId) }) {
            // 別ウィンドウはあるが、どの AX ウィンドウか分からない。開き直すと位置が失われるので開かない
            callerKey = mine.windowKey
            report.unmatched += 1
            // 49インチにあれば「触らなかった」にも数えているので、そちらから1枚引く（同じ1枚を2回数えない）
            if !mine.title.isEmpty,
               untouched.contains(where: { AXTitle.candidates($0.title).contains(mine.title) }) {
                report.untouched -= 1
            }
        } else if lineup.count >= TileGeometry.maxCount {
            // 開いても並べられないので開かない
            report.overCapacity = true
        } else {
            // 閉じるのを待つ間に増えたウィンドウを新しいウィンドウと取り違えないよう、開く直前に読み直す
            let beforeOpen = driver.orcaWindows() ?? axList
            if let key = cli.openNewWindow(worktreeId: callerId) {
                callerKey = key
                if let opened = findOpenedWindow(windowKey: key, callerId: callerId, before: beforeOpen),
                   !lineup.contains(where: { $0.handle == opened.window.handle }) {
                    lineup.append(opened.window)
                    axInfo[opened.info.handle] = opened.info
                } else {
                    report.unmatched += 1
                }
            } else {
                report.unmatched += 1
            }
        }
        if lineup.count > TileGeometry.maxCount {
            // 残りだけで上限を超えている。並べ直さない
            report.overCapacity = true
            lineup = []
        }

        // 6. 並べる。全画面は外し、最小化は戻す
        var toPlace: [MatchedWindow] = []
        for window in lineup {
            let info = axInfo[window.handle]
            if info?.isFullScreen == true {
                report.fullScreen += 1
                continue
            }
            if info?.isMinimized == true {
                driver.unminimize(window.handle)
            }
            toPlace.append(window)
        }
        let columns = toPlace.isEmpty ? nil : cli.columnCounts()
        let weights = toPlace.map { Self.weight(workspaceKeys: $0.workspaceKeys, columns: columns) }
        if let frames = TileGeometry.frames(weights: weights, in: area) {
            let targets = Dictionary(zip(toPlace.map(\.handle), frames), uniquingKeysWith: { first, _ in first })
            let arrived = driver.place(targets)
            report.placed = toPlace.filter { arrived.contains($0.handle) }.count
            report.misplaced = toPlace.count - report.placed
        }

        // 7. 閉じたあとはメインウィンドウが前に出るので、呼んだワークスペースを前に出す（失敗しても結果は変えない）
        if let callerKey {
            _ = cli.focus(windowKey: callerKey)
        }
        return Open49Outcome(message: report.message, exitCode: report.exitCode)
    }

    // MARK: 照らし合わせ

    /// `window list` の workspace ウィンドウと AX ウィンドウを題名で結び付ける。
    /// 題名が一致する AX ウィンドウがちょうど1枚で、その AX ウィンドウに一致する `window list` の1件も
    /// 1枚だけのときだけ結び付ける。空の題名・空の候補は使わない。
    static func match(_ orcaWindows: [OrcaWindow], _ axWindows: [AXWindowInfo]) -> [MatchedWindow] {
        let titled = orcaWindows.filter { !$0.title.isEmpty }
        let candidates = axWindows.map { Set(AXTitle.candidates($0.title).filter { !$0.isEmpty }) }
        return titled.filter(isWorkspace).compactMap { window in
            let hits = axWindows.indices.filter { candidates[$0].contains(window.title) }
            guard hits.count == 1, let index = hits.first else { return nil }
            let claimants = titled.filter { candidates[index].contains($0.title) }
            guard claimants.count == 1 else { return nil }
            let ax = axWindows[index]
            return MatchedWindow(windowKey: window.windowKey, title: window.title,
                                 workspaceKeys: window.workspaceKeys, handle: ax.handle, frame: ax.frame)
        }
    }

    /// 浮いているターミナル（フローティングパネル）の claim。全ウィンドウではなく、浮いているターミナルを出した
    /// ウィンドウの claim にだけ混ざる（2026-12-30 の実測では、出していない 7 枚のどれにも無かった）。
    /// 列の数の表にも1列の木として載るので、ウィンドウ自身の列とは別物として重みの検索から外す。
    static let floatingTerminalKey = "global-floating-terminal"

    /// 並べるときの幅の重み。ウィンドウの workspaceKey（浮いているターミナルを除く）のうち列の数の表にあるものがちょうど1つならその列の数、
    /// 0 個・2 個以上・表が読めなかったときは 1。
    static func weight(workspaceKeys: [String], columns: [String: Int]?) -> Int {
        guard let columns else { return 1 }
        let known = workspaceKeys.filter { $0 != floatingTerminalKey }.compactMap { columns[$0] }
        guard known.count == 1, let count = known.first else { return 1 }
        return min(max(count, 1), ColumnCount.maxColumns)
    }

    private static func isWorkspace(_ window: OrcaWindow) -> Bool {
        window.kind == "workspace"
    }

    /// `Lineup.members` と同じ「中心が範囲の中」
    private static func centerIsInside(_ frame: CGRect, _ area: CGRect) -> Bool {
        area.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    // MARK: 閉じる

    /// 閉じてよいものの閉じるボタンを押し、`window list` から消えるのを待つ（最大 `closePolls` 回・`closeWaitLimit` 秒）。
    /// 消えたものを並びの順で返す。押せなかった・消えなかったものは `failed` に数える。
    private func closeIdleWindows(in lineup: [MatchedWindow], callerId: String)
        -> (closed: [MatchedWindow], failed: Int) {
        guard !lineup.isEmpty else { return ([], 0) }
        let workspaces = cli.listWorkspaces()
        let now = self.now()
        let targets = lineup.filter { Lineup.shouldClose($0, callerId: callerId, workspaces: workspaces, now: now) }
        let pressed = targets.filter { driver.pressClose($0.handle) }
        guard !pressed.isEmpty else { return ([], targets.count) }

        var gone: Set<String> = []
        let deadline = self.now().addingTimeInterval(Self.closeWaitLimit)
        for _ in 0..<Self.closePolls {
            self.sleep(Self.pollInterval)
            // 読めなかった回は「まだ消えていない」とみなす
            if let list = cli.listWindows() {
                let present = Set(list.map(\.windowKey))
                gone.formUnion(pressed.map(\.windowKey).filter { !present.contains($0) })
                if gone.count == pressed.count { break }
            }
            if self.now() >= deadline { break }
        }
        let closed = pressed.filter { gone.contains($0.windowKey) }
        return (closed, targets.count - closed.count)
    }

    // MARK: 開いたウィンドウを探す

    /// 開く直前（`before`）に無かった AX ウィンドウがちょうど1枚現れたら、それを開いたウィンドウとする。
    /// 現れない・2枚以上現れたときは、`window list` との照らし合わせで `windowKey` のものを探す。
    private func findOpenedWindow(windowKey: String, callerId: String, before: [AXWindowInfo])
        -> (window: MatchedWindow, info: AXWindowInfo)? {
        let known = Set(before.map(\.handle))
        var latest = before
        for _ in 0..<Self.openPolls {
            self.sleep(Self.pollInterval)
            guard let current = driver.orcaWindows() else { continue }
            latest = current
            let added = current.filter { !known.contains($0.handle) }
            if added.count == 1, let info = added.first {
                let title = AXTitle.candidates(info.title).last ?? info.title
                let window = MatchedWindow(windowKey: windowKey, title: title, workspaceKeys: [callerId],
                                           handle: info.handle, frame: info.frame)
                return (window, info)
            }
            if added.count > 1 { break }
        }
        guard let list = cli.listWindows(),
              let window = Self.match(list, latest).first(where: { $0.windowKey == windowKey }),
              let info = latest.first(where: { $0.handle == window.handle })
        else { return nil }
        return (window, info)
    }

    private static func stop(_ message: String) -> Open49Outcome {
        Open49Outcome(message: message, exitCode: 2)
    }
}
