import CoreGraphics
import XCTest
@testable import MultiviewCore

final class GeometryTests: XCTestCase {
    private let area = CGRect(x: 0, y: -1122, width: 4096, height: 1122)

    func test_5枚は1段で最後の1枚に余りが入る() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(count: 5, in: area))
        XCTAssertEqual(frames.map(\.origin.x), [0, 819, 1638, 2457, 3276])
        XCTAssertEqual(frames.map(\.width), [819, 819, 819, 819, 820])
        XCTAssertEqual(frames.map(\.origin.y), Array(repeating: -1122, count: 5))
        XCTAssertEqual(frames.map(\.height), Array(repeating: 1122, count: 5))
    }

    func test_8枚は幅がすべて512() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(count: 8, in: area))
        XCTAssertEqual(frames.count, 8)
        XCTAssertEqual(frames.map(\.width), Array(repeating: 512, count: 8))
    }

    func test_9枚は上段5枚と下段4枚の2段になる() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(count: 9, in: area))
        XCTAssertEqual(frames.count, 9)
        let top = Array(frames[0..<5])
        let bottom = Array(frames[5...])
        XCTAssertEqual(top.map(\.origin.x), [0, 819, 1638, 2457, 3276])
        XCTAssertEqual(top.map(\.width), [819, 819, 819, 819, 820])
        XCTAssertEqual(top.map(\.origin.y), Array(repeating: -1122, count: 5))
        XCTAssertEqual(top.map(\.height), Array(repeating: 561, count: 5))
        XCTAssertEqual(bottom.map(\.origin.x), [0, 1024, 2048, 3072])
        XCTAssertEqual(bottom.map(\.width), Array(repeating: 1024, count: 4))
        XCTAssertEqual(bottom.map(\.origin.y), Array(repeating: -561, count: 4))
        XCTAssertEqual(bottom.map(\.height), Array(repeating: 561, count: 4))
    }

    func test_16枚は上下とも8枚で幅512() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(count: 16, in: area))
        XCTAssertEqual(frames.count, 16)
        XCTAssertEqual(frames.map(\.width), Array(repeating: 512, count: 16))
        XCTAssertEqual(frames[0..<8].map(\.origin.x), [0, 512, 1024, 1536, 2048, 2560, 3072, 3584])
        XCTAssertEqual(frames[8...].map(\.origin.x), [0, 512, 1024, 1536, 2048, 2560, 3072, 3584])
    }

    func test_0枚と17枚はnil() {
        XCTAssertNil(TileGeometry.frames(count: 0, in: area))
        XCTAssertNil(TileGeometry.frames(count: 17, in: area))
    }

    func test_奇数の高さは上が小さく下が大きい() throws {
        let odd = CGRect(x: 0, y: -1123, width: 4096, height: 1123)
        let frames = try XCTUnwrap(TileGeometry.frames(count: 9, in: odd))
        XCTAssertEqual(frames[0].height, 561)
        XCTAssertEqual(frames[5].height, 562)
        XCTAssertEqual(frames[5].origin.y, -562)
    }

    // MARK: 重み付き

    func test_重み1114は列の数に比例する() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(weights: [1, 1, 4, 1], in: area))
        XCTAssertEqual(frames.map(\.origin.x), [0, 585, 1170, 3510])
        XCTAssertEqual(frames.map(\.width), [585, 585, 2340, 586])
        XCTAssertEqual(frames.map(\.origin.y), Array(repeating: -1122, count: 4))
        XCTAssertEqual(frames.map(\.height), Array(repeating: 1122, count: 4))
    }

    func test_重みがすべて1ならcount版と同じ() {
        for n in 1...16 {
            XCTAssertEqual(TileGeometry.frames(weights: Array(repeating: 1, count: n), in: area),
                           TileGeometry.frames(count: n, in: area), "count \(n)")
        }
    }

    func test_重み44111は上4と下4111の2段() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(weights: [4, 4, 1, 1, 1], in: area))
        XCTAssertEqual(frames.count, 5)
        let top = Array(frames[0..<1])
        let bottom = Array(frames[1...])
        XCTAssertEqual(top.map(\.origin.x), [0])
        XCTAssertEqual(top.map(\.width), [4096])
        XCTAssertEqual(top.map(\.origin.y), [-1122])
        XCTAssertEqual(top.map(\.height), [561])
        XCTAssertEqual(bottom.map(\.origin.x), [0, 2340, 2925, 3510])
        XCTAssertEqual(bottom.map(\.width), [2340, 585, 585, 586])
        XCTAssertEqual(bottom.map(\.origin.y), Array(repeating: -561, count: 4))
        XCTAssertEqual(bottom.map(\.height), Array(repeating: 561, count: 4))
    }

    func test_2段の同点は上を多く() throws {
        let frames = try XCTUnwrap(TileGeometry.frames(weights: [2, 2, 2, 2, 1, 1, 1, 1, 1, 1], in: area))
        XCTAssertEqual(frames.count, 10)
        XCTAssertEqual(frames.filter { $0.origin.y == -1122 }.count, 4)
        XCTAssertEqual(frames.filter { $0.origin.y == -561 }.count, 6)
    }

    func test_合計17は等幅に戻る() {
        XCTAssertEqual(TileGeometry.frames(weights: [8, 8, 1], in: area), TileGeometry.frames(count: 3, in: area))
    }

    /// Orca のウィンドウの最小幅（実測）。これより狭い枠を指示すると、Orca は 480 で止まり隣と重なる
    private let orcaMinWidth: CGFloat = 480

    func test_1段の重みの合計が8を超える切れ目しか無ければ等幅に戻る() throws {
        for weights in [[5, 1, 5, 1, 4], [2, 4, 4, 4, 1], [4, 1, 4, 1, 4, 1]] {
            let frames = try XCTUnwrap(TileGeometry.frames(weights: weights, in: area), "\(weights)")
            XCTAssertTrue(frames.allSatisfy { $0.width >= orcaMinWidth },
                          "\(weights): \(frames.map(\.width))")
            XCTAssertEqual(frames, TileGeometry.frames(count: weights.count, in: area), "\(weights)")
        }
    }

    func test_2段の重み付きはどの枠も480以上() throws {
        // 合計 9〜16 の重みを総当たりはできないので、列の数の偏った代表例で確かめる
        let samples = [[4, 4, 1, 1, 1], [8, 1], [1, 8], [3, 3, 3, 3, 3], [2, 2, 2, 2, 1, 1, 1, 1, 1, 1],
                       [8, 8], [7, 1, 7, 1], [1, 1, 1, 1, 1, 1, 1, 1, 8]]
        for weights in samples {
            let frames = try XCTUnwrap(TileGeometry.frames(weights: weights, in: area), "\(weights)")
            XCTAssertTrue(frames.allSatisfy { $0.width >= orcaMinWidth },
                          "\(weights): \(frames.map(\.width))")
        }
    }

    func test_重みは8で止める() {
        let whole = [CGRect(x: 0, y: -1122, width: 4096, height: 1122)]
        XCTAssertEqual(TileGeometry.frames(weights: [9], in: area), whole)
        XCTAssertEqual(TileGeometry.frames(weights: [12], in: area), whole)
        XCTAssertEqual(TileGeometry.frames(weights: [12, 1], in: area), TileGeometry.frames(weights: [8, 1], in: area))
    }

    func test_空と17枚と0の重みはnil() {
        XCTAssertNil(TileGeometry.frames(weights: [], in: area))
        XCTAssertNil(TileGeometry.frames(weights: Array(repeating: 1, count: 17), in: area))
        XCTAssertNil(TileGeometry.frames(weights: [1, 0, 1], in: area))
        XCTAssertNil(TileGeometry.frames(weights: [1, -1], in: area))
    }

    func test_pick49は横縦比3以上のうち最も幅が広い() {
        let wide = ScreenInfo(frame: CGRect(x: 0, y: -1152, width: 4096, height: 1152),
                              visibleFrame: CGRect(x: 0, y: -1122, width: 4096, height: 1122))
        let mid = screen(width: 2560, height: 1080)
        let tall = screen(width: 1080, height: 1920)
        XCTAssertEqual(ScreenPicker.pick49([mid, tall, wide]), wide)
    }

    func test_pick49は横縦比3以上が2枚なら幅が広いほう() {
        let narrow = screen(width: 3440, height: 1080)
        let wide = screen(width: 5120, height: 1440)
        XCTAssertEqual(ScreenPicker.pick49([narrow, wide]), wide)
        XCTAssertEqual(ScreenPicker.pick49([wide, narrow]), wide)
    }

    func test_pick49は該当がなければnil() {
        XCTAssertNil(ScreenPicker.pick49([screen(width: 2560, height: 1080), screen(width: 1080, height: 1920)]))
    }

    func test_pick49は比がちょうど3でも選ぶ() {
        let exact = screen(width: 3000, height: 1000)
        XCTAssertEqual(ScreenPicker.pick49([exact]), exact)
    }

    func test_fromAppKitは主画面の高さで上下を反転する() {
        let converted = AXCoordinates.fromAppKit(
            CGRect(x: 0, y: 1080, width: 4096, height: 1122), primaryScreenHeight: 1080)
        XCTAssertEqual(converted, CGRect(x: 0, y: -1122, width: 4096, height: 1122))
    }

    func test_toAppKit_isInverseOfFromAppKit() {
        let ax = CGRect(x: 3410, y: -1122, width: 686, height: 1122)
        let appKit = AXCoordinates.toAppKit(ax, primaryScreenHeight: 1080)
        XCTAssertEqual(appKit, CGRect(x: 3410, y: 1080, width: 686, height: 1122))
        XCTAssertEqual(AXCoordinates.fromAppKit(appKit, primaryScreenHeight: 1080), ax)
    }

    private func screen(width: CGFloat, height: CGFloat) -> ScreenInfo {
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        return ScreenInfo(frame: rect, visibleFrame: rect)
    }
}
