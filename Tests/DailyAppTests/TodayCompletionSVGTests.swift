import WebKit
import XCTest
@testable import DailyApp

@MainActor
final class TodayCompletionSVGTests: XCTestCase {
    func testSurfaceTracksOnlyActiveButtonsAsTasksFinish() {
        func button(at y: CGFloat) -> TodayCompletionSVGView.Item {
            .init(taskID: UUID(), commandID: UUID(),
                  frame: CGRect(x: 84, y: y, width: 28, height: 28),
                  idleTint: "gold", completionTint: "green")
        }
        let first = button(at: 120)
        let second = button(at: 186)
        let both = TodayCompletionSVGView.Surface(items: [first, second])
        XCTAssertEqual(both.bounds, first.frame.union(second.frame))
        XCTAssertEqual(both.items.map(\.frame.origin), [.zero, CGPoint(x: 0, y: 66)])

        let single = TodayCompletionSVGView.Surface(items: [second])
        XCTAssertEqual(single.bounds, second.frame)
        XCTAssertEqual(single.items.first?.frame, CGRect(origin: .zero, size: second.frame.size))
        XCTAssertEqual(single.items.first?.commandID, second.commandID)
        XCTAssertEqual(TodayCompletionSVGView.Surface(items: []).bounds.size, CGSize(width: 1, height: 1))
    }

    func testRingFinishesBeforeCheckAndItemsDoNotRestart() async throws {
        let resource = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/DailyApp/Resources/Web/today-completion-feedback.js")
        let script = try String(contentsOf: resource, encoding: .utf8)
        let web = WKWebView()
        let loaded = expectation(description: "SVG page loaded")
        let delegate = NavigationDelegate(loaded)
        web.navigationDelegate = delegate
        web.loadHTMLString(TodayCompletionSVGView.pageHTML(script: script), baseURL: nil)
        await fulfillment(of: [loaded], timeout: 8)
        web.navigationDelegate = nil

        let result = try await web.callAsyncJavaScript("""
            const events = [];
            window.emitCompletion = event => events.push(event);
            let frame;
            window.requestAnimationFrame = callback => { frame = callback; };
            const item = { taskID: "task-a", commandID: "a", x: 0, y: 0, width: 28, height: 28,
                           idleTint: "gold", completionTint };
            const sync = window.dailyCompletionFeedback.sync;
            const node = id => document.querySelector('[data-command-id="' + id + '"]');
            const sample = () => {
                const ring = node("a").querySelector('[data-role="ring"]');
                const check = node("a").querySelector('[data-role="check"]');
                return [Number(ring.getAttribute("stroke-dashoffset")), ring.getAttribute("d"),
                        Number(check.getAttribute("stroke-dashoffset")), check.getAttribute("visibility")];
            };
            sync([item]);
            frame(0); const start = sample();
            frame(90); const middle = sample();
            frame(359); const before = sample();
            const other = { ...item, taskID: "task-b", commandID: "b" };
            sync([{ ...item, x: 42 }, other]);
            frame(360); const closed = sample();
            const moved = Number(node("a").getAttribute("x"));
            frame(430); const drawing = sample();
            frame(640); const drawn = sample();
            frame(699); const finishedEarly = events.filter(event => event.type === "finished").length;
            frame(700);
            sync([item]);
            return [start, middle, before, closed, drawing, drawn, moved, finishedEarly,
                    events.map(event => event.type + ":" + event.commandID), node("b") === null,
                    ["ring", "check"].map(role => getComputedStyle(
                        node("a").querySelector('[data-role="' + role + '"]')
                    ).stroke)];
            """, arguments: ["completionTint": ColorTokens.completionGreenCSS(darkAppearance: false)],
            contentWorld: .page)
        let values = try XCTUnwrap(result as? [Any])
        let start = try XCTUnwrap(values[0] as? [Any])
        let middle = try XCTUnwrap(values[1] as? [Any])
        let before = try XCTUnwrap(values[2] as? [Any])
        let closed = try XCTUnwrap(values[3] as? [Any])
        let drawing = try XCTUnwrap(values[4] as? [Any])
        let drawn = try XCTUnwrap(values[5] as? [Any])
        XCTAssertEqual(try XCTUnwrap(middle[0] as? Double), 0.84375, accuracy: 0.0001)
        XCTAssertNotEqual(start[1] as? String, middle[1] as? String)
        XCTAssertNotEqual(middle[1] as? String, closed[1] as? String)
        XCTAssertEqual(before[2] as? Double, 1)
        XCTAssertEqual(closed[0] as? Double, 0)
        XCTAssertEqual(closed[2] as? Double, 1)
        XCTAssertEqual(closed[3] as? String, "hidden")
        XCTAssertEqual(try XCTUnwrap(drawing[2] as? Double), 0.84375, accuracy: 0.0001)
        XCTAssertEqual(drawn[2] as? Double, 0)
        XCTAssertEqual(values[6] as? Int, 42)
        XCTAssertEqual(values[7] as? Int, 0)
        XCTAssertEqual(values[8] as? [String], ["started:a", "started:b", "finished:a"])
        XCTAssertEqual(values[9] as? Bool, true)
        let strokes = try XCTUnwrap(values[10] as? [String])
        XCTAssertEqual(strokes, ["color(srgb 0.18 0.62 0.38)", "color(srgb 0.18 0.62 0.38)"])
    }
}

@MainActor
private final class NavigationDelegate: NSObject, WKNavigationDelegate {
    let loaded: XCTestExpectation
    init(_ loaded: XCTestExpectation) { self.loaded = loaded }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded.fulfill() }
}
