import CoreGraphics

/// 1枚の画面の寸法。座標は AX と同じ向き(主画面の左上が原点、下向きが正)。
public struct ScreenInfo: Equatable, Sendable {
    /// 画面全体
    public let frame: CGRect
    /// メニューバーと Dock を除いた、ウインドウを置ける範囲
    public let visibleFrame: CGRect

    public init(frame: CGRect, visibleFrame: CGRect) {
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

/// AppKit の座標(主画面の左下が原点、上向きが正)を AX の座標へ直す。
public enum AXCoordinates {
    public static func fromAppKit(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.origin.x,
               y: primaryScreenHeight - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    /// `fromAppKit` の逆。上下の反転は、同じ式で元に戻る。
    public static func toAppKit(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        fromAppKit(rect, primaryScreenHeight: primaryScreenHeight)
    }
}

/// 49インチ級の超横長画面を選ぶ。
public enum ScreenPicker {
    /// 横縦比がこの値以上なら超横長とみなす。
    private static let minimumAspectRatio: CGFloat = 3.0

    /// 横縦比が 3.0 以上の画面のうち、一番幅が広いもの。無ければ nil。
    public static func pick49(_ screens: [ScreenInfo]) -> ScreenInfo? {
        screens
            .filter { $0.frame.height > 0 && $0.frame.width / $0.frame.height >= minimumAspectRatio }
            .max { $0.frame.width < $1.frame.width }
    }
}

/// 範囲を横に並べる枠の計算。8枚までは1段、9枚以上は上下2段。
public enum TileGeometry {
    public static let maxPerRow = 8
    public static let maxCount = 16

    /// `count` 枚ぶんの枠を、上段の左から、次に下段の左からの順で返す。
    /// 0 枚以下と `maxCount` 超は nil。端数は最後の1枚(横)・下段(縦)に寄せる。
    public static func frames(count: Int, in area: CGRect) -> [CGRect]? {
        guard count >= 1, count <= maxCount else { return nil }
        let originX = area.origin.x.rounded(.down)
        let originY = area.origin.y.rounded(.down)
        let width = area.width.rounded(.down)
        let height = area.height.rounded(.down)

        if count <= maxPerRow {
            return row(count: count, x: originX, y: originY, width: width, height: height)
        }
        let topHeight = (height / 2).rounded(.down)
        let topCount = (count + 1) / 2
        let bottomCount = count / 2
        return row(count: topCount, x: originX, y: originY, width: width, height: topHeight)
            + row(count: bottomCount, x: originX, y: originY + topHeight, width: width, height: height - topHeight)
    }

    /// 重み(列の数)に比例した幅で並べた枠。順序は `frames(count:in:)` と同じ。
    /// 空・`maxCount` 枚超・1 未満の重みは nil。`maxPerRow` を超える重みは `maxPerRow` として扱う。
    /// 重みがすべて 1、または合計が `maxCount` 超なら `frames(count:in:)` と同じ(等幅)。
    /// 合計 `maxPerRow` 以下は1段、それ以外は上下2段で、上下どちらの段も合計が `maxPerRow` 以下になる切れ目のうち、
    /// 上下の重みの合計の差が最小のもので切る(同点は上を多く)。そういう切れ目が無ければ等幅。
    /// 1段の重みの合計を `maxPerRow` までにするのは、重み 1 の幅を 4096 / 8 = 512 以上に保ち、
    /// Orca のウィンドウの最小幅 480 より狭い枠を作らないため(狭すぎる枠は Orca が 480 で止まり、隣と重なる)。
    public static func frames(weights: [Int], in area: CGRect) -> [CGRect]? {
        guard !weights.isEmpty, weights.count <= maxCount, weights.allSatisfy({ $0 >= 1 }) else { return nil }
        let weights = weights.map { min($0, maxPerRow) }
        let total = weights.reduce(0, +)
        if total == weights.count || total > maxCount {
            return frames(count: weights.count, in: area)
        }
        let originX = area.origin.x.rounded(.down)
        let originY = area.origin.y.rounded(.down)
        let width = area.width.rounded(.down)
        let height = area.height.rounded(.down)

        if total <= maxPerRow {
            return weightedRow(weights, x: originX, y: originY, width: width, height: height)
        }
        // 上段に k 枚(1...count-1)置く切れ目のうち、上下とも合計が maxPerRow 以下で、
        // 上下の重みの差が最小のもの。同点は k が大きい方
        var cut: Int?
        var best = Int.max
        var top = 0
        for k in 1..<weights.count {
            top += weights[k - 1]
            let bottom = total - top
            guard top <= maxPerRow, bottom <= maxPerRow else { continue }
            let difference = abs(top - bottom)
            if difference <= best {
                best = difference
                cut = k
            }
        }
        guard let cut else { return frames(count: weights.count, in: area) }
        let topHeight = (height / 2).rounded(.down)
        return weightedRow(Array(weights[..<cut]), x: originX, y: originY, width: width, height: topHeight)
            + weightedRow(Array(weights[cut...]), x: originX, y: originY + topHeight, width: width,
                          height: height - topHeight)
    }

    /// 1段ぶん。左端は `x + floor(width * それより前の重みの和 / 段の重みの和)`。
    /// 幅は次の左端までで、最後の1枚は右端までの残り。
    private static func weightedRow(_ weights: [Int], x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat)
        -> [CGRect] {
        let total = weights.reduce(0, +)
        var lefts: [CGFloat] = []
        var before = 0
        for weight in weights {
            lefts.append(x + (width * CGFloat(before) / CGFloat(total)).rounded(.down))
            before += weight
        }
        let right = x + width
        return weights.indices.map { index in
            let next = index == weights.count - 1 ? right : lefts[index + 1]
            return CGRect(x: lefts[index], y: y, width: next - lefts[index], height: height)
        }
    }

    /// 1段ぶん。幅は `floor(width / count)` で、余りは最後の1枚に足す。
    private static func row(count: Int, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> [CGRect] {
        let each = (width / CGFloat(count)).rounded(.down)
        return (0..<count).map { index in
            let left = x + each * CGFloat(index)
            let w = index == count - 1 ? width - each * CGFloat(count - 1) : each
            return CGRect(x: left, y: y, width: w, height: height)
        }
    }
}
