import Foundation

/// 패인 목록의 한 행. 디렉토리 나열 시점의 스냅샷.
public struct FileItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let size: Int64?
    public let modified: Date?
    public let created: Date?
    public let kind: String
    public let isHidden: Bool
    public let isSymlink: Bool
    /// Finder 가상본(alias) 또는 심볼릭 링크
    public let isAlias: Bool
    /// `.app`·`.bundle`처럼 폴더지만 하나의 파일로 다루는 것. 목록에서 펼치지 않는다.
    public let isPackage: Bool

    public var id: URL { url }

    public init(url: URL, name: String, isDirectory: Bool, size: Int64?,
                modified: Date?, created: Date?, kind: String,
                isHidden: Bool, isSymlink: Bool, isAlias: Bool = false, isPackage: Bool = false) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.size = size
        self.modified = modified
        self.created = created
        self.kind = kind
        self.isHidden = isHidden
        self.isSymlink = isSymlink
        self.isAlias = isAlias
        self.isPackage = isPackage
    }

    /// 정렬용 (디렉토리는 크기 미표시 → -1)
    public var sizeValue: Int64 { size ?? -1 }
    public var modifiedValue: Date { modified ?? .distantPast }

    public var sizeText: String {
        guard !isDirectory, let size else { return "—" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    public var dateText: String {
        guard let modified else { return "—" }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: modified)
    }
}
