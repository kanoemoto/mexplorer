import Foundation

/// 목록의 폴더 펼침(트리)에 관한 순수 규칙. 상태는 앱의 `PaneModel`이 갖고, 판단은 여기서 한다.
public enum FileTree {
    /// `url`이 `ancestor` 아래(자기 자신 제외)에 있는가. 경로 구성요소 단위로 본다 —
    /// 문자열 접두사로 보면 `/a/bc`가 `/a/b`의 하위로 잡힌다.
    public static func isDescendant(_ url: URL, of ancestor: URL) -> Bool {
        let child = url.standardizedFileURL.pathComponents
        let parent = ancestor.standardizedFileURL.pathComponents
        return child.count > parent.count && Array(child.prefix(parent.count)) == parent
    }

    /// 조상이 함께 들어 있는 항목을 뺀다. 순서는 유지한다.
    /// 펼친 폴더와 그 안의 파일을 같이 선택해 휴지통·복사·이동하면, 폴더를 옮긴 뒤 안쪽 파일에서
    /// "없음" 오류가 나거나 두 번 복사된다.
    public static func removingDescendants(_ urls: [URL]) -> [URL] {
        urls.filter { url in !urls.contains { isDescendant(url, of: $0) } }
    }

    /// 펼침 기록에서 `root`와 그 아래를 모두 뺀다. 접을 때·폴더가 사라졌을 때 쓴다.
    /// 다시 펼치면 하위는 접힌 채로 나온다(Finder와 같다).
    public static func removingSubtree(_ root: URL, from expanded: Set<URL>) -> Set<URL> {
        expanded.filter { $0 != root && !isDescendant($0, of: root) }
    }

    /// 폴더를 접은 뒤의 선택. 안에 숨게 된 항목은 빼고, 그런 것이 있었다면 접은 폴더를 선택한다.
    public static func selection(_ selection: Set<URL>, afterCollapsing folder: URL) -> Set<URL> {
        let hidden = selection.filter { isDescendant($0, of: folder) }
        guard !hidden.isEmpty else { return selection }
        return selection.subtracting(hidden).union([folder])
    }

    /// 화면에 보이는 순서로 펼친다: 각 폴더 바로 뒤에 (펼쳤다면) 그 내용이 온다.
    public static func visibleItems(root: [FileItem], children: [URL: [FileItem]],
                                    expanded: Set<URL>) -> [FileItem] {
        var result: [FileItem] = []
        func append(_ items: [FileItem]) {
            for item in items {
                result.append(item)
                if expanded.contains(item.url), let inner = children[item.url] {
                    append(inner)
                }
            }
        }
        append(root)
        return result
    }

    /// 폴더로 돌아왔을 때 기억해 둔 펼침을 다시 적용할 순서. 부모가 먼저 오고,
    /// 부모가 펼쳐지지 않을 폴더(루트 직속도 아니고 부모 기록도 없음)는 버린다.
    /// URL 비교는 경로 구성요소로 한다 — `deletingLastPathComponent()`는 끝에 `/`를 붙여
    /// 같은 폴더라도 `==`가 거짓이 된다.
    public static func restorationOrder(_ remembered: Set<URL>, root: URL) -> [URL] {
        func components(_ url: URL) -> [String] { url.standardizedFileURL.pathComponents }
        let byDepth = remembered.sorted {
            let a = components($0).count, b = components($1).count
            return a != b ? a < b : $0.path < $1.path
        }
        var accepted: Set<[String]> = [components(root)]
        var order: [URL] = []
        for url in byDepth {
            let path = components(url)
            guard accepted.contains(Array(path.dropLast())) else { continue }
            accepted.insert(path)
            order.append(url)
        }
        return order
    }
}
