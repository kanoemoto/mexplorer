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

    func testExcludedFolderIsSkipped() throws {
        let heavy = root.appendingPathComponent("node_modules")
        try FileManager.default.createDirectory(at: heavy, withIntermediateDirectories: true)
        try "z".write(to: heavy.appendingPathComponent("vendor_report.txt"),
                      atomically: true, encoding: .utf8)

        let excluding = SearchOptions(excludedFolderNames: ["node_modules"])
        let names = Set(FileSearchService.search(root: root, query: "report", options: excluding)
            .map(\.lastPathComponent))
        XCTAssertFalse(names.contains("vendor_report.txt"))
        XCTAssertTrue(names.contains("deep_report.txt"), "다른 하위 폴더는 그대로 탐색해야 한다")

        let including = SearchOptions(excludedFolderNames: [])
        let allNames = Set(FileSearchService.search(root: root, query: "report", options: including)
            .map(\.lastPathComponent))
        XCTAssertTrue(allNames.contains("vendor_report.txt"))
    }

    func testStreamDeliversAllResultsInBatches() {
        let opts = SearchOptions(ignoreCase: true, excludedFolderNames: [])
        var batches: [[URL]] = []
        FileSearchService.stream(root: root, query: "report", options: opts, batchSize: 1) {
            batches.append($0)
        }
        XCTAssertGreaterThan(batches.count, 1, "batchSize 1이면 여러 번 나뉘어 와야 한다")
        XCTAssertTrue(batches.allSatisfy { !$0.isEmpty }, "빈 배치는 보내지 않는다")
        let streamed = batches.flatMap { $0 }
        XCTAssertEqual(streamed, FileSearchService.search(root: root, query: "report", options: opts))
    }

    func testStreamStopsAtLimit() {
        let opts = SearchOptions(ignoreCase: true, limit: 2, excludedFolderNames: [])
        var total = 0
        FileSearchService.stream(root: root, query: "report", options: opts, batchSize: 1) {
            total += $0.count
        }
        XCTAssertEqual(total, 2)
    }

    func testParseAndFormatExcludedFolders() {
        let parsed = SearchOptions.parseExcludedFolders(" node_modules , Pods ,, DerivedData ")
        XCTAssertEqual(parsed, ["node_modules", "Pods", "DerivedData"])
        XCTAssertTrue(SearchOptions.parseExcludedFolders("   ").isEmpty)
        XCTAssertEqual(SearchOptions.formatExcludedFolders(["Pods", "node_modules"]),
                       "node_modules, Pods", "표시는 항상 같은 순서여야 한다")
    }

    func testLibraryCacheExclusionStillApplies() {
        let opts = SearchOptions(excludeLibraryCache: true, excludedFolderNames: [])
        XCTAssertTrue(opts.allExcludedFolderNames.contains("Caches"))
        let off = SearchOptions(excludeLibraryCache: false, excludedFolderNames: [])
        XCTAssertFalse(off.allExcludedFolderNames.contains("Caches"))
    }

    func testEmptyQueryReturnsNothing() {
        let results = FileSearchService.search(root: root, query: "", options: SearchOptions())
        XCTAssertTrue(results.isEmpty)
    }
}
