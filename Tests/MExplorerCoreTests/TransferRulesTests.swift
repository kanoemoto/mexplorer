import XCTest
@testable import MExplorerCore

final class DropOperationTests: XCTestCase {
    func testDefaultIsMoveOnSameVolumeAndCopyAcrossVolumes() {
        XCTAssertEqual(DropOperation.resolve(allSameVolume: true, option: false, command: false), .move)
        XCTAssertEqual(DropOperation.resolve(allSameVolume: false, option: false, command: false), .copy)
    }

    func testOptionForcesCopy() {
        XCTAssertEqual(DropOperation.resolve(allSameVolume: true, option: true, command: false), .copy)
        XCTAssertEqual(DropOperation.resolve(allSameVolume: false, option: true, command: false), .copy)
    }

    func testCommandForcesMove() {
        XCTAssertEqual(DropOperation.resolve(allSameVolume: false, option: false, command: true), .move)
        XCTAssertEqual(DropOperation.resolve(allSameVolume: true, option: false, command: true), .move)
    }

    /// 둘 다 누르면 복사 — 실수로 옮기는 것보다 안전하다.
    func testOptionWinsOverCommand() {
        XCTAssertEqual(DropOperation.resolve(allSameVolume: true, option: true, command: true), .copy)
    }
}

final class TransferQueueTests: XCTestCase {
    private struct Job: Identifiable, Equatable { let id: Int }

    func testFirstJobStartsImmediatelyOthersWait() {
        var queue = TransferQueue<Job>()
        XCTAssertTrue(queue.enqueue(Job(id: 1)), "비어 있으면 바로 시작")
        XCTAssertFalse(queue.enqueue(Job(id: 2)))
        XCTAssertFalse(queue.enqueue(Job(id: 3)))
        XCTAssertEqual(queue.current, Job(id: 1))
        XCTAssertEqual(queue.waiting, [Job(id: 2), Job(id: 3)])
    }

    func testFinishingCurrentPromotesNextInOrder() {
        var queue = TransferQueue<Job>()
        _ = queue.enqueue(Job(id: 1)); _ = queue.enqueue(Job(id: 2)); _ = queue.enqueue(Job(id: 3))
        XCTAssertEqual(queue.finishCurrent(), Job(id: 2))
        XCTAssertEqual(queue.current, Job(id: 2))
        XCTAssertEqual(queue.waiting, [Job(id: 3)])
        XCTAssertEqual(queue.finishCurrent(), Job(id: 3))
        XCTAssertNil(queue.finishCurrent(), "마지막이 끝나면 빈다")
        XCTAssertNil(queue.current)
        XCTAssertTrue(queue.enqueue(Job(id: 4)), "비면 다시 바로 시작")
    }

    /// 대기 중인 것만 뺄 수 있다. 실행 중인 작업은 취소(TransferControl)로 끝낸다.
    func testRemoveTakesOnlyWaitingJobs() {
        var queue = TransferQueue<Job>()
        _ = queue.enqueue(Job(id: 1)); _ = queue.enqueue(Job(id: 2)); _ = queue.enqueue(Job(id: 3))
        queue.remove(id: 2)
        XCTAssertEqual(queue.waiting, [Job(id: 3)])
        queue.remove(id: 1)
        XCTAssertEqual(queue.current, Job(id: 1))
    }
}

final class TransferFailureTests: XCTestCase {
    func testOutOfSpaceAndReadOnlyAreFatal() {
        XCTAssertTrue(TransferFailure.isFatal(POSIXError(.ENOSPC), destinationExists: true))
        XCTAssertTrue(TransferFailure.isFatal(POSIXError(.EROFS), destinationExists: true))
        XCTAssertTrue(TransferFailure.isFatal(CocoaError(.fileWriteOutOfSpace), destinationExists: true))
        XCTAssertTrue(TransferFailure.isFatal(CocoaError(.fileWriteVolumeReadOnly), destinationExists: true))
    }

    /// FileManager는 POSIX 오류를 Cocoa 오류의 underlying으로 감싸 던진다.
    func testWrappedPOSIXErrorIsUnwrapped() {
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileWriteUnknown.rawValue,
                              userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC) as NSError])
        XCTAssertTrue(TransferFailure.isFatal(wrapped, destinationExists: true))
    }

    /// 대상 폴더가 사라졌으면(볼륨 꺼냄 등) 나머지도 모두 실패한다.
    func testVanishedDestinationIsFatal() {
        XCTAssertTrue(TransferFailure.isFatal(CocoaError(.fileNoSuchFile), destinationExists: false))
    }

    /// 원본 하나를 못 읽는 것은 그 항목만의 문제다.
    func testPerItemErrorsAreNotFatal() {
        XCTAssertFalse(TransferFailure.isFatal(CocoaError(.fileReadNoPermission), destinationExists: true))
        XCTAssertFalse(TransferFailure.isFatal(CocoaError(.fileNoSuchFile), destinationExists: true))
        XCTAssertFalse(TransferFailure.isFatal(POSIXError(.EACCES), destinationExists: true))
    }
}
