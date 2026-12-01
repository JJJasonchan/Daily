import Foundation
import XCTest
@testable import DailyApp

final class TodayCompletionFeedbackTests: XCTestCase {
    func testOnlyCurrentSavedCompletionPlays() {
        let task = UUID(), old = UUID(), current = UUID()
        var state = TodayCompletionFeedback()
        state.submit(taskID: task, commandID: old, targetCompletion: true, canAnimate: true)
        XCTAssertEqual(state.entries[task]?.phase, .awaitingSave)
        state.resolve(taskID: task, commandID: old, didSave: false, stillCompleted: false)
        XCTAssertNil(state.entries[task])
        state.submit(taskID: task, commandID: old, targetCompletion: true, canAnimate: true)
        state.submit(taskID: task, commandID: current, targetCompletion: true, canAnimate: true)
        state.resolve(taskID: task, commandID: old, didSave: true, stillCompleted: true)
        XCTAssertEqual(state.entries[task]?.phase, .awaitingSave)
        state.resolve(taskID: task, commandID: current, didSave: true, stillCompleted: true)
        state.finish(taskID: task, commandID: old)
        XCTAssertEqual(state.entries[task]?.phase, .playing)
        state.submit(taskID: task, commandID: old, targetCompletion: false, canAnimate: true)
        XCTAssertNil(state.entries[task])
        state.submit(taskID: task, commandID: current, targetCompletion: true, canAnimate: false)
        XCTAssertTrue(state.entries.isEmpty)
    }

    func testRowIsRetainedThroughDrawingBounceAndExit() {
        let task = UUID(), command = UUID()
        var state = TodayCompletionFeedback()
        state.submit(taskID: task, commandID: command, targetCompletion: true, canAnimate: true)
        state.resolve(taskID: task, commandID: command, didSave: true, stillCompleted: true)
        state.start(taskID: task, commandID: command)
        state.finishIfNotStarted(taskID: task, commandID: command)
        XCTAssertEqual(state.entries[task]?.phase, .drawing)
        state.finish(taskID: task, commandID: command)
        XCTAssertEqual(state.entries[task]?.phase, .drawing)
        state.beginBounce(taskID: task, commandID: command)
        XCTAssertEqual(state.entries[task]?.phase, .bouncing)
        state.finish(taskID: task, commandID: command)
        XCTAssertEqual(state.entries[task]?.phase, .bouncing)
        state.beginExit(taskID: task, commandID: command)
        XCTAssertEqual(state.entries[task]?.phase, .leaving)
        state.finish(taskID: task, commandID: command)
        XCTAssertNil(state.entries[task])
    }

    func testSeparateTasksAndRemovalIgnoreLateCallbacks() {
        let first = UUID(), second = UUID(), a = UUID(), b = UUID()
        var state = TodayCompletionFeedback()
        state.submit(taskID: first, commandID: a, targetCompletion: true, canAnimate: true)
        state.submit(taskID: second, commandID: b, targetCompletion: true, canAnimate: true)
        state.resolve(taskID: first, commandID: a, didSave: true, stillCompleted: true)
        state.resolve(taskID: second, commandID: b, didSave: true, stillCompleted: true)
        XCTAssertEqual(state.entries.count, 2)
        state.start(taskID: first, commandID: a)
        state.beginBounce(taskID: first, commandID: a)
        state.beginExit(taskID: first, commandID: a)
        state.finish(taskID: first, commandID: a)
        XCTAssertEqual(state.entries[second]?.phase, .playing)
        state.retainOnly(taskIDs: [])
        state.finish(taskID: second, commandID: b)
        XCTAssertTrue(state.entries.isEmpty)
    }
}
