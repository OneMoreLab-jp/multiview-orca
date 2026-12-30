import CoreGraphics
import XCTest
@testable import MultiviewCore

/// テスト用の偽の読み書き口。本物の AX・CG には触らない。
/// AX の読み値は設定した瞬間に変わる（本物と同じ）。画面に描かれた枠は `drawn` で決める。
private final class FakeGeometryIO: WindowGeometryIO {
    enum Call: Equatable {
        case setSize(CGSize)
        case setPosition(CGPoint)
    }

    var axFrame: CGRect
    /// `drawnFrames()` が返すもの。既定は AX の読み値そのまま（すぐ描き終わる）
    var drawn: (FakeGeometryIO) -> [CGRect] = { [$0.axFrame] }
    private(set) var calls: [Call] = []
    /// `drawnFrames()` が呼ばれた回数
    private(set) var drawnCalls = 0
    /// 最初の `setPosition` が呼ばれた時点での `drawnCalls`
    private(set) var drawnCallsAtFirstPosition: Int?

    init(axFrame: CGRect) {
        self.axFrame = axFrame
    }

    var positionCalls: Int {
        calls.filter { if case .setPosition = $0 { return true } else { return false } }.count
    }

    func frame(_ handle: WindowHandle) -> CGRect? { axFrame }

    func setSize(_ handle: WindowHandle, _ size: CGSize) {
        calls.append(.setSize(size))
        axFrame.size = size
    }

    func setPosition(_ handle: WindowHandle, _ point: CGPoint) {
        if drawnCallsAtFirstPosition == nil { drawnCallsAtFirstPosition = drawnCalls }
        calls.append(.setPosition(point))
        axFrame.origin = point
    }

    func drawnFrames() -> [CGRect] {
        drawnCalls += 1
        return drawn(self)
    }
}

/// 本物の Orca に近い偽物。AX の読み値は設定した瞬間に変わるが、描かれた枠は
/// 「前回求めた大きさと違う大きさ」を求めたときだけ変わる（同じ値の送り直しは無視される）。
/// `freezeNextAt` を決めておくと、次の大きさの変更はその大きさで止まって描かれる（アニメーション途中で止まった状態）。
private final class FreezingGeometryIO: WindowGeometryIO {
    private(set) var calls: [FakeGeometryIO.Call] = []
    private var axFrame: CGRect
    private var drawnFrame: CGRect
    private var lastRequestedSize: CGSize
    var freezeNextAt: CGSize?

    init(frame: CGRect) {
        axFrame = frame
        drawnFrame = frame
        lastRequestedSize = frame.size
    }

    func frame(_ handle: WindowHandle) -> CGRect? { axFrame }

    func setSize(_ handle: WindowHandle, _ size: CGSize) {
        calls.append(.setSize(size))
        axFrame.size = size
        guard size != lastRequestedSize else { return }
        lastRequestedSize = size
        drawnFrame.size = freezeNextAt ?? size
        freezeNextAt = nil
    }

    func setPosition(_ handle: WindowHandle, _ point: CGPoint) {
        calls.append(.setPosition(point))
        axFrame.origin = point
        drawnFrame.origin = point
    }

    func drawnFrames() -> [CGRect] { [drawnFrame] }
}

final class PlacerTests: XCTestCase {
    private let handle = WindowHandle(id: 1)
    private var sleeps: [TimeInterval] = []

    private func placer(_ io: WindowGeometryIO) -> Placer {
        Placer(io: io, sleep: { [unowned self] in self.sleeps.append($0) })
    }

