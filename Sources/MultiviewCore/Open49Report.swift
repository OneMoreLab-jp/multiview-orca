/// `Open49` の結果。`message` がユーザーに見せる1行、`exitCode` は成否の区別。
public struct Open49Report: Equatable, Sendable {
    /// 目標の枠に着いた枚数
    public var placed: Int
    /// 閉じたウィンドウの題名（`window list` の `title`）
    public var closedTitles: [String]
    /// 閉じるボタンを押したが閉じなかった枚数
    public var closeFailed: Int
    /// 呼んだワークスペースのウィンドウを見分けられなかった数
    public var unmatched: Int
    /// 目標の枠に着かなかった枚数
    public var misplaced: Int
    /// 全画面で並べなかった枚数
    public var fullScreen: Int
    /// 16枚の上限に当たった
    public var overCapacity: Bool
    /// 49インチにあるが、見分けられず動かさなかった枚数（メインウィンドウを含む。失敗には数えない）
    public var untouched: Int

    public init(placed: Int = 0, closedTitles: [String] = [], closeFailed: Int = 0, unmatched: Int = 0,
                misplaced: Int = 0, fullScreen: Int = 0, overCapacity: Bool = false, untouched: Int = 0) {
        self.placed = placed
        self.closedTitles = closedTitles
        self.closeFailed = closeFailed
        self.unmatched = unmatched
        self.misplaced = misplaced
        self.fullScreen = fullScreen
        self.overCapacity = overCapacity
        self.untouched = untouched
    }

    /// 例: `49インチに5枚並べました。閉じられなかった: 1枚。並べられなかった: 2枚（見分けられない 1・位置が合わない 1）。触らなかった: 1枚`
    public var message: String {
        var head = "49インチに\(placed)枚並べました"
        if !closedTitles.isEmpty {
            head += "（閉じた: \(closedTitles.joined(separator: "、"))）"
        }
        var sections = [head]
        if closeFailed > 0 {
            sections.append("閉じられなかった: \(closeFailed)枚")
        }
        let reasons = [("見分けられない", unmatched), ("位置が合わない", misplaced), ("全画面", fullScreen)]
            .filter { $0.1 > 0 }
        if !reasons.isEmpty {
            let total = reasons.map(\.1).reduce(0, +)
            let detail = reasons.map { "\($0.0) \($0.1)" }.joined(separator: "・")
            sections.append("並べられなかった: \(total)枚（\(detail)）")
        }
        if overCapacity {
            sections.append("49インチは16枚までです")
        }
        if untouched > 0 {
            sections.append("触らなかった: \(untouched)枚")
        }
        return sections.joined(separator: "。")
    }

    /// 全部そろえば 0、そろわなかったものがあれば 1（「触らなかった」は失敗に数えない）
    public var exitCode: Int32 {
        let failed = closeFailed > 0 || unmatched > 0 || misplaced > 0 || fullScreen > 0 || overCapacity
        return failed ? 1 : 0
    }
}

/// `Open49.run` の答え。何もせずに終わったとき（exit 2）もこの形で返す。
public struct Open49Outcome: Equatable, Sendable {
    public let message: String
    public let exitCode: Int32

    public init(message: String, exitCode: Int32) {
        self.message = message
        self.exitCode = exitCode
    }
}
