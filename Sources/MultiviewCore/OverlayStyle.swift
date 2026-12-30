import CoreGraphics
import Foundation

/// マスの色。プロジェクト名から、いつも同じ番号を選ぶ。
public enum ProjectColor {
    public static let count = 12

    public static func index(for project: String) -> Int {
        // Swift の Hasher は起動のたびに値が変わるので使わない(FNV-1a)。
        // 同じ見た目の名前が同じ色になるよう、文字の表し方をそろえてから数える
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in project.precomposedStringWithCanonicalMapping.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
        }
        return Int(hash % UInt64(count))
    }
}

/// マスの文字の大きさ。
public enum OverlayText {
    /// プロジェクト名。ウィンドウの幅の9割に収まる大きさを 20〜72 に収める。
    /// - Parameter widthAt100: 100pt で書いたときの幅
    public static func projectFontSize(windowWidth: CGFloat, widthAt100: CGFloat) -> CGFloat {
        guard widthAt100 > 0 else { return 72 }
        return min(max(windowWidth * 0.9 / widthAt100 * 100, 20), 72)
    }

    /// 状態。ウィンドウの幅の 7% を 18〜48 に収める。
    public static func statusFontSize(windowWidth: CGFloat) -> CGFloat {
        min(max(windowWidth * 0.07, 18), 48)
    }
}
