import Foundation
import XCTest
@testable import MultiviewCore

final class ActivityLogTests: XCTestCase {
    func test_append_createsFolderAndAppendsLine() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ActivityLogTests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("Multiview/multiview.log")
        let date = Date(timeIntervalSince1970: 2_000_000_000)

        ActivityLog.append("一行目", at: date, to: file)
        ActivityLog.append("二行目", at: date, to: file)

        let stamp = ISO8601DateFormatter().string(from: date)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "\(stamp) 一行目\n\(stamp) 二行目\n")
    }

    func test_append_replacesControlCharactersAndCreatesPrivateFile() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ActivityLogTests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("multiview.log")
        let date = Date(timeIntervalSince1970: 2_000_000_000)

        ActivityLog.append("a\nb\u{1B}c", at: date, to: file)

        let stamp = ISO8601DateFormatter().string(from: date)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "\(stamp) a b c\n")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }
}
