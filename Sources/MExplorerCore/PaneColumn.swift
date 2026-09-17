import Foundation

/// 패인 목록의 열.
///
/// 열 식별자는 `NSTableColumn.identifier`이자 autosave 키다. 이름을 바꾸면 사용자의
/// 열 폭·순서 저장값이 초기화되므로 식별자 문자열은 고정한다.
public enum PaneColumn: String, CaseIterable, Sendable {
    case name, size, modified, kind

    public var identifier: String { rawValue }

    public init?(identifier: String) {
        self.init(rawValue: identifier)
    }

    /// `L()`에 넘길 키. 앱 계층에서 지역화한다.
    public var titleKey: String {
        switch self {
        case .name: "Name"
        case .size: "Size"
        case .modified: "Modified"
        case .kind: "Kind"
        }
    }

    public var defaultWidth: Double {
        switch self {
        case .name: 260
        case .size: 80
        case .modified: 150
        case .kind: 120
        }
    }

    public var minWidth: Double {
        switch self {
        case .name: 120
        case .size: 60
        case .modified: 100
        case .kind: 80
        }
    }

    /// 오른쪽 정렬할 열. 크기만.
    public var isNumeric: Bool { self == .size }

    public var sortKeyPath: PartialKeyPath<FileItem> {
        switch self {
        case .name: \FileItem.name
        case .size: \FileItem.sizeValue
        case .modified: \FileItem.modifiedValue
        case .kind: \FileItem.kind
        }
    }

    public func comparator(ascending: Bool) -> KeyPathComparator<FileItem> {
        let order: SortOrder = ascending ? .forward : .reverse
        switch self {
        case .name: return KeyPathComparator(\FileItem.name, comparator: .localizedStandard, order: order)
        case .size: return KeyPathComparator(\FileItem.sizeValue, order: order)
        case .modified: return KeyPathComparator(\FileItem.modifiedValue, order: order)
        case .kind: return KeyPathComparator(\FileItem.kind, order: order)
        }
    }

    public static func matching(_ comparator: KeyPathComparator<FileItem>) -> PaneColumn? {
        allCases.first { $0.sortKeyPath == comparator.keyPath }
    }
}
