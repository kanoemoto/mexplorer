import Foundation

public struct TagInfo: Identifiable, Hashable, Sendable {
    public let name: String
    /// "red" | "orange" | "yellow" | "green" | "blue" | "purple" | "gray"
    public let colorName: String
    public var id: String { name }

    public init(name: String, colorName: String) {
        self.name = name
        self.colorName = colorName
    }
}

public enum TagService {
    /// Finder의 즐겨찾는 태그 목록. 읽지 못하면 표준 7색 태그로 대체.
    public static func finderTags() -> [TagInfo] {
        let fallback = ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]
        let stored = CFPreferencesCopyAppValue(
            "FavoriteTagNames" as CFString,
            "com.apple.finder" as CFString
        ) as? [String]
        let names = (stored?.filter { !$0.isEmpty }).flatMap { $0.isEmpty ? nil : $0 } ?? fallback
        return names.map { TagInfo(name: $0, colorName: colorName(for: $0)) }
    }

    static func colorName(for tag: String) -> String {
        let mapping: [String: String] = [
            "red": "red", "빨강": "red", "レッド": "red",
            "orange": "orange", "주황": "orange", "オレンジ": "orange",
            "yellow": "yellow", "노랑": "yellow", "イエロー": "yellow",
            "green": "green", "초록": "green", "グリーン": "green",
            "blue": "blue", "파랑": "blue", "ブルー": "blue",
            "purple": "purple", "보라": "purple", "パープル": "purple",
            "gray": "gray", "grey": "gray", "회색": "gray", "グレイ": "gray",
        ]
        return mapping[tag.lowercased()] ?? "gray"
    }

    /// 파일에 붙은 Finder 태그 목록
    public static func tags(of url: URL) -> [String] {
        (try? url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? []
    }

    /// 파일의 태그를 켜거나 끈다
    public static func toggleTag(_ tag: String, on url: URL) throws {
        var current = tags(of: url)
        if let index = current.firstIndex(of: tag) {
            current.remove(at: index)
        } else {
            current.append(tag)
        }
        try (url as NSURL).setResourceValue(current as NSArray, forKey: .tagNamesKey)
    }

    /// Spotlight로 태그가 붙은 파일 검색. 메인 스레드에서 호출.
    @MainActor
    public static func search(tag: String, limit: Int = 500) async -> [URL] {
        await TagQueryRunner(limit: limit).run(tag: tag)
    }
}

@MainActor
private final class TagQueryRunner: NSObject {
    private let query = NSMetadataQuery()
    private let limit: Int
    private var continuation: CheckedContinuation<[URL], Never>?

    init(limit: Int) {
        self.limit = limit
    }

    func run(tag: String) async -> [URL] {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            query.predicate = NSPredicate(format: "kMDItemUserTags == %@", tag)
            query.searchScopes = [NSMetadataQueryLocalComputerScope]
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(gatheringFinished),
                name: .NSMetadataQueryDidFinishGathering,
                object: query
            )
            query.start()
        }
    }

    @objc private func gatheringFinished() {
        query.disableUpdates()
        query.stop()
        NotificationCenter.default.removeObserver(self)
        let count = min(query.resultCount, limit)
        let urls: [URL] = (0..<count).compactMap { index in
            guard let item = query.result(at: index) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String
            else { return nil }
            return URL(fileURLWithPath: path)
        }
        continuation?.resume(returning: urls)
        continuation = nil
    }
}
