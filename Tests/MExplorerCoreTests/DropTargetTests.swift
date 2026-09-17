import XCTest
@testable import MExplorerCore

final class DropTargetTests: XCTestCase {
    private func url(_ path: String) -> URL { URL(fileURLWithPath: path) }

    /// 정상: 다른 폴더의 파일을 대상 폴더로
    func testAcceptsSourcesFromAnotherFolder() {
        XCTAssertTrue(DropTarget.isValid(sources: [url("/a/b/one.txt"), url("/a/b/two.txt")],
                                         destination: url("/x/y")))
    }

    /// 자기 자신 위에 놓는 것은 의미가 없다
    func testRejectsSourceEqualToDestination() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/a/b")], destination: url("/a/b")))
    }

    /// 여러 개 중 하나라도 대상 자신이면 거부한다
    func testRejectsWhenAnySourceEqualsDestination() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/x/one.txt"), url("/a/b")],
                                          destination: url("/a/b")))
    }

    /// 자기 하위 폴더로는 옮길 수 없다
    func testRejectsDestinationInsideSource() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/a/b")], destination: url("/a/b/c/d")))
    }

    /// 이름만 겹치는 형제 폴더는 "안쪽"이 아니다 (/a/b 와 /a/bc)
    func testAcceptsSiblingWithSharedNamePrefix() {
        XCTAssertTrue(DropTarget.isValid(sources: [url("/a/b")], destination: url("/a/bc")))
    }

    /// 이미 그 폴더에 있는 것만 끌어온 경우
    func testRejectsWhenEverySourceAlreadyInDestination() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/a/b/one.txt"), url("/a/b/two.txt")],
                                          destination: url("/a/b")))
    }

    /// 일부만 이미 그 폴더에 있으면 나머지는 옮길 수 있으므로 유효하다
    func testAcceptsWhenOnlySomeSourcesAlreadyInDestination() {
        XCTAssertTrue(DropTarget.isValid(sources: [url("/a/b/one.txt"), url("/x/two.txt")],
                                         destination: url("/a/b")))
    }

    /// 루트는 접두사 비교에서 슬래시가 겹친다("/" + "/") — 그래도 안쪽으로 판정해야 한다
    func testRejectsDestinationInsideRoot() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/")], destination: url("/a")))
    }

    /// 끌어온 것이 없으면 유효하지 않다
    func testRejectsEmptySources() {
        XCTAssertFalse(DropTarget.isValid(sources: [], destination: url("/a/b")))
    }

    /// 경로 끝 슬래시·`.`/`..` 같은 표기 차이는 정규화 후 비교한다
    func testNormalizesPathsBeforeComparing() {
        XCTAssertFalse(DropTarget.isValid(sources: [url("/a/b/")], destination: url("/a/./b")))
        XCTAssertFalse(DropTarget.isValid(sources: [url("/a/b/c/..")], destination: url("/a/b")))
    }
}
