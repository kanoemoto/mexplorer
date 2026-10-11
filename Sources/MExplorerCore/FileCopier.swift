import Foundation

/// copyfile(3)로 복사하면서 바이트 단위 진행을 알린다.
/// FileManager.copyItem과 달리 큰 파일 하나를 복사하는 동안에도 진행이 갱신되고,
/// 폴더를 넘기면 내부 파일마다 이어서 누적된다. 메타데이터·xattr는 copyfile이 보존한다.
public enum FileCopier {
    /// 진행 보고 콜백의 기본 간격. copyfile은 1MiB마다 알려 오므로 그보다 성기게 잡는다.
    public static let defaultProgressStep: Int64 = 4 << 20

    /// - Parameters:
    ///   - progressStep: 이만큼 복사될 때마다 onProgress를 부른다.
    ///   - shouldCancel: true를 돌려주면 복사를 멈추고 만들던 대상을 지운 뒤 던진다.
    ///   - onProgress: 지금까지 복사한 누적 바이트. 호출 스레드에서 동기로 불린다.
    public static func copy(from source: URL, to destination: URL,
                            progressStep: Int64 = FileCopier.defaultProgressStep,
                            shouldCancel: () -> Bool = { false },
                            onProgress: (Int64) -> Void = { _ in }) throws {
        try withoutActuallyEscaping(shouldCancel) { cancel in
            try withoutActuallyEscaping(onProgress) { progress in
                try run(source: source, destination: destination,
                        progressStep: max(1, progressStep),
                        shouldCancel: cancel, onProgress: progress)
            }
        }
    }

    /// 폴더 안으로 복사하되 이름 충돌은 정책대로 처리한다. nil이면 건너뛴 것.
    ///
    /// .replace여도 **먼저 임시 이름으로 복사해 성공한 뒤에야** 기존 항목을 치운다.
    /// 먼저 치우면 복사가 중간에 실패했을 때 원본은 휴지통에, 새 복사본은 없는 상태가 된다.
    @discardableResult
    public static func copy(from source: URL, into directory: URL,
                            resolution: ConflictResolution,
                            progressStep: Int64 = FileCopier.defaultProgressStep,
                            shouldCancel: () -> Bool = { false },
                            onProgress: (Int64) -> Void = { _ in }) throws -> URL? {
        let fm = FileManager.default
        let name = source.lastPathComponent
        let finalURL = directory.appendingPathComponent(name)
        let clashes = fm.fileExists(atPath: finalURL.path)

        guard clashes else {
            try copy(from: source, to: finalURL, progressStep: progressStep,
                     shouldCancel: shouldCancel, onProgress: onProgress)
            return finalURL
        }

        switch resolution {
        case .skip:
            return nil
        case .keepBoth:
            let target = FileOperations.uniqueDestination(for: name, in: directory)
            try copy(from: source, to: target, progressStep: progressStep,
                     shouldCancel: shouldCancel, onProgress: onProgress)
            return target
        case .replace:
            let staging = directory.appendingPathComponent(
                ".\(name).mexplorer-\(UUID().uuidString)")
            try copy(from: source, to: staging, progressStep: progressStep,
                     shouldCancel: shouldCancel, onProgress: onProgress)
            do {
                // 되돌릴 수 있도록 삭제보다 휴지통을 먼저 시도한다.
                do {
                    try fm.trashItem(at: finalURL, resultingItemURL: nil)
                } catch {
                    try fm.removeItem(at: finalURL)
                }
                // 자리가 빈 뒤의 같은 폴더 내 이름 변경이라 사실상 실패하지 않는다.
                try fm.moveItem(at: staging, to: finalURL)
            } catch {
                try? fm.removeItem(at: staging)
                throw error
            }
            return finalURL
        }
    }

    /// 복사 한 건의 진행 상태. C 콜백에 컨텍스트 포인터로 넘긴다.
    private final class Context {
        let shouldCancel: () -> Bool
        let onProgress: (Int64) -> Void
        let step: Int64
        /// 끝난 파일들의 합
        var completed: Int64 = 0
        /// 지금 복사 중인 파일에서 복사한 양 (파일이 바뀔 때마다 0으로)
        var current: Int64 = 0
        var lastReported: Int64 = 0
        var cancelled = false
        /// 오류 단계(COPYFILE_ERR)에서 본 errno. copyfile은 콜백이 그만두면 errno를
        /// ECANCELED로 바꿔 버리므로 진짜 원인은 여기에 남겨 둔다.
        var errorCode: Int32 = 0

        init(step: Int64, shouldCancel: @escaping () -> Bool,
             onProgress: @escaping (Int64) -> Void) {
            self.step = step
            self.shouldCancel = shouldCancel
            self.onProgress = onProgress
        }

        func report(force: Bool) {
            let total = completed + current
            guard force || total - lastReported >= step else { return }
            lastReported = total
            onProgress(total)
        }
    }

    private static let callback: copyfile_callback_t = { what, stage, state, _, _, contextPointer in
        guard let contextPointer else { return COPYFILE_CONTINUE }
        let context = Unmanaged<Context>.fromOpaque(contextPointer).takeUnretainedValue()
        if context.shouldCancel() {
            context.cancelled = true
            return COPYFILE_QUIT
        }
        // 오류 단계에서 CONTINUE를 돌려주면 copyfile은 실패한 쓰기를 **다시 시도**한다 —
        // 디스크가 가득 찬 볼륨에서 write → 실패 → 재시도를 끝없이 돌며 멈췄다(실측).
        // 원인을 적어 두고 그만둔다.
        if stage == COPYFILE_ERR {
            context.errorCode = errno
            return COPYFILE_QUIT
        }
        func copiedBytes() -> Int64 {
            var copied: off_t = 0
            copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
            return Int64(copied)
        }
        switch (what, stage) {
        case (COPYFILE_RECURSE_FILE, COPYFILE_START):
            context.current = 0
        case (COPYFILE_COPY_DATA, COPYFILE_PROGRESS):
            context.current = copiedBytes()
            context.report(force: false)
        case (COPYFILE_RECURSE_FILE, COPYFILE_FINISH):
            context.completed += copiedBytes()
            context.current = 0
            context.report(force: true)
        default:
            break
        }
        return COPYFILE_CONTINUE
    }

    private static func run(source: URL, destination: URL, progressStep: Int64,
                            shouldCancel: @escaping () -> Bool,
                            onProgress: @escaping (Int64) -> Void) throws {
        let context = Context(step: progressStep, shouldCancel: shouldCancel, onProgress: onProgress)
        guard let state = copyfile_state_alloc() else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer { copyfile_state_free(state) }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB),
                           unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX),
                           Unmanaged.passUnretained(context).toOpaque())

        // NOFOLLOW: 심볼릭 링크는 따라가지 않고 링크 그대로 복사 (Finder와 같은 동작)
        let flags = copyfile_flags_t(COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW)
        let result = copyfile(source.path, destination.path, state, flags)

        guard result == 0 else {
            let code = context.errorCode != 0 ? context.errorCode : errno
            // 취소했든 실패했든 반쪽짜리 대상을 남기지 않는다.
            try? FileManager.default.removeItem(at: destination)
            if context.cancelled { throw CancellationError() }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [
                NSLocalizedDescriptionKey: String(cString: strerror(code)),
                NSFilePathErrorKey: destination.path,
            ])
        }
        context.report(force: true)
    }
}
