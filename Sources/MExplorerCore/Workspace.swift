import Foundation

/// 저장된 듀얼 패인 레이아웃 (좌/우 경로 + 프리뷰 표시 여부)
public struct Workspace: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var leftPath: String
    public var rightPath: String
    public var showPreview: Bool

    public init(id: UUID = UUID(), name: String, leftPath: String,
                rightPath: String, showPreview: Bool = true) {
        self.id = id
        self.name = name
        self.leftPath = leftPath
        self.rightPath = rightPath
        self.showPreview = showPreview
    }
}

public enum WorkspaceCodec {
    public static func encode(_ workspaces: [Workspace]) -> Data {
        (try? JSONEncoder().encode(workspaces)) ?? Data()
    }

    public static func decode(_ data: Data?) -> [Workspace] {
        guard let data else { return [] }
        return (try? JSONDecoder().decode([Workspace].self, from: data)) ?? []
    }

    /// 기존 이름과 겹치지 않는 유일한 이름 생성 ("이름", "이름 2", …)
    public static func uniqueName(_ base: String, existing: [String]) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespaces)
        let name = trimmed.isEmpty ? "Workspace" : trimmed
        guard existing.contains(name) else { return name }
        var counter = 2
        while existing.contains("\(name) \(counter)") { counter += 1 }
        return "\(name) \(counter)"
    }
}
