import AppKit

public enum KeyEventKind {
    case keyDown, flagsChanged
}

/// キーのイベントを順に受けて、Shift を続けて押した回数を数える(純粋・テスト可能)。
/// ふつうは「Shift だけ」、`holding` を渡せば「そのキーを押したままの Shift」だけを数える。
public struct ShiftTapSequence {
    private static let shiftKeyCodes: Set<UInt16> = [56, 60]   // 左・右

    private let holding: NSEvent.ModifierFlags
    private var detector: DoubleTapDetector

    /// - Parameter holding: Shift を続けて押すあいだ、押したままにしておく修飾キー(無ければ Shift だけ)
    public init(threshold: TimeInterval = 0.35, requiredTaps: Int = 3, holding: NSEvent.ModifierFlags = []) {
        self.holding = holding
        detector = DoubleTapDetector(threshold: threshold, requiredTaps: requiredTaps)
    }

    /// 必要な回数に達した押下で true。そのとき動かす。
    public mutating func handle(kind: KeyEventKind, keyCode: UInt16,
                                modifiers: NSEvent.ModifierFlags, at time: Date) -> Bool {
        switch kind {
        case .keyDown:
            // 文字キーが挟まったら数え直す(Shift+文字入力で動かさない)
            detector.reset()
        case .flagsChanged:
            // Caps Lock は入っていても無視する(入れたままでも Shift 3回で動くように)
            let flags = modifiers.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
            if !Self.shiftKeyCodes.contains(keyCode) {
                detector.reset()
            } else if flags == holding.union(.shift) {
                return detector.registerTap(at: time)
            } else if flags != holding {
                // 決めた組み合わせと違う(ほかの修飾キーが混ざった・押したままのはずのキーを離した)
                detector.reset()
            }
            // flags == holding なら Shift を離しただけ。数は保つ
        }
        return false
    }
}
