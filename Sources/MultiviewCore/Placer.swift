import CoreGraphics
import Foundation

/// 1枚のウィンドウの枠を読み書きする口。本物は AX と CGWindowList で、テストでは偽物に差し替える。
/// 座標はどれも AX の向き（主画面の左上が原点、下向きが正）。
public protocol WindowGeometryIO {
    /// AX の読み値。設定した瞬間に目標の数字を返すので、着いたかどうかの確認には使えない
    func frame(_ handle: WindowHandle) -> CGRect?
    func setSize(_ handle: WindowHandle, _ size: CGSize)
    func setPosition(_ handle: WindowHandle, _ point: CGPoint)
    /// 画面に実際に描かれている Orca の枠（CGWindowList の layer 0 の bounds）。どのウィンドウかは分からない
    func drawnFrames() -> [CGRect]
}

/// 位置・大きさのそれぞれが `tolerance` 以内なら true
public func near(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 1) -> Bool {
    abs(a.origin.x - b.origin.x) <= tolerance
        && abs(a.origin.y - b.origin.y) <= tolerance
        && abs(a.width - b.width) <= tolerance
        && abs(a.height - b.height) <= tolerance
}

/// ウィンドウを目標の枠へ動かす手順（実測による）。
/// - Orca は大きさの変更を約 0.3 秒かけて動かし、その途中で位置を変えると大きさが止まる。
///   そこで「縮める → 描き終わるのを待つ → 動かす → 広げる」の順にする
///   （背の高いまま画面の下へ動かすと macOS がはみ出す分を縮めるのも、この順なら起きない）
/// - AX の読み値は設定した瞬間に目標の数字になるので、着いたかどうかは描かれた枠で確かめる
/// 1枚のウィンドウにしか触らないので、ウィンドウごとに別のスレッドから同時に呼んでよい。
public struct Placer {
    /// やり直しを含めた最大の回数
    static let attempts = 3
    /// 描かれた枠を読む間隔（秒）
    static let pollInterval: TimeInterval = 0.02
    /// 描かれた枠を読む最大の回数（0.02 秒 × 30 = 0.6 秒）
    static let polls = 30
    /// やり直しで一度小さくする量（pt、幅・高さとも）。±1pt の許容で目標と見分けられるよう、1pt より十分大きくする
    static let retryNudge: CGFloat = 4

    private let io: WindowGeometryIO
    private let sleep: (TimeInterval) -> Void

    public init(io: WindowGeometryIO, sleep: @escaping (TimeInterval) -> Void) {
        self.io = io
        self.sleep = sleep
    }

    /// 目標の枠へ動かし、描かれた枠が目標と ±1pt で一致したら true。
    /// 着かなければやり直し、3回目も着かなければ false。AX の枠が読めなければ何もせず false。
    public func place(_ handle: WindowHandle, to target: CGRect) -> Bool {
        guard let current = io.frame(handle) else { return false }
        firstAttempt(handle, from: current, to: target)
        if waitUntilDrawn(target) { return true }
        for _ in 1..<Self.attempts {
            retry(handle, to: target)
            if waitUntilDrawn(target) { return true }
        }
        return false
    }

    /// 1回目: 今と目標の小さいほうへ縮め（変わらなければ縮めるのも待つのも飛ばす）、
    /// 描き終わるのを待ってから、動かして目標の大きさにする
    private func firstAttempt(_ handle: WindowHandle, from current: CGRect, to target: CGRect) {
        let shrunk = CGSize(width: min(current.width, target.width),
                            height: min(current.height, target.height))
        if shrunk != current.size {
            io.setSize(handle, shrunk)
            // 縮み終わらなくても先へ進む（最後の確認で着かなければやり直す）
            _ = waitUntilDrawn(CGRect(origin: current.origin, size: shrunk))
        }
        io.setPosition(handle, target.origin)
        io.setSize(handle, target.size)
    }

