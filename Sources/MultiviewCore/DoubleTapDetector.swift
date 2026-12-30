import Foundation

/// 「同じキーを閾値内に続けて押す」系列の判定ロジック(純粋・テスト可能)。
/// requiredTaps で2回押し・3回押しを切り替える。
public struct DoubleTapDetector {
    public let threshold: TimeInterval
    public let requiredTaps: Int
    private var lastTap: Date?
    private var count = 0

    public init(threshold: TimeInterval = 0.35, requiredTaps: Int = 2) {
        self.threshold = threshold
        self.requiredTaps = max(2, requiredTaps)
    }

    /// 対象キーの単独押下を記録する。必要な回数に達したらtrue。
    public mutating func registerTap(at time: Date) -> Bool {
        if let last = lastTap, time.timeIntervalSince(last) <= threshold {
            count += 1
        } else {
            count = 1
        }
        lastTap = time
        if count >= requiredTaps {
            reset()
            return true
        }
        return false
    }

    /// 他のキー入力や他の修飾キーが挟まったら系列をリセットする。
    public mutating func reset() {
        lastTap = nil
        count = 0
    }
}
