import XCTest
@testable import MExplorerCore

final class FileSearchServiceTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SearchTests-\(UUID().uuidString)")
        let sub = root.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        for name in ["Report.txt", "report_final.md", "image.PNG", "notes.txt"] {
            try "x".write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        try "y".write(to: sub.appendingPathComponent("deep_report.txt"),
                      atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testMatchesSubstringCaseInsensitive() {
        let opts = SearchOptions(useRegex: false, ignoreCase: true)
        XCTAssertTrue(FileSearchService.matches(name: "Report.txt", query: "report", options: opts))
        XCTAssertTrue(FileSearchService.matches(name: "report.txt", query: "REPORT", options: opts))
    }

    func testMatchesSubstringCaseSensitive() {
        let opts = SearchOptions(useRegex: false, ignoreCase: false)
        XCTAssertFalse(FileSearchService.matches(name: "Report.txt", query: "report", options: opts))
        XCTAssertTrue(FileSearchService.matches(name: "Report.txt", query: "Report", options: opts))
    }

    func testMatchesRegex() {
        let opts = SearchOptions(useRegex: true, ignoreCase: true)
        XCTAssertTrue(FileSearchService.matches(name: "image.png", query: #"\.png$"#, options: opts))
        XCTAssertFalse(FileSearchService.matches(name: "image.jpg", query: #"\.png$"#, options: opts))
    }

    func testInvalidRegexDoesNotMatch() {
        let opts = SearchOptions(useRegex: true)
        XCTAssertFalse(FileSearchService.matches(name: "x", query: "[unclosed", options: opts))
        XCTAssertFalse(FileSearchService.isValidQuery("[unclosed", useRegex: true))
        XCTAssertTrue(FileSearchService.isValidQuery("[unclosed", useRegex: false))
    }

    func testRecursiveSearchFindsNestedFiles() {
        let opts = SearchOptions(ignoreCase: true)
        let results = FileSearchService.search(root: root, query: "report", options: opts)
        let names = Set(results.map(\.lastPathComponent))
        XCTAssertTrue(names.contains("Report.txt"))
        XCTAssertTrue(names.contains("report_final.md"))
        XCTAssertTrue(names.contains("deep_report.txt"))
        XCTAssertFalse(names.contains("notes.txt"))
    }

    func testSearchRespectsLimit() {
        let opts = SearchOptions(ignoreCase: true, limit: 2)
        let results = FileSearchService.search(root: root, query: "report", options: opts)
        XCTAssertEqual(results.count, 2)
    }

    func testSearchCancellation() {
        let opts = SearchOptions(ignoreCase: true)
        let results = FileSearchService.search(root: root, query: "report", options: opts,
                                               isCancelled: { true })
        XCTAssertTrue(results.isEmpty)
    }

    func testEmptyQueryReturnsNothing() {
        let results = FileSearchService.search(root: root, query: "", options: SearchOptions())
        XCTAssertTrue(results.isEmpty)
    }
}
