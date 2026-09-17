import Foundation

/// 드롭이 의미 있는 조합인지 판정한다. 목록의 `validateDrop`(폴더 행 위)과
/// `AppModel.drop(urls:destination:)`이 같은 규칙을 쓰도록 Core에 둔다.
public enum DropTarget {
    /// 이 조합으로 놓는 것이 의미가 있는가.
    ///
    /// 거부하는 경우:
    /// - 끌어온 것이 없다
    /// - 끌어온 것 중 하나가 대상 자신이다 (자기 위에 놓기)
    /// - 대상이 끌어온 폴더 **안쪽**이다 (자기 하위로 옮기기)
    /// - 끌어온 것이 **전부** 이미 그 폴더에 있다
    ///
    /// 일부만 이미 그 폴더에 있는 경우는 유효하다 — 나머지는 실제로 옮겨진다.
    public static func isValid(sources: [URL], destination: URL) -> Bool {
        guard !sources.isEmpty else { return false }
        let target = normalized(destination)
        let paths = sources.map(normalized)

        // 자기 자신 위, 또는 자기 하위 폴더 안쪽
        for path in paths {
            if path == target { return false }
            // 접두사 비교에 "/"를 붙여 형제 이름(/a/b 와 /a/bc)이 걸리지 않게 한다.
            // 루트는 이미 "/"로 끝나므로 덧붙이지 않는다.
            let prefix = path == "/" ? "/" : path + "/"
            if target.hasPrefix(prefix) { return false }
        }
        // 전부 이미 그 폴더에 있으면 할 일이 없다
        if paths.allSatisfy({ parent(of: $0) == target }) { return false }
        return true
    }

    /// 표기 차이(끝 슬래시, `.`/`..`)를 없앤 경로. 루트("/")는 빈 문자열이 되지 않게 남긴다.
    private static func normalized(_ url: URL) -> String {
        let path = url.standardizedFileURL.path
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func parent(of path: String) -> String {
        normalized(URL(fileURLWithPath: path).deletingLastPathComponent())
    }
}
