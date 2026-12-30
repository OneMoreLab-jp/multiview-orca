import Foundation
import MultiviewCore

/// テスト用の偽の実行器。本物の `orca` は絶対に起動しない。
/// 引数の並びごとに返す結果を登録し、呼ばれた引数とタイムアウトを順に記録する。
final class FakeRunner: OrcaCommandRunning, @unchecked Sendable {
    struct Call: Equatable {
        let arguments: [String]
        let timeout: TimeInterval
    }

    private let lock = NSLock()
    private var results: [[String]: OrcaCommandResult] = [:]
    private var recorded: [Call] = []

    /// 登録の無い引数で呼ばれたときの結果（失敗扱い）
    static let unregistered = OrcaCommandResult(exitCode: -1, stdout: Data(), timedOut: false)

    init() {}

    /// 呼ばれた順の記録
    var calls: [Call] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    func register(_ arguments: [String], exitCode: Int32 = 0, stdout: String = "", timedOut: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        results[arguments] = OrcaCommandResult(exitCode: exitCode, stdout: Data(stdout.utf8), timedOut: timedOut)
    }

    func run(_ arguments: [String], timeout: TimeInterval) -> OrcaCommandResult {
        lock.lock(); defer { lock.unlock() }
        recorded.append(Call(arguments: arguments, timeout: timeout))
        return results[arguments] ?? Self.unregistered
    }
}
