import XCTest
@testable import MExplorerCore

final class BatchRenameTests: XCTestCase {
    func testFindReplace() {
        let opts = BatchRenameOptions(find: "IMG", replace: "Photo")
        XCTAssertEqual(BatchRename.newName(for: "IMG_001.jpg", index: 0, options: opts),
                       "Photo_001.jpg")
    }

    func testPrefixSuffix() {
        let opts = BatchRenameOptions(prefix: "2026_", suffix: "_final")
        XCTAssertEqual(BatchRename.newName(for: "report.pdf", index: 0, options: opts),
                       "2026_report_final.pdf")
    }

    func testNumbering() {
        let opts = BatchRenameOptions(useNumbering: true, numberStart: 1, numberPadding: 3)
        let names = BatchRename.newNames(for: ["a.txt", "b.txt", "c.txt"], options: opts)
        XCTAssertEqual(names, ["a001.txt", "b002.txt", "c003.txt"])
    }

    func testCombinedPrefixNumberingReplace() {
        let opts = BatchRenameOptions(find: "draft", replace: "v", prefix: "P-",
                                      useNumbering: true, numberStart: 10, numberPadding: 2)
        XCTAssertEqual(BatchRename.newName(for: "draft.md", index: 0, options: opts),
                       "P-v10.md")
    }

    func testNoExtension() {
        let opts = BatchRenameOptions(prefix: "x_")
        XCTAssertEqual(BatchRename.newName(for: "Makefile", index: 0, options: opts),
                       "x_Makefile")
    }

    func testEmptyOptionsKeepsName() {
        let opts = BatchRenameOptions()
        XCTAssertEqual(BatchRename.newName(for: "keep.txt", index: 5, options: opts),
                       "keep.txt")
    }
}