    func test_狭めるときは縮めてから動かして目標の大きさにする() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 753, height: 1122))
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.calls, [
            .setSize(CGSize(width: 512, height: 1122)),
            .setPosition(CGPoint(x: 512, y: -1122)),
            .setSize(CGSize(width: 512, height: 1122)),
        ])
        XCTAssertFalse(sleeps.isEmpty)
        XCTAssertTrue(sleeps.allSatisfy { $0 == 0.02 })
    }

    func test_広げるだけのときは縮める手順を飛ばす() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 512, height: 561))
        let target = CGRect(x: 819, y: -1122, width: 819, height: 1122)

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.calls, [
            .setPosition(CGPoint(x: 819, y: -1122)),
            .setSize(CGSize(width: 819, height: 1122)),
        ])
    }

    func test_片方だけ縮むときは小さいほうの組み合わせにする() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 512, height: 1122))
        let target = CGRect(x: 0, y: -561, width: 819, height: 561)

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.calls.first, .setSize(CGSize(width: 512, height: 561)))
    }

    func test_描かれた枠が1ptずれなら着いたとみなす() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 753, height: 1122))
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        io.drawn = { _ in [target.offsetBy(dx: 1, dy: -1)] }

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.positionCalls, 1)
    }

    func test_描かれた枠が2ptずれなら3回やり直して着かない() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 753, height: 1122))
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        io.drawn = { _ in [target.offsetBy(dx: 2, dy: 0)] }

        XCTAssertFalse(placer(io).place(handle, to: target))
        XCTAssertEqual(io.positionCalls, 3)
        let retry: [FakeGeometryIO.Call] = [
            .setPosition(CGPoint(x: 512, y: -1122)),
            .setSize(CGSize(width: 508, height: 1118)),
            .setSize(CGSize(width: 512, height: 1122)),
        ]
        XCTAssertEqual(io.calls, [
            .setSize(CGSize(width: 512, height: 1122)),
            .setPosition(CGPoint(x: 512, y: -1122)),
            .setSize(CGSize(width: 512, height: 1122)),
        ] + retry + retry)
    }

    func test_1回目は着かず2回目で着く() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 753, height: 1122))
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        io.drawn = { $0.positionCalls >= 2 ? [$0.axFrame] : [] }

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.positionCalls, 2)
        XCTAssertEqual(io.calls, [
            .setSize(CGSize(width: 512, height: 1122)),
            .setPosition(CGPoint(x: 512, y: -1122)),
            .setSize(CGSize(width: 512, height: 1122)),
            .setPosition(CGPoint(x: 512, y: -1122)),
            .setSize(CGSize(width: 508, height: 1118)),
            .setSize(CGSize(width: 512, height: 1122)),
        ])
    }

    func test_途中で止まった大きさは一度小さくしてから戻すと動き直す() {
        let io = FreezingGeometryIO(frame: CGRect(x: 0, y: -1122, width: 512, height: 561))
        let target = CGRect(x: 819, y: -1122, width: 819, height: 1122)
        // 1回目の広げる途中で止まる
        io.freezeNextAt = CGSize(width: 700, height: 1000)

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.calls, [
            .setPosition(CGPoint(x: 819, y: -1122)),
            .setSize(CGSize(width: 819, height: 1122)),
            .setPosition(CGPoint(x: 819, y: -1122)),
            .setSize(CGSize(width: 815, height: 1118)),
            .setSize(CGSize(width: 819, height: 1122)),
        ])
    }

    func test_小さくした大きさのまま止まった枠は着いたとみなさない() {
        let io = FakeGeometryIO(axFrame: CGRect(x: 0, y: -1122, width: 753, height: 1122))
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        // やり直しで小さくしたところで止まり、目標の大きさに戻らない
        let stuck = CGRect(origin: target.origin,
                           size: CGSize(width: 512 - Placer.retryNudge, height: 1122 - Placer.retryNudge))
        io.drawn = { $0.positionCalls >= 2 ? [stuck] : [] }

        XCTAssertFalse(near(stuck, target))
        XCTAssertFalse(placer(io).place(handle, to: target))
        XCTAssertEqual(io.positionCalls, 3)
    }

    func test_縮み終わって描かれるまで動かさない() {
        let start = CGRect(x: 0, y: -1122, width: 753, height: 1122)
        let shrunk = CGRect(x: 0, y: -1122, width: 512, height: 1122)
        let io = FakeGeometryIO(axFrame: start)
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        // 縮めたあと 5 回は古い枠のまま。6 回目に「今の位置・縮めた大きさ」が描かれる
        io.drawn = { $0.drawnCalls <= 5 ? [start] : [$0.axFrame] }

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.drawnCallsAtFirstPosition, 6)
        XCTAssertEqual(io.calls.first, .setSize(shrunk.size))
    }

    func test_縮めたあとの待ちは今の位置の枠だけを見る() {
        let start = CGRect(x: 0, y: -1122, width: 753, height: 1122)
        let io = FakeGeometryIO(axFrame: start)
        let target = CGRect(x: 512, y: -1122, width: 512, height: 1122)
        // 縮めた大きさだが位置が違う枠（目標の位置）しか描かれない → 縮めたあとの待ちは 30 回とも外れる
        io.drawn = { _ in [target] }

        XCTAssertTrue(placer(io).place(handle, to: target))
        XCTAssertEqual(io.drawnCallsAtFirstPosition, 30)
    }

    func test_AXの枠が読めなければ何もせず着かない() {
        final class Unreadable: WindowGeometryIO {
            var setCalls = 0
            func frame(_ handle: WindowHandle) -> CGRect? { nil }
            func setSize(_ handle: WindowHandle, _ size: CGSize) { setCalls += 1 }
            func setPosition(_ handle: WindowHandle, _ point: CGPoint) { setCalls += 1 }
            func drawnFrames() -> [CGRect] { [] }
        }
        let io = Unreadable()
        let placer = Placer(io: io, sleep: { _ in })

        XCTAssertFalse(placer.place(handle, to: CGRect(x: 0, y: 0, width: 512, height: 1122)))
        XCTAssertEqual(io.setCalls, 0)
    }

    func test_nearは各辺1ptまでを同じとみなす() {
        let a = CGRect(x: 10, y: 20, width: 300, height: 400)
        XCTAssertTrue(near(a, CGRect(x: 11, y: 19, width: 301, height: 399)))
        XCTAssertFalse(near(a, CGRect(x: 12, y: 20, width: 300, height: 400)))
        XCTAssertFalse(near(a, CGRect(x: 10, y: 20, width: 300, height: 402)))
        XCTAssertTrue(near(a, CGRect(x: 12, y: 20, width: 300, height: 400), tolerance: 2))
    }
}

