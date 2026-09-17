import XCTest
@testable import MExplorerCore

final class SortBridgeTests: XCTestCase {
    func testRoundTripForEveryColumnAndDirection() {
        for column in PaneColumn.allCases {
            for ascending in [true, false] {
                let original = column.comparator(ascending: ascending)
                let descriptor = SortBridge.descriptor(for: original)
                XCTAssertEqual(descriptor?.key, column.identifier)
                XCTAssertEqual(descriptor?.ascending, ascending)
                let back = SortBridge.comparator(key: column.identifier, ascending: ascending)
                XCTAssertEqual(back, original, "\(column) \(ascending)")
            }
        }
    }

    func testUnknownKeyReturnsNil() {
        XCTAssertNil(SortBridge.comparator(key: "created", ascending: true))
    }

    func testUnrelatedComparatorReturnsNil() {
        XCTAssertNil(SortBridge.descriptor(for: KeyPathComparator(\FileItem.url.path)))
    }
}
