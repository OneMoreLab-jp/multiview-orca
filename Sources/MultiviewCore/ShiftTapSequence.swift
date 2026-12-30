import AppKit

public enum KeyEventKind {
    case keyDown, flagsChanged
}

/// キーのイベントを順に受けて、「Shift だけ」を続けて押した回数を数える(純粋・テスト可能)。
public struct ShiftTapSequence {
    private static let shiftKeyCodes: Set<UInt16> = [56, 60]   // 左・右

    private var detector: DoubleTapDetector

    public init(threshold: TimeInterval = 0.35, requiredTaps: Int = 3) {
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
            } else if flags == .shift {
                return detector.registerTap(at: time)
            } else if !flags.isEmpty {
                // Shift とほかの修飾キーの組み合わせ
                detector.reset()
            }
            // flags が空 = Shift を離した。数は保つ
        }
        return false
    }
}