/// 全部を動かし終えたあとの確かめ直し
final class ArrivalCheckTests: XCTestCase {
    private func h(_ id: Int) -> WindowHandle { WindowHandle(id: id) }

    /// 49インチ（4096×1122、y = -1122）を3等分した枠
    private let slots = [CGRect(x: 0, y: -1122, width: 1365, height: 1122),
                         CGRect(x: 1365, y: -1122, width: 1365, height: 1122),
                         CGRect(x: 2730, y: -1122, width: 1366, height: 1122)]

    func test_動かさないウィンドウの枠が目標と同じで自分が途中なら着いていない() {
        let target = slots[2]
        let midway = CGRect(x: 2730, y: -1122, width: 900, height: 800)

        let arrived = ArrivalCheck.arrived(targets: [h(1): target], drawn: [target, midway], others: [target])

        XCTAssertEqual(arrived, [])
    }

    func test_動かさないウィンドウと同じ枠に自分も着いていれば着いた() {
        let target = slots[2]

        let arrived = ArrivalCheck.arrived(targets: [h(1): target], drawn: [target, target], others: [target])

        XCTAssertEqual(arrived, [h(1)])
    }

    func test_動く前のほかのウィンドウの枠で通ったものも動き終えたあとの枠で確かめ直す() {
        // 元は [X, A, B]。X を閉じて C を足すと、C の目標（3枠目）には動く前の B が居た。
        // 動き終えたあとは A・B が着き、C は途中の大きさで止まっている
        let midway = CGRect(x: 2730, y: -1122, width: 700, height: 1000)
        let targets = [h(1): slots[0], h(2): slots[1], h(3): slots[2]]

        let arrived = ArrivalCheck.arrived(targets: targets, drawn: [slots[0], slots[1], midway], others: [])

        XCTAssertEqual(arrived, [h(1), h(2)])
    }

