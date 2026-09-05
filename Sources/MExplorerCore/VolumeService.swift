import Foundation

public struct VolumeItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let isRemovable: Bool
    /// 남은 용량(바이트). 읽지 못하면 nil.
    public let availableCapacity: Int64?
    public var id: URL { url }

    /// 소수점 없는 용량 표기 (예: "252 GB")
    public var availableText: String? {
        guard let bytes = availableCapacity else { return nil }
        let units = ["bytes", "KB", "MB", "GB", "TB", "PB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1000, index < units.count - 1 {
            value /= 1000
            index += 1
        }
        return "\(Int(value.rounded())) \(units[index])"
    }
}

public enum VolumeService {
    public static func mountedVolumes() -> [VolumeItem] {
        let keys: [URLResourceKey] = [
            .volumeNameKey, .volumeIsRemovableKey, .volumeIsBrowsableKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) ?? []
        return urls.compactMap { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.volumeIsBrowsable ?? true else { return nil }
            return VolumeItem(
                url: url,
                name: values?.volumeName ?? url.lastPathComponent,
                isRemovable: values?.volumeIsRemovable ?? false,
                availableCapacity: values?.volumeAvailableCapacityForImportantUsage
            )
        }
    }

    /// 경로가 볼륨 루트일 때 볼륨 이름 (아니면 nil). "/" → "Macintosh HD" 등.
    public static func volumeName(forRoot url: URL) -> String? {
        let path = url.standardizedFileURL.path
        if path == "/" {
            return FileManager.default.displayName(atPath: "/")
        }
        if path.hasPrefix("/Volumes/"),
           path.components(separatedBy: "/").count == 3 {
            return FileManager.default.displayName(atPath: path)
        }
        return nil
    }
}