    /// 2回目以降: AX はもう目標の数字を持っているので、同じ値を送り直しても何も起きないことがある。
    /// アニメーションの途中で止まった大きさを動かし直すため、一度 `retryNudge` だけ小さくしてから目標に戻す
    private func retry(_ handle: WindowHandle, to target: CGRect) {
        io.setPosition(handle, target.origin)
        let nudged = CGSize(width: target.width - Self.retryNudge, height: target.height - Self.retryNudge)
        io.setSize(handle, nudged)
        _ = waitUntilDrawn(CGRect(origin: target.origin, size: nudged))
        io.setSize(handle, target.size)
    }

    /// `frame` と ±1pt で一致する枠が描かれるまで待つ。出たら true
    private func waitUntilDrawn(_ frame: CGRect) -> Bool {
        for _ in 0..<Self.polls {
            sleep(Self.pollInterval)
            if io.drawnFrames().contains(where: { near($0, frame) }) { return true }
        }
        return false
    }
}

/// 全部を動かし終えたあとの、着いたかどうかの確かめ直し。
/// `Placer` の確認は「描かれた枠のどれかが目標と ±1pt で合う」だけで、どのウィンドウの枠かは分からない。
/// そのため、動く前のほかのウィンドウや、動かさないウィンドウ（メインウィンドウなど）の枠が目標と同じ位置にあると、
/// 自分がアニメーションの途中で止まっていても「着いた」と答え、やり直しも「位置が合わない」も出ない。
/// そこで、全部が動き終えたあとに描かれた枠を読み直し（そろうまで `waitArrived` が何度か読む）、目標ごとに枠を1つずつ取り合って確かめる。
public enum ArrivalCheck {
    /// `targets` のうち、描かれた枠（`drawn`）に ±1pt で合うものがあるものを返す。
    /// - 1つの描かれた枠は1つの目標にしか使わない（handle の番号の小さい順に取る）
    /// - `others`（動かさない Orca のウィンドウの枠）に合う描かれた枠は、先に1つずつ取り除いておく
    public static func arrived(targets: [WindowHandle: CGRect], drawn: [CGRect], others: [CGRect])
        -> Set<WindowHandle> {
        var pool = drawn
        for frame in others {
            if let index = pool.firstIndex(where: { near($0, frame) }) {
                pool.remove(at: index)
            }
        }
        var arrived: Set<WindowHandle> = []
        for (handle, target) in targets.sorted(by: { $0.key.id < $1.key.id }) {
            guard let index = pool.firstIndex(where: { near($0, target) }) else { continue }
            pool.remove(at: index)
            arrived.insert(handle)
        }
        return arrived
    }

    /// 描かれた枠を読み直しながら、`targets` が全部 `arrived` で確かめられるまで待つ。
    /// `Placer` はほかのウィンドウの枠で早めに（大きさのアニメーション 約 0.3 秒の途中で）着いたと答えることがあるので、
    /// 1回読んだだけだと、正しく並んでいくところを「位置が合わない」にしてしまう。
    /// 読むのは最大 `Placer.polls` 回・間に `Placer.pollInterval` ずつ待つ（`Placer` の1回の待ちと同じ長さ）。
    /// 全部そろった回で止め、待ちきったら最後に読んだ回で確かめられたものを返す。`targets` が空なら読まない。
    public static func waitArrived(targets: [WindowHandle: CGRect], others: [CGRect],
                                   read: () -> [CGRect], sleep: (TimeInterval) -> Void) -> Set<WindowHandle> {
        guard !targets.isEmpty else { return [] }
        var confirmed: Set<WindowHandle> = []
        for poll in 0..<Placer.polls {
            if poll > 0 { sleep(Placer.pollInterval) }
            confirmed = arrived(targets: targets, drawn: read(), others: others)
            if confirmed.count == targets.count { break }
        }
        return confirmed
    }
}
