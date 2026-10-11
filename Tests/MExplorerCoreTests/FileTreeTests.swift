import XCTest
@testable import MExplorerCore

final class FileTreeTests: XCTestCase {
    private func url(_ path: String) -> URL { URL(fileURLWithPath: path) }

    private func item(_ path: String, dir: Bool = false) -> FileItem {
        let u = url(path)
        return FileItem(url: u, name: u.lastPathComponent, isDirectory: dir, size: nil,
                        modified: nil, created: nil, kind: "", isHidden: false, isSymlink: false)
    }

    // MARK: - 조상 판정

    func testIsDescendantRequiresPathBoundary() {
        XCTAssertTrue(FileTree.isDescendant(url("/a/b/c"), of: url("/a/b")))
        XCTAssertTrue(FileTree.isDescendant(url("/a/b/c/d"), of: url("/a")))
        XCTAssertFalse(FileTree.isDescendant(url("/a/b"), of: url("/a/b")), "자기 자신은 하위가 아니다")
        XCTAssertFalse(FileTree.isDescendant(url("/a/bc"), of: url("/a/b")), "이름이 겹칠 뿐인 형제")
        XCTAssertFalse(FileTree.isDescendant(url("/a"), of: url("/a/b")))
    }

    // MARK: - 선택에서 하위 빼기

    /// 부모를 휴지통으로 보낸 뒤 자식을 또 보내면 "없음" 오류가 난다 — 자식은 빼야 한다.
    func testRemovingDescendantsKeepsOnlyTopmost() {
        let result = FileTree.removingDescendants([
            url("/r/a/x.txt"), url("/r/a"), url("/r/b.txt"), url("/r/a/sub/y.txt"), url("/r/c/z.txt"),
        ])
        XCTAssertEqual(result, [url("/r/a"), url("/r/b.txt"), url("/r/c/z.txt")], "순서는 유지")
    }

    func testRemovingDescendantsWithoutNestingIsIdentity() {
        let urls = [url("/r/a"), url("/r/b"), url("/r/ab")]
        XCTAssertEqual(FileTree.removingDescendants(urls), urls)
    }

    // MARK: - 접기

    /// 접으면 그 아래에서 펼친 것도 잊는다(Finder: 다시 펼치면 하위는 접혀 있다).
    func testRemovingSubtreeDropsFolderAndDescendants() {
        let expanded: Set = [url("/r/a"), url("/r/a/b"), url("/r/a/b/c"), url("/r/ab"), url("/r/z")]
        XCTAssertEqual(FileTree.removingSubtree(url("/r/a"), from: expanded), [url("/r/ab"), url("/r/z")])
    }

    /// 접은 폴더 안에 있던 선택은 그 폴더로 옮겨 간다. 밖의 선택은 그대로.
    func testSelectionAfterCollapseMovesHiddenItemsToFolder() {
        let selection: Set = [url("/r/a/x"), url("/r/a/b/y"), url("/r/q")]
        XCTAssertEqual(FileTree.selection(selection, afterCollapsing: url("/r/a")), [url("/r/a"), url("/r/q")])
        XCTAssertEqual(FileTree.selection([url("/r/q")], afterCollapsing: url("/r/a")), [url("/r/q")],
                       "안쪽 선택이 없으면 손대지 않는다")
    }

    // MARK: - 보이는 순서

    func testVisibleItemsInterleavesExpandedChildren() {
        let root = [item("/r/a", dir: true), item("/r/b", dir: true), item("/r/f.txt")]
        let children: [URL: [FileItem]] = [
            url("/r/a"): [item("/r/a/sub", dir: true), item("/r/a/1.txt")],
            url("/r/a/sub"): [item("/r/a/sub/2.txt")],
            url("/r/b"): [item("/r/b/3.txt")],   // 캐시에 있어도 펼치지 않았으면 안 보인다
        ]
        let visible = FileTree.visibleItems(root: root, children: children,
                                            expanded: [url("/r/a"), url("/r/a/sub")])
        XCTAssertEqual(visible.map(\.name), ["a", "sub", "2.txt", "1.txt", "b", "f.txt"])
    }

    /// 부모가 접혀 있으면 펼침 기록이 남아 있어도 자식은 안 보인다.
    func testVisibleItemsSkipsExpandedFolderUnderCollapsedParent() {
        let root = [item("/r/a", dir: true)]
        let children: [URL: [FileItem]] = [
            url("/r/a"): [item("/r/a/sub", dir: true)],
            url("/r/a/sub"): [item("/r/a/sub/2.txt")],
        ]
        let visible = FileTree.visibleItems(root: root, children: children, expanded: [url("/r/a/sub")])
        XCTAssertEqual(visible.map(\.name), ["a"])
    }

    // MARK: - 복원 순서

    /// 돌아왔을 때 다시 펼칠 순서: 부모가 먼저. 부모가 기록에 없는 폴더는 버린다.
    func testRestorableExpansionOrdersParentsFirstAndDropsOrphans() {
        let remembered: Set = [url("/r/a/b/c"), url("/r/a"), url("/r/a/b"), url("/r/x/y")]
        let order = FileTree.restorationOrder(remembered, root: url("/r"))
        XCTAssertEqual(order, [url("/r/a"), url("/r/a/b"), url("/r/a/b/c")])
    }
}
