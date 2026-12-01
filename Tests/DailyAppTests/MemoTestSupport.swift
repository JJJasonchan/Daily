import Foundation
@testable import DailyCore

@MainActor
final class InMemoryMemoRepository: MemoRepository {
    var storedMemos: [Memo] = []
    var shouldFailReads = false
    private(set) var saveCallCount = 0

    func memos() throws -> [Memo] {
        if shouldFailReads { throw MemoTestError.read }
        return storedMemos.sorted { $0.updatedAt > $1.updatedAt }
    }

    func memo(id: UUID) throws -> Memo? {
        if shouldFailReads { throw MemoTestError.read }
        return storedMemos.first { $0.id == id }
    }

    func insert(_ memo: Memo) {
        storedMemos.append(memo)
    }

    func remove(_ memo: Memo) {
        storedMemos.removeAll { $0.id == memo.id }
    }

    func save() throws {
        saveCallCount += 1
    }
}

enum MemoTestError: Error {
    case read
}
