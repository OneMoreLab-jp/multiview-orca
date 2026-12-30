import Foundation

/// Orca の CLI を1回実行した結果。
public struct OrcaCommandResult: Equatable, Sendable {
    public let exitCode: Int32
    public let stdout: Data
    public let timedOut: Bool

    public init(exitCode: Int32, stdout: Data, timedOut: Bool) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.timedOut = timedOut
    }
}

/// Orca の CLI を実行するもの。テストでは偽物に差し替える。
public protocol OrcaCommandRunning: Sendable {
    /// 終わる（またはタイムアウトする）まで待つ。メインスレッドから呼ばない。
    func run(_ arguments: [String], timeout: TimeInterval) -> OrcaCommandResult
}

/// `Process` で本物の Orca の CLI を起動する実行器。
/// - stdout はパイプを読み切る（パイプが詰まって待ち続けないよう、別スレッドで読む）
/// - stderr と stdin は捨てる（読まなくても詰まらない）
/// - タイムアウトしたら terminate（効かなければ kill）して `timedOut: true` を返す
/// - stdout は 16 MiB まで残し、超えた分は読んで捨てる
/// - kill しても終わらないときは exitCode -1・`timedOut: true` を返す
/// - 実行ファイルが無い・起動できないときは exitCode -1（落とさない）
public struct ProcessOrcaRunner: OrcaCommandRunning {
    private let executablePath: String

    public init() { self.init(executablePath: OrcaCLI.executablePath) }

    /// テスト用に実行ファイルを差し替えられる（本物の orca をテストから起動しないため）
    init(executablePath: String) { self.executablePath = executablePath }

    public func run(_ arguments: [String], timeout: TimeInterval) -> OrcaCommandResult {
        let failure = OrcaCommandResult(exitCode: -1, stdout: Data(), timedOut: false)
        guard FileManager.default.isExecutableFile(atPath: executablePath) else { return failure }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch { return failure }

        // stdout は別スレッドで EOF まで読む。プロセスが終わるのを待つ間にパイプが詰まらないようにする
        let output = LockedData()
        let readFinished = DispatchSemaphore(value: 0)
        let reader = pipe.fileHandleForReading
        DispatchQueue.global().async {
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                output.append(chunk)
            }
            readFinished.signal()
        }

        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
        }
        // `orca open` は Orca 本体を起動し、本体が stdout のパイプを持ち続けることがある。
        // EOF を待ち続けず、終了後は短い猶予だけ待って、そこまで読めた分を返す。
        _ = readFinished.wait(timeout: .now() + 1)
        return Self.result(isRunning: process.isRunning, terminationStatus: process.terminationStatus,
                           stdout: output.snapshot(), timedOut: timedOut)
    }

    /// 動いている間に `terminationStatus` を読むと例外で落ちるので、終わっているときだけ読む。
    static func result(isRunning: Bool, terminationStatus: @autoclosure () -> Int32,
                       stdout: Data, timedOut: Bool) -> OrcaCommandResult {
        if isRunning { return OrcaCommandResult(exitCode: -1, stdout: stdout, timedOut: true) }
        return OrcaCommandResult(exitCode: terminationStatus(), stdout: stdout, timedOut: timedOut)
    }
}

/// 読み取りスレッドと呼び出し側で共有する出力バッファ
final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Int
    private var data = Data()

    init(limit: Int = 16 * 1024 * 1024) { self.limit = limit }

    /// 合計が上限を超える分は捨てる。
    func append(_ chunk: Data) {
        lock.lock(); defer { lock.unlock() }
        data.append(chunk.prefix(limit - data.count))
    }

    func snapshot() -> Data {
        lock.lock(); defer { lock.unlock() }
        return data
    }
}

/// Orca の CLI（`orca`）を呼ぶ層。どの呼び出しも終わるまで待つので、メインスレッドから呼ばない。
public struct OrcaCLI: Sendable {
    public static let executablePath = "/Applications/Orca.app/Contents/Resources/bin/orca"

    private let runner: OrcaCommandRunning

    public init(runner: OrcaCommandRunning = ProcessOrcaRunner()) {
        self.runner = runner
    }

    /// ワークスペースの一覧。失敗・タイムアウト・読めない出力は nil
    /// （nil のときは「見つからない」判定や ID の書き換えに使ってはいけない）。
    public func listWorkspaces() -> OrcaWorkspaceList? {
        let r = runner.run(["worktree", "ps", "--limit", "1000", "--json"], timeout: 3)
        guard !r.timedOut, r.exitCode == 0 else { return nil }
        return try? OrcaWorkspaceList.decode(r.stdout)
    }
}
