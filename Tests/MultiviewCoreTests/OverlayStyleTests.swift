import CoreGraphics
import XCTest
@testable import MultiviewCore

final class OverlayStyleTests: XCTestCase {
    /// 値を固定する。起動のたびに変わる Swift の Hasher を使うと落ちる。
    func test_colorIndex_isFixed() {
        XCTAssertEqual(["alpha", "beta", "がっこう", ""].map { ProjectColor.index(for: $0) }, [3, 11, 1, 5])
    }

    func test_colorIndex_ignoresUnicodeForm() {
        XCTAssertEqual(ProjectColor.index(for: "がっこう".decomposedStringWithCanonicalMapping), 1)
    }

    func test_projectFontSize_fitsWidth_andClamps() {
        XCTAssertEqual(OverlayText.projectFontSize(windowWidth: 700, widthAt100: 1260), 50, accuracy: 0.01)
        XCTAssertEqual(OverlayText.projectFontSize(windowWidth: 700, widthAt100: 100), 72)
        XCTAssertEqual(OverlayText.projectFontSize(windowWidth: 500, widthAt100: 9000), 20)
        XCTAssertEqual(OverlayText.projectFontSize(windowWidth: 500, widthAt100: 0), 72)
    }

    func test_statusFontSize_clamps() {
        XCTAssertEqual(OverlayText.statusFontSize(windowWidth: 500), 35, accuracy: 0.01)
        XCTAssertEqual(OverlayText.statusFontSize(windowWidth: 100), 18)
        XCTAssertEqual(OverlayText.statusFontSize(windowWidth: 4096), 48)
    }
}
