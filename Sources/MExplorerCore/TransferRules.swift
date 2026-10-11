import Foundation

/// 드롭이 복사인지 이동인지. Finder와 같은 규칙이다.
public enum DropOperation: Sendable, Equatable {
    case copy
    case move

    /// - ⌥: 항상 복사, ⌘: 항상 이동. 둘 다면 복사 — 실수로 옮기는 것보다 안전하다.
    /// - 수식키가 없으면 같은 볼륨은 이동, 다른 볼륨은 복사.
    ///   원본이 여러 볼륨에 섞여 있으면 **전부** 같은 볼륨일 때만 이동이다(`allSameVolume`).
    public static func resolve(allSameVolume: Bool, option: Bool, command: Bool) -> DropOperation {
        if option { return .copy }
        if command { return .move }
        return allSameVolume ? .move : .copy
    }
}

/// 이동·복사 작업 대기열. 한 번에 하나만 실행하고 나머지는 순서대로 기다린다.
/// 같은 디스크를 두고 작업끼리 경합하지 않아 전체로는 더 빠르다.
public struct TransferQueue<Job: Identifiable> {
    public private(set) var current: Job?
    public private(set) var waiting: [Job] = []

    public init() {}

    /// 작업을 넣는다. 비어 있었으면 바로 현재 작업이 되고 true — 호출한 쪽이 시작해야 한다.
    public mutating func enqueue(_ job: Job) -> Bool {
        guard current == nil else {
            waiting.append(job)
            return false
        }
        current = job
        return true
    }

    /// 현재 작업이 끝났다. 다음 작업이 있으면 현재로 올리고 돌려준다(호출한 쪽이 시작한다).
    public mutating func finishCurrent() -> Job? {
        current = waiting.isEmpty ? nil : waiting.removeFirst()
        return current
    }

    /// 대기 중인 작업을 뺀다. 실행 중인 작업은 여기서 빼지 않는다 — 그건 취소로 끝낸다.
    public mutating func remove(id: Job.ID) {
        waiting.removeAll { $0.id == id }
    }
}

/// 작업 중 오류가 나머지 항목에도 똑같이 걸릴지. 그렇다면 계속해 봐야 같은 실패만 쌓인다.
public enum TransferFailure {
    public static func isFatal(_ error: Error, destinationExists: Bool) -> Bool {
        // 대상 폴더가 사라졌다(볼륨 꺼냄 등) — 무엇을 옮겨도 실패한다.
        if !destinationExists { return true }
        var current: NSError? = error as NSError
        while let e = current {
            if e.domain == NSPOSIXErrorDomain,
               [ENOSPC, EDQUOT, EROFS].contains(Int32(e.code)) { return true }
            if e.domain == NSCocoaErrorDomain,
               [CocoaError.fileWriteOutOfSpace.rawValue,
                CocoaError.fileWriteVolumeReadOnly.rawValue].contains(e.code) { return true }
            current = e.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }
}
