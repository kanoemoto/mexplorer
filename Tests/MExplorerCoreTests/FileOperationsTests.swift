import XCTest
@testable import MExplorerCore

final class FileOperationsTests: XCTestCase {
    var workDir: URL!
    var otherDir: URL!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("MExplorerTests-\(UUID().uuidString)")
        workDir = base.appendingPathComponent("work")
        otherDir = base.appendingPathComponent("other")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: otherDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDir.deletingLastPathComponent())
    }

    private func makeFile(_ name: String, in dir: URL, contents: String = "hello") throws -> URL {
        let url = dir.appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testUniqueDestinationWhenNoConflict() {
        let dest = FileOperations.uniqueDestination(for: "file.txt", in: workDir)
        XCTAssertEqual(dest.lastPathComponent, "file.txt")
    }

    func testUniqueDestinationAppendsCounter() throws {
        _ = try makeFile("file.txt", in: workDir)
        let dest = FileOperations.uniqueDestination(for: "file.txt", in: workDir)
        XCTAssertEqual(dest.lastPathComponent, "file 2.txt")

        _ = try makeFile("file 2.txt", in: workDir)
        let dest3 = FileOperations.uniqueDestination(for: "file.txt", in: workDir)
        XCTAssertEqual(dest3.lastPathComponent, "file 3.txt")
    }

    func testUniqueDestinationWithoutExtension() throws {
        _ = try makeFile("Makefile", in: workDir)
        let dest = FileOperations.uniqueDestination(for: "Makefile", in: workDir)
        XCTAssertEqual(dest.lastPathComponent, "Makefile 2")
    }

    func testCopyCreatesFileInDestination() throws {
        let source = try makeFile("a.txt", in: workDir)
        let copied = try FileOperations.copy(items: [source], to: otherDir)
        XCTAssertEqual(copied.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: otherDir.appendingPathComponent("a.txt").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "원본은 유지되어야 함")
    }

    func testCopyWithConflictKeepsBoth() throws {
        let source = try makeFile("a.txt", in: workDir, contents: "src")
        _ = try makeFile("a.txt", in: otherDir, contents: "existing")
        let copied = try FileOperations.copy(items: [source], to: otherDir)
        XCTAssertEqual(copied.first?.lastPathComponent, "a 2.txt")
        let existing = try String(contentsOf: otherDir.appendingPathComponent("a.txt"), encoding: .utf8)
        XCTAssertEqual(existing, "existing", "기존 파일을 덮어쓰면 안 됨")
    }

    func testMoveRemovesSource() throws {
        let source = try makeFile("m.txt", in: workDir)
        let moved = try FileOperations.move(items: [source], to: otherDir)
        XCTAssertEqual(moved.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: otherDir.appendingPathComponent("m.txt").path))
    }

    func testMoveToSameDirectoryIsNoOp() throws {
        let source = try makeFile("same.txt", in: workDir)
        let moved = try FileOperations.move(items: [source], to: workDir)
        XCTAssertTrue(moved.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testNewFolderAndFile() throws {
        let folder = try FileOperations.newFolder(named: "새 폴더", in: workDir)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
        let file = try FileOperations.newFile(named: "새 파일.txt", in: workDir)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        // 충돌 시 자동 유일화
        let folder2 = try FileOperations.newFolder(named: "새 폴더", in: workDir)
        XCTAssertEqual(folder2.lastPathComponent, "새 폴더 2")
    }

    func testRename() throws {
        let source = try makeFile("old.txt", in: workDir)
        let renamed = try FileOperations.rename(source, to: "new.txt")
        XCTAssertEqual(renamed.lastPathComponent, "new.txt")
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
    }

    func testDuplicateCreatesUniqueCopy() throws {
        let source = try makeFile("dup.txt", in: workDir, contents: "data")
        let results = try FileOperations.duplicate(items: [source])
        XCTAssertEqual(results.first?.lastPathComponent, "dup 2.txt")
        XCTAssertEqual(
            try String(contentsOf: results[0], encoding: .utf8), "data")
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testCompressSingleItem() throws {
        let source = try makeFile("z.txt", in: workDir)
        let zip = try FileOperations.compress(items: [source], in: workDir)
        XCTAssertEqual(zip.lastPathComponent, "z.zip")
        let size = try FileManager.default.attributesOfItem(atPath: zip.path)[.size] as? Int ?? 0
        XCTAssertGreaterThan(size, 0)
    }

    func testCompressMultipleItemsMakesArchive() throws {
        let a = try makeFile("a1.txt", in: workDir)
        let b = try makeFile("b1.txt", in: workDir)
        let zip = try FileOperations.compress(items: [a, b], in: workDir)
        XCTAssertEqual(zip.lastPathComponent, "Archive.zip")
    }

    func testMakeAlias() throws {
        let source = try makeFile("target.txt", in: workDir)
        let alias = try FileOperations.makeAlias(for: source, in: workDir)
        XCTAssertEqual(alias.lastPathComponent, "target.txt alias")
        XCTAssertTrue(FileManager.default.fileExists(atPath: alias.path))
        let resolved = try URL(resolvingAliasFileAt: alias)
        XCTAssertEqual(resolved.standardizedFileURL.lastPathComponent, "target.txt")
    }

    func testCopyDirectoryRecursively() throws {
        let sub = workDir.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: false)
        _ = try makeFile("inner.txt", in: sub)
        try FileOperations.copy(items: [sub], to: otherDir)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: otherDir.appendingPathComponent("sub/inner.txt").path))
    }
}
