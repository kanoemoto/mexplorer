import Foundation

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

    @discardableResult
    public static func copy(items: [URL], to directory: URL) throws -> [URL] {
        var results: [URL] = []
        for source in items {
            let destination = uniqueDestination(for: source.lastPathComponent, in: directory)
            try FileManager.default.copyItem(at: source, to: destination)
            results.append(destination)
        }
        return results
    }

    @discardableResult
    public static func move(items: [URL], to directory: URL) throws -> [URL] {
        var results: [URL] = []
        for source in items {
            guard source.deletingLastPathComponent().standardizedFileURL
                    != directory.standardizedFileURL else { continue }
            let destination = uniqueDestination(for: source.lastPathComponent, in: directory)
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

    @discardableResult
    public static func rename(_ url: URL, to newName: String) throws -> URL {
        let destination = url.deletingLastPathComponent().appendingPathComponent(newName)
        guard destination != url else { return url }
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }
}
