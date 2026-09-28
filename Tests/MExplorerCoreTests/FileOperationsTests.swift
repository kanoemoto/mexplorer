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

    /// 확장자 앞부분만 선택된 상태에서 지우면 ".txt"가 된다 — 숨김 파일이 되어 목록에서 사라졌다.
    func testRenameRejectsNameThatWouldHideFile() throws {
        let source = try makeFile("report.txt", in: workDir)
        XCTAssertThrowsError(try FileOperations.rename(source, to: ".txt")) { error in
            XCTAssertEqual(error as? FileOperations.RenameError, .wouldBecomeHidden)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    /// 사용자가 확인하면 보이던 파일도 점 이름으로 바꿀 수 있다 (env.example 복제본 → .env).
    func testRenameToDotNameWhenAllowed() throws {
        let source = try makeFile("env copy.example", in: workDir)
        let renamed = try FileOperations.rename(source, to: ".env", allowHidden: true)
        XCTAssertEqual(renamed.lastPathComponent, ".env")
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
    }

    func testAllowHiddenStillRejectsInvalidNames() throws {
        let source = try makeFile("a.txt", in: workDir)
        XCTAssertThrowsError(try FileOperations.rename(source, to: "../.env", allowHidden: true)) { error in
            XCTAssertEqual(error as? FileOperations.RenameError, .invalidName)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testRenameAllowsDotNameWhenAlreadyHidden() throws {
        let source = try makeFile(".env", in: workDir)
        let renamed = try FileOperations.rename(source, to: ".env.local")
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
    }

    func testRenameRejectsEmptyAndReservedNames() throws {
        let source = try makeFile("a.txt", in: workDir)
        for name in ["", "   ", ".", ".."] {
            XCTAssertThrowsError(try FileOperations.rename(source, to: name), "\"\(name)\"") { error in
                XCTAssertEqual(error as? FileOperations.RenameError, .invalidName, "\"\(name)\"")
            }
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    /// "/"가 들어가면 이름 바꾸기가 아니라 다른 폴더로의 이동이 된다.
    func testRenameRejectsSlash() throws {
        let source = try makeFile("a.txt", in: workDir)
        for name in ["../a.txt", "sub/a.txt", "/"] {
            XCTAssertThrowsError(try FileOperations.rename(source, to: name), name) { error in
                XCTAssertEqual(error as? FileOperations.RenameError, .invalidName, name)
            }
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    /// 일괄 이름 변경 중 하나가 걸리면 앞선 항목도 바뀌지 않아야 한다.
    func testRenameAllChangesNothingWhenOneNameIsInvalid() throws {
        let a = try makeFile("a.txt", in: workDir)
        let b = try makeFile("b.txt", in: workDir)
        XCTAssertThrowsError(try FileOperations.renameAll([(a, "a2.txt"), (b, ".txt")])) { error in
            XCTAssertEqual(error as? FileOperations.RenameError, .wouldBecomeHidden)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: a.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: b.path))
    }

    func testRenameAllRenamesEveryItem() throws {
        let a = try makeFile("a.txt", in: workDir)
        let b = try makeFile("b.txt", in: workDir)
        try FileOperations.renameAll([(a, "a2.txt"), (b, "b.txt")])
        XCTAssertTrue(FileManager.default.fileExists(atPath: workDir.appendingPathComponent("a2.txt").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: b.path))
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

    // MARK: - 덮어쓰기 정책

    /// work/dup.txt 와 other/dup.txt 를 만들어 이름이 겹치는 상황을 만든다.
    private func makeConflict() throws -> (source: URL, destinationDirectory: URL) {
        let source = try makeFile("dup.txt", in: workDir, contents: "new")
        _ = try makeFile("dup.txt", in: otherDir, contents: "old")
        return (source, otherDir)
    }

    func testConflictsListsOnlyExistingNames() throws {
        let (source, into) = try makeConflict()
        let fresh = try makeFile("fresh.txt", in: workDir)

        let conflicting = FileOperations.conflicts(for: [source, fresh], in: into)

        XCTAssertEqual(conflicting, [source])
    }

    func testConflictsIgnoresItemsAlreadyInDestination() throws {
        let (_, into) = try makeConflict()
        let existing = into.appendingPathComponent("dup.txt")

        XCTAssertTrue(FileOperations.conflicts(for: [existing], in: into).isEmpty,
                      "제자리에 있는 항목은 충돌이 아니다")
    }

    func testKeepBothLeavesOriginalAndAddsRenamedCopy() throws {
        let (source, into) = try makeConflict()

        try FileOperations.copy(items: [source], to: into, resolution: .keepBoth)

        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "old")
        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup 2.txt"),
                                  encoding: .utf8), "new")
    }

    func testSkipLeavesDestinationUntouched() throws {
        let (source, into) = try makeConflict()

        let written = try FileOperations.copy(items: [source], to: into, resolution: .skip)

        XCTAssertTrue(written.isEmpty)
        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "old")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: into.path), ["dup.txt"])
    }

    func testReplaceOverwritesUnderTheSameName() throws {
        let (source, into) = try makeConflict()

        try FileOperations.copy(items: [source], to: into, resolution: .replace)

        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "new")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: into.path), ["dup.txt"],
                       "덮어쓰기는 여분의 파일을 남기지 않는다")
    }

    func testReplaceWorksForMoveOnTheSameVolume() throws {
        let (source, into) = try makeConflict()

        try FileOperations.move(items: [source], to: into, resolution: .replace)

        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "new")
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
    }

    func testResolutionOnlyAppliesWhenNamesActuallyClash() throws {
        let (source, into) = try makeConflict()
        let fresh = try makeFile("fresh.txt", in: workDir)

        let destination = try FileOperations.resolveDestination(for: fresh, in: into,
                                                                resolution: .skip)

        XCTAssertEqual(destination?.lastPathComponent, "fresh.txt",
                       "겹치지 않으면 skip이어도 그대로 복사한다")
    }

    func testDuplicateStillAutoRenames() throws {
        let (source, _) = try makeConflict()

        let copies = try FileOperations.duplicate(items: [source])

        XCTAssertEqual(copies.first?.lastPathComponent, "dup 2.txt")
    }
}