    func test_1つの描かれた枠は1つの目標にしか使わない() {
        let target = slots[0]
        let targets = [h(2): target.offsetBy(dx: 1, dy: 0), h(1): target]

        let arrived = ArrivalCheck.arrived(targets: targets, drawn: [target], others: [])

        XCTAssertEqual(arrived, [h(1)])
    }

    func test_描かれた枠が1ptずれでも全部着いていれば全部() {
        let targets = [h(1): slots[0], h(2): slots[1], h(3): slots[2]]
        let drawn = [slots[2].offsetBy(dx: 1, dy: -1), slots[0], slots[1].insetBy(dx: 0.5, dy: 0)]

        let arrived = ArrivalCheck.arrived(targets: targets, drawn: drawn, others: [slots[0].offsetBy(dx: 0, dy: 1200)])

        XCTAssertEqual(arrived, [h(1), h(2), h(3)])
    }

    // MARK: 読み直しを待つ

    /// `read` が返す枠を順に並べ、最後の1つは何度でも返す偽物。読んだ回数と待った秒を記録する
    private final class Reads {
        var answers: [[CGRect]]
        private(set) var count = 0
        private(set) var sleeps: [TimeInterval] = []
        init(_ answers: [[CGRect]]) { self.answers = answers }
        func read() -> [CGRect] {
            count += 1
            return answers.count > 1 ? answers.removeFirst() : answers[0]
        }
        func sleep(_ seconds: TimeInterval) { sleeps.append(seconds) }
    }

    private func wait(_ targets: [WindowHandle: CGRect], others: [CGRect], _ reads: Reads) -> Set<WindowHandle> {
        ArrivalCheck.waitArrived(targets: targets, others: others, read: reads.read, sleep: reads.sleep)
    }

    func test_1回目はアニメーションの途中で2回目に着けば全部着いて2回で止まる() {
        // メインウィンドウが49インチいっぱいにあり、広げる目標がその枠と同じ。1回目の読みでは自分はまだ広がる途中
        let whole = CGRect(x: 0, y: -1122, width: 4096, height: 1122)
        let growing = CGRect(x: 0, y: -1122, width: 2600, height: 900)
        let reads = Reads([[whole, growing], [whole, whole]])

        let arrived = wait([h(1): whole], others: [whole], reads)

        XCTAssertEqual(arrived, [h(1)])
        XCTAssertEqual(reads.count, 2)
        XCTAssertEqual(reads.sleeps, [Placer.pollInterval])
    }

    func test_着かないウィンドウは待ちきったあと外し読んだ回数は上限() {
        let midway = CGRect(x: 2730, y: -1122, width: 700, height: 1000)
        let reads = Reads([[slots[0], slots[1], midway]])

        let arrived = wait([h(1): slots[0], h(2): slots[1], h(3): slots[2]], others: [], reads)

        XCTAssertEqual(arrived, [h(1), h(2)])
        XCTAssertEqual(reads.count, Placer.polls)
        XCTAssertEqual(reads.sleeps, Array(repeating: Placer.pollInterval, count: Placer.polls - 1))
    }

    func test_1回目で全部着いていれば1回だけ読んで待たない() {
        let reads = Reads([slots])

        let arrived = wait([h(1): slots[0], h(2): slots[1], h(3): slots[2]], others: [], reads)

        XCTAssertEqual(arrived, [h(1), h(2), h(3)])
        XCTAssertEqual(reads.count, 1)
        XCTAssertEqual(reads.sleeps, [])
    }

    func test_確かめるものが無ければ読まない() {
        let reads = Reads([slots])

        XCTAssertEqual(wait([:], others: [], reads), [])
        XCTAssertEqual(reads.count, 0)
    }
}
