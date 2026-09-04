import Foundation

public struct VolumeItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let isRemovable: Bool
    public var id: URL { url }
}

public enum VolumeService {
    public static func mountedVolumes() -> [VolumeItem] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsRemovableKey, .volumeIsBrowsableKey]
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
                isRemovable: values?.volumeIsRemovable ?? false
            )
        }
    }
}
