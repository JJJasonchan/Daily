import Foundation

struct TodayCompletionFeedback {
    enum Phase: Equatable { case awaitingSave, playing, drawing, bouncing, leaving }

    struct Entry: Equatable {
        let commandID: UUID
        let phase: Phase
    }

    private(set) var entries: [UUID: Entry] = [:]

    mutating func submit(taskID: UUID, commandID: UUID, targetCompletion: Bool, canAnimate: Bool) {
        entries[taskID] = targetCompletion && canAnimate
            ? Entry(commandID: commandID, phase: .awaitingSave) : nil
    }

    mutating func resolve(taskID: UUID, commandID: UUID, didSave: Bool, stillCompleted: Bool) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .awaitingSave) else { return }
        entries[taskID] = didSave && stillCompleted
            ? Entry(commandID: commandID, phase: .playing) : nil
    }

    mutating func start(taskID: UUID, commandID: UUID) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .playing) else { return }
        entries[taskID] = Entry(commandID: commandID, phase: .drawing)
    }

    mutating func beginBounce(taskID: UUID, commandID: UUID) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .drawing) else { return }
        entries[taskID] = Entry(commandID: commandID, phase: .bouncing)
    }

    mutating func beginExit(taskID: UUID, commandID: UUID) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .bouncing) else { return }
        entries[taskID] = Entry(commandID: commandID, phase: .leaving)
    }

    mutating func finish(taskID: UUID, commandID: UUID) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .leaving) else { return }
        entries[taskID] = nil
    }

    mutating func finishIfNotStarted(taskID: UUID, commandID: UUID) {
        guard entries[taskID] == Entry(commandID: commandID, phase: .playing) else { return }
        entries[taskID] = nil
    }

    mutating func cancel(taskID: UUID) {
        entries[taskID] = nil
    }

    mutating func retainOnly(taskIDs: Set<UUID>) {
        entries = entries.filter { taskIDs.contains($0.key) }
    }
}
