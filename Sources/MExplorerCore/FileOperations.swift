import Foundation

/// 대상 폴더에 같은 이름이 이미 있을 때의 처리 방식.
/// 복제·새 폴더·압축 등 "항상 새로 만드는" 작업은 이 정책을 쓰지 않고 늘 이름을 유일화한다.
public enum ConflictResolution: String, Sendable, CaseIterable {
    /// 지금까지의 동작: "이름 2.ext"로 둘 다 남긴다
    case keepBoth
    /// 기존 항목을 휴지통으로 보내고 덮어쓴다
    case replace
    /// 해당 항목을 건너뛴다
    case skip
}

public enum FileOperations {
    /// 대상 디렉토리에 같은 이름이 있으면 "이름 2.ext", "이름 3.ext"… 로 유일화.
    public static func uniqueDestination(for name: String, in directory: URL) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(name)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }

        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var counter = 2
        repeat {
            let newName = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            candidate = directory.appendingPathComponent(newName)
            counter += 1
        } while fm.fileExists(atPath: candidate.path)
        return candidate
    }

    /// 대상 폴더에서 이름이 겹치는 원본들 (덮어쓰기 확인용 사전 점검)
    public static func conflicts(for items: [URL], in directory: URL) -> [URL] {
        let fm = FileManager.default
        return items.filter { source in
            source.deletingLastPathComponent().standardizedFileURL
                != directory.standardizedFileURL
                && fm.fileExists(atPath: directory.appendingPathComponent(
                    source.lastPathComponent).path)
        }
    }

    /// 정책에 따라 실제로 쓸 목적지를 정한다. nil이면 그 항목은 건너뛴다.
    /// .replace일 때는 여기서 기존 항목을 치운다(휴지통 우선, 안 되면 삭제).
    public static func resolveDestination(for source: URL, in directory: URL,
                                          resolution: ConflictResolution) throws -> URL? {
        let fm = FileManager.default
        let destination = directory.appendingPathComponent(source.lastPathComponent)
        guard fm.fileExists(atPath: destination.path) else { return destination }
        switch resolution {
        case .keepBoth:
            return uniqueDestination(for: source.lastPathComponent, in: directory)
        case .skip:
            return nil
        case .replace:
            // 같은 볼륨 이동은 대상이 있으면 아예 실패하므로 먼저 비워야 한다.
            // 되돌릴 수 있도록 삭제보다 휴지통을 먼저 시도한다.
            do {
                try fm.trashItem(at: destination, resultingItemURL: nil)
            } catch {
                try fm.removeItem(at: destination)
            }
            return destination
        }
    }

    @discardableResult
    public static func copy(items: [URL], to directory: URL,
                            resolution: ConflictResolution = .keepBoth) throws -> [URL] {
        var results: [URL] = []
        for source in items {
            guard let destination = try resolveDestination(for: source, in: directory,
                                                           resolution: resolution) else { continue }
            try FileManager.default.copyItem(at: source, to: destination)
            results.append(destination)
        }
        return results
    }

    @discardableResult
    public static func move(items: [URL], to directory: URL,
                            resolution: ConflictResolution = .keepBoth) throws -> [URL] {
        var results: [URL] = []
        for source in items {
            guard source.deletingLastPathComponent().standardizedFileURL
                    != directory.standardizedFileURL else { continue }
            guard let destination = try resolveDestination(for: source, in: directory,
                                                           resolution: resolution) else { continue }
            try FileManager.default.moveItem(at: source, to: destination)
            results.append(destination)
        }
        return results
    }

    public static func trash(items: [URL]) throws {
        for url in items {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }

    @discardableResult
    public static func newFolder(named name: String, in directory: URL) throws -> URL {
        let destination = uniqueDestination(for: name, in: directory)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        return destination
    }

    @discardableResult
    public static func newFile(named name: String, in directory: URL) throws -> URL {
        let destination = uniqueDestination(for: name, in: directory)
        guard FileManager.default.createFile(atPath: destination.path, contents: Data()) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return destination
    }

    /// 같은 폴더에 복제 (이름은 " 2" 식으로 유일화)
    @discardableResult
    public static func duplicate(items: [URL]) throws -> [URL] {
        var results: [URL] = []
        for source in items {
            let directory = source.deletingLastPathComponent()
            let destination = uniqueDestination(for: source.lastPathComponent, in: directory)
            try FileManager.default.copyItem(at: source, to: destination)
            results.append(destination)
        }
        return results
    }

    /// zip으로 압축. 항목이 하나면 "이름.zip", 여러 개면 "Archive.zip".
    /// 모든 항목이 같은 부모 폴더에 있다고 가정한다(패인 선택 항목).
    @discardableResult
    public static func compress(items: [URL], in directory: URL) throws -> URL {
        guard let first = items.first else { throw CocoaError(.fileNoSuchFile) }
        let baseName = items.count == 1
            ? first.deletingPathExtension().lastPathComponent
            : "Archive"
        let destination = uniqueDestination(for: baseName + ".zip", in: directory)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = first.deletingLastPathComponent()
        process.arguments = ["-r", "-q", destination.path] + items.map(\.lastPathComponent)
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        return destination
    }

    /// Finder 스타일 가상본(alias) 파일 생성
    @discardableResult
    public static func makeAlias(for source: URL, in directory: URL) throws -> URL {
        let destination = uniqueDestination(for: source.lastPathComponent + " alias", in: directory)
        let data = try source.bookmarkData(
            options: .suitableForBookmarkFile,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        try URL.writeBookmarkData(data, to: destination)
        return destination
    }

    @discardableResult
    public static func rename(_ url: URL, to newName: String) throws -> URL {
        let destination = url.deletingLastPathComponent().appendingPathComponent(newName)
        guard destination != url else { return url }
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }
}
