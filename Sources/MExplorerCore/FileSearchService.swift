import Foundation

public struct SearchOptions: Sendable {
    public var useRegex: Bool
    public var ignoreCase: Bool
    public var limit: Int
    public var excludeLibraryCache: Bool
    /// 탐색에서 통째로 건너뛸 폴더 이름들 (node_modules 등 대형 폴더)
    public var excludedFolderNames: Set<String>

    /// excludeLibraryCache가 켜졌을 때 추가로 건너뛰는 이름들
    public static let libraryCacheFolders: Set<String> = ["Library", "Caches", "Cache"]

    /// 기본 제외 목록. .git/.build는 숨김 파일이라 이미 걸러지지만
    /// 의도를 드러내고 사용자가 편집할 때 기준이 되도록 남겨 둔다.
    public static let defaultExcludedFolders: Set<String> =
        ["node_modules", "DerivedData", "Pods", ".git", ".build"]

    public init(useRegex: Bool = false, ignoreCase: Bool = true,
                limit: Int = 500, excludeLibraryCache: Bool = true,
                excludedFolderNames: Set<String> = SearchOptions.defaultExcludedFolders) {
        self.useRegex = useRegex
        self.ignoreCase = ignoreCase
        self.limit = limit
        self.excludeLibraryCache = excludeLibraryCache
        self.excludedFolderNames = excludedFolderNames
    }

    public var allExcludedFolderNames: Set<String> {
        excludeLibraryCache ? excludedFolderNames.union(Self.libraryCacheFolders) : excludedFolderNames
    }

    /// 설정 화면의 쉼표 구분 입력 → 이름 집합
    public static func parseExcludedFolders(_ text: String) -> Set<String> {
        Set(text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty })
    }

    /// 이름 집합 → 표시용 문자열 (순서 고정)
    public static func formatExcludedFolders(_ names: Set<String>) -> String {
        names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .joined(separator: ", ")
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

    /// root 하위를 재귀 탐색하며 일치 항목을 배치로 흘려보낸다.
    /// 결과를 모으지 않으므로 대형 트리에서도 첫 결과가 바로 보인다.
    /// 백그라운드에서 호출하고 isCancelled로 취소 가능.
    public static func stream(root: URL, query: String, options: SearchOptions,
                              batchSize: Int = 100,
                              batchInterval: TimeInterval = 0.1,
                              isCancelled: () -> Bool = { false },
                              onBatch: ([URL]) -> Void) {
        guard !query.isEmpty else { return }
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return }

        let excluded = options.allExcludedFolderNames
        var pending: [URL] = []
        var found = 0
        var lastFlush = Date()
        var scanned = 0

        func flush() {
            guard !pending.isEmpty else { return }
            onBatch(pending)
            pending.removeAll(keepingCapacity: true)
            lastFlush = Date()
        }

        for case let url as URL in enumerator {
            if isCancelled() { break }
            let name = url.lastPathComponent
            if excluded.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            if matches(name: name, query: query, options: options) {
                pending.append(url)
                found += 1
                if found >= options.limit { break }
            }
            scanned += 1
            // 시각 확인은 자주 할 필요가 없어 256개마다만 본다.
            if pending.count >= batchSize
                || (scanned % 256 == 0 && Date().timeIntervalSince(lastFlush) >= batchInterval) {
                flush()
            }
        }
        flush()
    }

    /// root 하위를 재귀 탐색해 이름이 일치하는 파일/폴더 URL 반환.
    public static func search(root: URL, query: String, options: SearchOptions,
                              isCancelled: () -> Bool = { false }) -> [URL] {
        var results: [URL] = []
        stream(root: root, query: query, options: options, isCancelled: isCancelled) {
            results.append(contentsOf: $0)
        }
        return results
    }
}
