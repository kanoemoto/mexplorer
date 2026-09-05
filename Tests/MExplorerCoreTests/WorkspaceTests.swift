import XCTest
@testable import MExplorerCore

final class WorkspaceTests: XCTestCase {
    func testEncodeDecodeRoundTrip() {
        let items = [
            Workspace(name: "Work", leftPath: "/a", rightPath: "/b", showPreview: true),
            Workspace(name: "Media", leftPath: "/c", rightPath: "/d", showPreview: false),
        ]
        let decoded = WorkspaceCodec.decode(WorkspaceCodec.encode(items))
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].name, "Work")
        XCTAssertEqual(decoded[1].leftPath, "/c")
        XCTAssertFalse(decoded[1].showPreview)
    }

    func testDecodeNilAndGarbage() {
        XCTAssertTrue(WorkspaceCodec.decode(nil).isEmpty)
        XCTAssertTrue(WorkspaceCodec.decode(Data([0x00, 0x01])).isEmpty)
    }

    func testUniqueName() {
        XCTAssertEqual(WorkspaceCodec.uniqueName("A", existing: []), "A")
        XCTAssertEqual(WorkspaceCodec.uniqueName("A", existing: ["A"]), "A 2")
        XCTAssertEqual(WorkspaceCodec.uniqueName("A", existing: ["A", "A 2"]), "A 3")
        XCTAssertEqual(WorkspaceCodec.uniqueName("  ", existing: []), "Workspace")
    }
}
