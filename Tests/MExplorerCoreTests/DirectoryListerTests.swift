import XCTest
@testable import MExplorerCore

final class DirectoryListerTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ListerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "x".write(to: dir.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try "xx".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try ".".write(to: dir.appendingPathComponent(".hidden"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(
            at: dir.appendingPathComponent("zfolder"), withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testListExcludesHiddenByDefault() throws {
        let items = try DirectoryLister.list(dir, showHidden: false)
        XCTAssertEqual(Set(items.map(\.name)), ["a.txt", "b.txt", "zfolder"])
    }

    func testListIncludesHiddenWhenAsked() throws {
        let items = try DirectoryLister.list(dir, showHidden: true)
        XCTAssertTrue(items.contains { $0.name == ".hidden" })
    }

    func testItemMetadata() throws {
        let items = try DirectoryLister.list(dir, showHidden: false)
        let file = try XCTUnwrap(items.first { $0.name == "a.txt" })
        XCTAssertFalse(file.isDirectory)
        XCTAssertEqual(file.size, 2)
        XCTAssertNotNil(file.modified)

        let folder = try XCTUnwrap(items.first { $0.name == "zfolder" })
        XCTAssertTrue(folder.isDirectory)
    }

    func testSortedFoldersFirst() throws {
        let items = try DirectoryLister.list(dir, showHidden: false)
        let sorted = DirectoryLister.sorted(
            items,
            using: [KeyPathComparator(\FileItem.name, comparator: .localizedStandard)]
        )
        XCTAssertEqual(sorted.map(\.name), ["zfolder", "a.txt", "b.txt"])
    }

    func testSortedBySizeDescending() throws {
        let items = try DirectoryLister.list(dir, showHidden: false)
        let sorted = DirectoryLister.sorted(
            items,
            using: [KeyPathComparator(\FileItem.sizeValue, order: .reverse)],
            foldersFirst: false
        )
        XCTAssertEqual(sorted.first?.name, "a.txt")
    }

    func testListNonexistentDirectoryThrows() {
        XCTAssertThrowsError(
            try DirectoryLister.list(dir.appendingPathComponent("nope"), showHidden: false))
    }
}
