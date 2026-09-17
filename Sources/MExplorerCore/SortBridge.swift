import Foundation

/// 모델의 `KeyPathComparator`와 AppKit 열 헤더의 정렬 설명자를 잇는다.
///
/// AppKit 타입을 Core에 들이지 않으려고 `NSSortDescriptor` 대신 `(key, ascending)`으로
/// 주고받는다. key는 `PaneColumn.identifier`다. 왕복은 항등이어야 한다(테스트).
public enum SortBridge {
    public static func descriptor(for comparator: KeyPathComparator<FileItem>)
        -> (key: String, ascending: Bool)? {
        guard let column = PaneColumn.matching(comparator) else { return nil }
        return (column.identifier, comparator.order == .forward)
    }

    public static func comparator(key: String, ascending: Bool) -> KeyPathComparator<FileItem>? {
        PaneColumn(identifier: key)?.comparator(ascending: ascending)
    }
}
