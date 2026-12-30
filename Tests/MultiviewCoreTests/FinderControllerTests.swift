import Foundation
import XCTest
@testable import MultiviewCore

/// Finder は起動しない。判定と、開かない場合の戻り値だけを確かめる。
final class FinderControllerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinderControllerTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeDirectory(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeFile(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        return url
    }

    func testDirectoryIsOpenable() throws {
        XCTAssertTrue(FinderController.isOpenableFolder(try makeDirectory("plain").path))
    }

    func testSymlinkToDirectoryIsOpenable() throws {
        let target = try makeDirectory("target")
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertTrue(FinderController.isOpenableFolder(link.path))
    }

    func testFilePackageRelativeAndMissingAreRejected() throws {
        let file = try makeFile("file.txt")
        let package = try makeDirectory("x.app")
        let linkToPackage = root.appendingPathComponent("link-to-app")
        try FileManager.default.createSymbolicLink(at: linkToPackage, withDestinationURL: package)
        let rejected = [file.path, package.path, linkToPackage.path,
                        "relative/path", ".", "", root.appendingPathComponent("missing").path]
        for path in rejected {
            XCTAssertFalse(FinderController.isOpenableFolder(path), path)
            XCTAssertFalse(FinderController.raiseOrOpen(folderPath: path), path)
        }
    }
}
