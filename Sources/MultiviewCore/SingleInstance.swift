import AppKit

public struct RunningInstance: Equatable {
    public let processID: pid_t
    public let launchDate: Date?

    public init(processID: pid_t, launchDate: Date?) {
        self.processID = processID
        self.launchDate = launchDate
    }
}

/// 同一アプリの多重起動を防ぐ判定。
///
/// 多重起動すると、1回の Shift 3回に複数のプロセスが反応して、同じウィンドウを同時に動かす。
public enum SingleInstance {
    /// 自分より先に起動したインスタンスがあれば起動を中止すべき(true)。
    /// 同時起動でも双方が終了しないよう、起動時刻→PIDの順で勝者を一意に決める。
    ///
    /// 実行ファイルを直接起動するとLaunchServices経由でないため起動時刻が取れない。
    /// 双方が終了して誰も残らない事態を避けるため、不明な場合の扱いを明示する。
    public static func shouldTerminate(own: RunningInstance,
                                       others: [RunningInstance]) -> Bool {
        others.contains { other in
            switch (other.launchDate, own.launchDate) {
            case let (otherDate?, ownDate?):
                // 先に起動した方を残す。同時なら PID で一意に決める。
                if otherDate != ownDate { return otherDate < ownDate }
                return other.processID < own.processID
            case (_?, nil):
                // 自分だけ不明。判定するのは常に今起動した側なので譲る。
                return true
            case (nil, _?):
                // 相手だけ不明。既に一覧にいる=先に動いている側なので譲る。
                return true
            case (nil, nil):
                // どちらも不明。PIDで一意に決め、片方だけが終了するようにする。
                return other.processID < own.processID
            }
        }
    }

    /// 実行中の同一バンドルIDのプロセスから、自分が起動を中止すべきか判定する。
    /// バンドルIDを取得できない実行形態(.app以外)では判定できないためfalse。
    public static func shouldTerminateForRunningApplications() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let current = ProcessInfo.processInfo.processIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        let own = running.first { $0.processIdentifier == current }
        return shouldTerminate(
            own: RunningInstance(processID: current, launchDate: own?.launchDate),
            others: running
                .filter { $0.processIdentifier != current }
                .map { RunningInstance(processID: $0.processIdentifier,
                                       launchDate: $0.launchDate) })
    }
}
