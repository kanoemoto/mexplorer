import Foundation

public enum PermissionService {
    public struct FolderResult: Identifiable, Sendable {
        public let name: String
        public let granted: Bool
        public var id: String { name }
    }

    static let protectedDirectories: [FileManager.SearchPathDirectory] = [
        .desktopDirectory, .documentDirectory, .downloadsDirectory,
    ]

    /// 보호 폴더(데스크탑·문서·다운로드) 나열을 시도해 macOS TCC 프롬프트를 유발한다.
    /// 각 폴더의 접근 성공 여부를 돌려준다. 프롬프트 응답까지 블록되므로 백그라운드에서 호출할 것.
    public static func requestFolderAccess() -> [FolderResult] {
        let fm = FileManager.default
        return protectedDirectories.compactMap { directory in
            guard let url = fm.urls(for: directory, in: .userDomainMask).first else { return nil }
            let name = fm.displayName(atPath: url.path)
            do {
                _ = try fm.contentsOfDirectory(atPath: url.path)
                return FolderResult(name: name, granted: true)
            } catch {
                return FolderResult(name: name, granted: false)
            }
        }
    }

    /// 전체 디스크 접근(FDA) 여부. TCC 보호 파일을 읽을 수 있는지로 판별하며 프롬프트를 띄우지 않는다.
    public static func hasFullDiskAccess() -> Bool {
        let path = NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db"
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        handle.closeFile()
        return true
    }
}
