import Foundation
@testable import MultiviewCore

/// テスト用の偽の実行器。本物の `orca` は絶対に起動しない。
/// 引数の並びごとに返す結果を登録し、呼ばれた引数とタイムアウトを順に記録する。
final class FakeOrcaRunner: OrcaCommandRunning, @unchecked Sendable {
    struct Call: Equatable {
        let arguments: [String]
        let timeout: TimeInterval
    }

    private let lock = NSLock()
    private var results: [[String]: OrcaCommandResult] = [:]
    private var recorded: [Call] = []
    private var holds: [[String]: DispatchSemaphore] = [:]
    private var hook: (@Sendable ([String]) -> Void)?

    /// 登録の無い引数で呼ばれたときの結果（失敗扱い）
    static let unregistered = OrcaCommandResult(exitCode: -1, stdout: Data(), timedOut: false)

    init() {}

    /// 呼ばれた順の記録
    var calls: [Call] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    /// 呼ばれた引数だけを順に並べたもの
    var calledArguments: [[String]] { calls.map(\.arguments) }

    func register(_ arguments: [String], exitCode: Int32 = 0, stdout: String = "", timedOut: Bool = false) {
        register(arguments, exitCode: exitCode, data: Data(stdout.utf8), timedOut: timedOut)
    }

    func register(_ arguments: [String], exitCode: Int32 = 0, data: Data, timedOut: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        results[arguments] = OrcaCommandResult(exitCode: exitCode, stdout: data, timedOut: timedOut)
    }

    /// 次にその引数で呼ばれたとき、返したセマフォが signal されるまで止める（1回だけ）。
    /// 止めている間も呼び出しは記録されるので、`calls` で「止まったこと」を待てる。
    /// テストが落ちても裏のスレッドが残り続けないよう、5 秒で諦めて返す。
    func hold(_ arguments: [String]) -> DispatchSemaphore {
        lock.lock(); defer { lock.unlock() }
        let gate = DispatchSemaphore(value: 0)
        holds[arguments] = gate
        return gate
    }

    /// 呼ばれるたびに（結果を返す前に）呼ぶ。止めている呼び出しでは、止まる前に呼ぶ。
    func onRun(_ body: @escaping @Sendable ([String]) -> Void) {
        lock.lock(); defer { lock.unlock() }
        hook = body
    }

    func run(_ arguments: [String], timeout: TimeInterval) -> OrcaCommandResult {
        lock.lock()
        recorded.append(Call(arguments: arguments, timeout: timeout))
        let result = results[arguments] ?? Self.unregistered
        let gate = holds.removeValue(forKey: arguments)
        let body = hook
        lock.unlock()
        // ロックの外で呼ぶ・待つ（止めている間も記録や登録ができるように）
        body?(arguments)
        _ = gate?.wait(timeout: .now() + 5)
        return result
    }
}
