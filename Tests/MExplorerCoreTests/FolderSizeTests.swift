import XCTest
@testable import MExplorerCore

final class FolderSizeTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SizeTests-\(UUID().uuidString)")
        let sub = root.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data(count: 100).write(to: root.appendingPathComponent("a.bin"))
        try Data(count: 250).write(to: sub.appendingPathComponent("b.bin"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testCalculatesRecursiveSize() {
        XCTAssertEqual(FolderSize.calculate(at: root), 350)
    }

    func testCancellationReturnsPartialOrZero() {
        let size = FolderSize.calculate(at: root, isCancelled: { true })
        XCTAssertEqual(size, 0)
    }

    func testEmptyFolderIsZero() throws {
        let empty = root.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: false)
        XCTAssertEqual(FolderSize.calculate(at: empty), 0)
    }
}
