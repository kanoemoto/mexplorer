import XCTest
@testable import MExplorerCore

final class NavigationHistoryTests: XCTestCase {
    let a = URL(fileURLWithPath: "/a")
    let b = URL(fileURLWithPath: "/b")
    let c = URL(fileURLWithPath: "/c")

    func testInitialState() {
        let history = NavigationHistory()
        XCTAssertFalse(history.canGoBack)
        XCTAssertFalse(history.canGoForward)
    }

    func testVisitThenBack() {
        var history = NavigationHistory()
        history.visit(from: a) // a → b 이동
        XCTAssertTrue(history.canGoBack)
        XCTAssertEqual(history.goBack(from: b), a)
        XCTAssertTrue(history.canGoForward)
    }

    func testBackThenForward() {
        var history = NavigationHistory()
        history.visit(from: a)
        _ = history.goBack(from: b)
        XCTAssertEqual(history.goForward(from: a), b)
        XCTAssertFalse(history.canGoForward)
        XCTAssertTrue(history.canGoBack)
    }

    func testVisitClearsForward() {
        var history = NavigationHistory()
        history.visit(from: a)      // a → b
        _ = history.goBack(from: b) // b → a (forward: b)
        history.visit(from: a)      // a → c
        XCTAssertFalse(history.canGoForward)
    }

    func testMultipleLevels() {
        var history = NavigationHistory()
        history.visit(from: a) // → b
        history.visit(from: b) // → c
        XCTAssertEqual(history.goBack(from: c), b)
        XCTAssertEqual(history.goBack(from: b), a)
        XCTAssertNil(history.goBack(from: a))
    }
}
