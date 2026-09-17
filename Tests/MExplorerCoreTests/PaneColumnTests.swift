import XCTest
@testable import MExplorerCore

final class PaneColumnTests: XCTestCase {
    private func item(_ name: String, size: Int64, modified: TimeInterval, kind: String,
                      dir: Bool = false) -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/tmp/\(name)"), name: name, isDirectory: dir,
                 size: size, modified: Date(timeIntervalSince1970: modified), created: nil,
                 kind: kind, isHidden: false, isSymlink: false)
    }

    func testIdentifiersAreUniqueAndRoundTrip() {
        let ids = PaneColumn.allCases.map(\.identifier)
        XCTAssertEqual(Set(ids).count, ids.count)
        for column in PaneColumn.allCases {
            XCTAssertEqual(PaneColumn(identifier: column.identifier), column)
        }
        XCTAssertNil(PaneColumn(identifier: "bogus"))
    }

    func testComparatorSortsByEachColumn() {
        let a = item("b.txt", size: 30, modified: 2, kind: "Text")
        let b = item("a.txt", size: 10, modified: 3, kind: "Image")
        let c = item("c.txt", size: 20, modified: 1, kind: "Audio")
        let items = [a, b, c]

        XCTAssertEqual(items.sorted(using: [PaneColumn.name.comparator(ascending: true)]).map(\.name),
                       ["a.txt", "b.txt", "c.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.size.comparator(ascending: false)]).map(\.name),
                       ["b.txt", "c.txt", "a.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.modified.comparator(ascending: true)]).map(\.name),
                       ["c.txt", "b.txt", "a.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.kind.comparator(ascending: true)]).map(\.name),
                       ["c.txt", "a.txt", "b.txt"])
    }

    func testNameUsesLocalizedStandardOrder() {
        let items = [item("file 10.txt", size: 0, modified: 0, kind: "T"),
                     item("file 2.txt", size: 0, modified: 0, kind: "T")]
        XCTAssertEqual(items.sorted(using: [PaneColumn.name.comparator(ascending: true)]).map(\.name),
                       ["file 2.txt", "file 10.txt"], "Finder처럼 숫자를 자연스럽게 정렬한다")
    }

    func testMatchingFindsColumnOfComparator() {
        for column in PaneColumn.allCases {
            XCTAssertEqual(PaneColumn.matching(column.comparator(ascending: false)), column)
        }
        // FileItem의 모든 Comparable 속성이 이미 열로 사용되므로
        // 비열 comparator에 대한 nil 반환은 별도 테스트 불가
    }

    func testOnlySizeIsNumeric() {
        XCTAssertEqual(PaneColumn.allCases.filter(\.isNumeric), [.size])
    }
}
