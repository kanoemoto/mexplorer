import XCTest
@testable import MExplorerCore

final class TagServiceTests: XCTestCase {
    var file: URL!

    override func setUpWithError() throws {
        file = FileManager.default.temporaryDirectory
            .appendingPathComponent("TagTests-\(UUID().uuidString).txt")
        try "x".write(to: file, atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: file)
    }

    func testToggleTagOnAndOff() throws {
        XCTAssertEqual(TagService.tags(of: file), [])

        try TagService.toggleTag("Red", on: file)
        XCTAssertEqual(TagService.tags(of: file), ["Red"])

        try TagService.toggleTag("Blue", on: file)
        XCTAssertEqual(Set(TagService.tags(of: file)), ["Red", "Blue"])

        try TagService.toggleTag("Red", on: file)
        XCTAssertEqual(TagService.tags(of: file), ["Blue"])
    }

    func testColorNameMapping() {
        XCTAssertEqual(TagService.colorName(for: "Red"), "red")
        XCTAssertEqual(TagService.colorName(for: "빨강"), "red")
        XCTAssertEqual(TagService.colorName(for: "レッド"), "red")
        XCTAssertEqual(TagService.colorName(for: "Unknown"), "gray")
    }
}
