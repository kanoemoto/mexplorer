import Foundation

public enum DirectoryLister {
    public static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey, .fileSizeKey, .contentModificationDateKey,
        .creationDateKey, .isHiddenKey, .isSymbolicLinkKey,
        .isAliasFileKey, .localizedTypeDescriptionKey, .isPackageKey,
    ]

    public static func list(_ directory: URL, showHidden: Bool) throws -> [FileItem] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: showHidden ? [] : [.skipsHiddenFiles]
        )
        return urls.map(item(for:))
    }

    public static func item(for url: URL) -> FileItem {
        let values = try? url.resourceValues(forKeys: Set(resourceKeys))
        let isDirectory = values?.isDirectory ?? false
        return FileItem(
            url: url,
            name: url.lastPathComponent,
            isDirectory: isDirectory,
            size: values?.fileSize.map(Int64.init),
            modified: values?.contentModificationDate,
            created: values?.creationDate,
            kind: values?.localizedTypeDescription ?? (isDirectory ? "Folder" : "File"),
            isHidden: values?.isHidden ?? false,
            isSymlink: values?.isSymbolicLink ?? false,
            isAlias: values?.isAliasFile ?? false,
            isPackage: values?.isPackage ?? false
        )
    }

    /// 주어진 비교자로 정렬하되 폴더를 항상 앞에 둔다.
    public static func sorted(_ items: [FileItem],
                              using comparators: [KeyPathComparator<FileItem>],
                              foldersFirst: Bool = true) -> [FileItem] {
        let sorted = items.sorted(using: comparators)
        guard foldersFirst else { return sorted }
        return sorted.filter(\.isDirectory) + sorted.filter { !$0.isDirectory }
    }
}
