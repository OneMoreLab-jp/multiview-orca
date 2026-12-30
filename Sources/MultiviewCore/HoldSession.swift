/// 「この回は、まだキーを押したままか」。マスの中身を読んでいる間にキーを離したら、
/// 読み終わっても出さないために使う。離したあとに押し直しても、前の回は離したまま。
@MainActor
public final class HoldSession {
    private var latest = 0
    private var held: Int?

    public init() {}

    /// 新しい回を始め、その回の印を返す。
    public func begin() -> Int {
        latest += 1
        held = latest
        return latest
    }

    /// キーを離した。
    public func release() {
        held = nil
    }

    public func isHeld(_ token: Int) -> Bool {
        token == held
    }
}
