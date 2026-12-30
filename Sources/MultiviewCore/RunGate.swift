/// 動くのは一度に1本。動いている間の呼び出しは、溜めずに断る。
@MainActor
public final class RunGate {
    private var isRunning = false

    public init() {}

    public func tryBegin() -> Bool {
        guard !isRunning else { return false }
        isRunning = true
        return true
    }

    public func end() {
        isRunning = false
    }
}
