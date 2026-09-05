import Foundation

public struct SearchOptions: Sendable {
    public var useRegex: Bool
    public var ignoreCase: Bool
    public var limit: Int
    public var excludeLibraryCache: Bool

    public init(useRegex: Bool = false, ignoreCase: Bool = true,
                limit: Int = 500, excludeLibraryCache: Bool = true) {
        self.useRegex = useRegex
        self.ignoreCase = ignoreCase
        self.limit = limit
        self.excludeLibraryCache = excludeLibraryCache
    }
}

public enum FileSearchService {
    /// 파일명이 질의에 부합하는지 (부분 일치 또는 정규식)
    public static func matches(name: String, query: String, options: SearchOptions) -> Bool {
        guard !query.isEmpty else { return true }
        if options.useRegex {
            let regexOptions: NSRegularExpression.Options = options.ignoreCase ? [.caseInsensitive] : []
            guard let regex = try? NSRegularExpression(pattern: query, options: regexOptions) else {
                return false
            }
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            return regex.firstMatch(in: name, options: [], range: range) != nil
        }
        if options.ignoreCase {
            return name.range(of: query, options: .caseInsensitive) != nil
        }
        return name.contains(query)
    }

    /// 정규식 질의가 유효한지 검사 (UI 유효성 표시용)
    public static func isValidQuery(_ query: String, useRegex: Bool) -> Bool {
        guard useRegex, !query.isEmpty else { return true }
        return (try? NSRegularExpression(pattern: query)) != nil
    }

    /// root 하위를 재귀 탐색해 이름이 일치하는 파일/폴더 URL 반환.
    /// 백그라운드에서 호출하고 isCancelled로 취소 가능.
    public static func search(root: URL, query: String, options: SearchOptions,
                              isCancelled: () -> Bool = { false }) -> [URL] {
        guard !query.isEmpty else { return [] }
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        var results: [URL] = []
        for case let url as URL in enumerator {
            if isCancelled() { break }
            if options.excludeLibraryCache {
                let last = url.lastPathComponent
                if last == "Library" || last == "Caches" || last == "Cache" {
                    enumerator.skipDescendants()
                    continue
                }
            }
            if matches(name: url.lastPathComponent, query: query, options: options) {
                results.append(url)
                if results.count >= options.limit { break }
            }
        }
        return results
    }
}
