import XCTest
@testable import MExplorerCore

final class FileCopierTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CopierTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// copyfile은 1MiB마다 알려 오므로 진행을 보려면 그보다 커야 한다.
    private func makeFile(_ name: String, megabytes: Int) throws -> URL {
        let url = root.appendingPathComponent(name)
        let chunk = Data(count: 1 << 20)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        for _ in 0..<megabytes { try handle.write(contentsOf: chunk) }
        return url
    }

    func testCopiesFileContents() throws {
        let source = root.appendingPathComponent("a.txt")
        try "hello".write(to: source, atomically: true, encoding: .utf8)
        let destination = root.appendingPathComponent("b.txt")

        try FileCopier.copy(from: source, to: destination)

        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "hello")
    }

    func testProgressIsMonotonicAndEndsAtFileSize() throws {
        let source = try makeFile("big.bin", megabytes: 8)
        let destination = root.appendingPathComponent("big-copy.bin")
        var reports: [Int64] = []

        try FileCopier.copy(from: source, to: destination, progressStep: 1 << 20) {
            reports.append($0)
        }

        XCTAssertGreaterThan(reports.count, 1, "큰 파일은 중간 진행이 여러 번 보고돼야 한다")
        XCTAssertEqual(reports, reports.sorted(), "진행은 되돌아가지 않는다")
        XCTAssertEqual(reports.last, 8 << 20)
    }

    func testProgressAccumulatesAcrossFilesInDirectory() throws {
        let tree = root.appendingPathComponent("tree")
        let inner = tree.appendingPathComponent("inner")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        for path in [tree.appendingPathComponent("one.bin"), inner.appendingPathComponent("two.bin")] {
            try Data(count: 3 << 20).write(to: path)
        }
        let destination = root.appendingPathComponent("tree-copy")
        var reports: [Int64] = []

        try FileCopier.copy(from: tree, to: destination, progressStep: 1 << 20) {
            reports.append($0)
        }

        XCTAssertEqual(reports.last, 6 << 20, "폴더 안 파일들의 바이트가 합산돼야 한다")
        XCTAssertEqual(reports, reports.sorted())
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: destination.appendingPathComponent("inner/two.bin").path))
    }

    func testPreservesModificationDateAndPermissions() throws {
        let source = root.appendingPathComponent("meta.txt")
        try "x".write(to: source, atomically: true, encoding: .utf8)
        let stamp = Date(timeIntervalSince1970: 1_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: stamp, .posixPermissions: 0o640], ofItemAtPath: source.path)
        let destination = root.appendingPathComponent("meta-copy.txt")

        try FileCopier.copy(from: source, to: destination)

        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        XCTAssertEqual(attributes[.modificationDate] as? Date, stamp)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o640)
    }

    func testKeepsSymlinkAsSymlink() throws {
        let target = root.appendingPathComponent("target.txt")
        try "t".write(to: target, atomically: true, encoding: .utf8)
        let link = root.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let destination = root.appendingPathComponent("link-copy.txt")

        try FileCopier.copy(from: link, to: destination)

        let kind = try FileManager.default.attributesOfItem(atPath: destination.path)[.type]
        XCTAssertEqual(kind as? FileAttributeType, .typeSymbolicLink)
    }

    func testCancellationThrowsAndLeavesNoPartialFile() throws {
        let source = try makeFile("cancel.bin", megabytes: 16)
        let destination = root.appendingPathComponent("cancel-copy.bin")
        var seen = 0

        XCTAssertThrowsError(
            try FileCopier.copy(from: source, to: destination, progressStep: 1 << 20,
                                shouldCancel: { seen > 0 }) { _ in seen += 1 }
        ) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path),
                       "취소하면 반쪽짜리 파일을 남기지 않는다")
    }

    // MARK: - 폴더로 복사 + 덮어쓰기 정책

    /// work/dup.txt(새 내용)와 into/dup.txt(옛 내용)로 이름 충돌을 만든다.
    private func makeConflict() throws -> (source: URL, into: URL) {
        let into = root.appendingPathComponent("into")
        try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("dup.txt")
        try "new".write(to: source, atomically: true, encoding: .utf8)
        try "old".write(to: into.appendingPathComponent("dup.txt"),
                        atomically: true, encoding: .utf8)
        return (source, into)
    }

    private func names(in directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    func testCopyIntoFolderWithoutClashKeepsTheName() throws {
        let (source, into) = try makeConflict()
        try FileManager.default.removeItem(at: into.appendingPathComponent("dup.txt"))

        let written = try FileCopier.copy(from: source, into: into, resolution: .skip)

        XCTAssertEqual(written?.lastPathComponent, "dup.txt")
        XCTAssertEqual(try names(in: into), ["dup.txt"])
    }

    func testSkipWritesNothingAndReturnsNil() throws {
        let (source, into) = try makeConflict()

        let written = try FileCopier.copy(from: source, into: into, resolution: .skip)

        XCTAssertNil(written)
        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "old")
        XCTAssertEqual(try names(in: into), ["dup.txt"])
    }

    func testKeepBothAddsRenamedCopy() throws {
        let (source, into) = try makeConflict()

        let written = try FileCopier.copy(from: source, into: into, resolution: .keepBoth)

        XCTAssertEqual(written?.lastPathComponent, "dup 2.txt")
        XCTAssertEqual(try names(in: into), ["dup 2.txt", "dup.txt"])
    }

    func testReplaceEndsWithNewContentAndNoLeftovers() throws {
        let (source, into) = try makeConflict()

        let written = try FileCopier.copy(from: source, into: into, resolution: .replace)

        XCTAssertEqual(written?.lastPathComponent, "dup.txt")
        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.txt"),
                                  encoding: .utf8), "new")
        XCTAssertEqual(try names(in: into), ["dup.txt"], "임시 파일이 남으면 안 된다")
    }

    /// .replace는 복사가 끝난 뒤에야 기존 항목을 치운다.
    /// 중간에 취소되면 원래 있던 파일이 그대로 남아 있어야 한다.
    func testCancelledReplaceLeavesTheExistingFileIntact() throws {
        let into = root.appendingPathComponent("into")
        try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
        let source = try makeFile("dup.bin", megabytes: 16)
        try Data("keep me".utf8).write(to: into.appendingPathComponent("dup.bin"))
        var seen = 0

        XCTAssertThrowsError(
            try FileCopier.copy(from: source, into: into, resolution: .replace,
                                progressStep: 1 << 20,
                                shouldCancel: { seen > 0 }) { _ in seen += 1 }
        ) { XCTAssertTrue($0 is CancellationError) }

        XCTAssertEqual(try String(contentsOf: into.appendingPathComponent("dup.bin"),
                                  encoding: .utf8), "keep me",
                       "취소해도 기존 파일은 그대로여야 한다")
        XCTAssertEqual(try names(in: into), ["dup.bin"], "임시 파일이 남으면 안 된다")
    }

    /// 가득 찬 볼륨에 쓰면 실패해야 한다. 예전에는 콜백이 오류 단계에서도 CONTINUE를 돌려줘
    /// copyfile이 실패한 쓰기를 끝없이 재시도하며 멈췄다(실측). 작은 디스크 이미지로 재현한다.
    func testOutOfSpaceFailsPromptlyAndLeavesNoPartialFile() throws {
        let image = root.appendingPathComponent("tiny.dmg")
        let mount = root.appendingPathComponent("mnt")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        guard run("/usr/bin/hdiutil", ["create", "-size", "4m", "-fs", "HFS+", "-volname", "MXTINY",
                                       "-o", image.path]) == 0,
              run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-mountpoint", mount.path]) == 0
        else { throw XCTSkip("hdiutil로 디스크 이미지를 만들 수 없는 환경") }
        defer { _ = run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }

        let source = try makeFile("big.bin", megabytes: 6)
        let finished = expectation(description: "copy returns")
        var thrown: Error?
        DispatchQueue.global().async {
            do { _ = try FileCopier.copy(from: source, into: mount, resolution: .keepBoth) }
            catch { thrown = error }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 30)   // 예전 동작이면 여기서 시간 초과
        XCTAssertTrue(TransferFailure.isFatal(try XCTUnwrap(thrown), destinationExists: true),
                      "공간 부족(ENOSPC)으로 보고돼야 한다: \(String(describing: thrown))")
        XCTAssertFalse(FileManager.default.fileExists(atPath: mount.appendingPathComponent("big.bin").path),
                       "반쪽 파일을 남기지 않는다")
    }

    @discardableResult
    private func run(_ tool: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }

    func testMissingSourceThrows() {
        XCTAssertThrowsError(
            try FileCopier.copy(from: root.appendingPathComponent("nope"),
                                to: root.appendingPathComponent("out"))
        )
    }
}

final class VolumeServiceTests: XCTestCase {
    func testSameVolumeForTwoTemporaryPaths() {
        let temp = FileManager.default.temporaryDirectory
        XCTAssertTrue(VolumeService.isSameVolume(temp, temp.appendingPathComponent("..")))
        XCTAssertTrue(VolumeService.isSameVolume(temp, FileManager.default.homeDirectoryForCurrentUser))
    }

    func testUnknownPathIsNotTreatedAsSameVolume() {
        let missing = URL(fileURLWithPath: "/nope-\(UUID().uuidString)")
        XCTAssertFalse(VolumeService.isSameVolume(missing, FileManager.default.temporaryDirectory))
    }
}
