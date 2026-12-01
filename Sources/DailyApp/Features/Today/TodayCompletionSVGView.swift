import SwiftUI
import WebKit

struct TodayCompletionSVGView: NSViewRepresentable {
    struct Item: Equatable {
        let taskID: UUID
        let commandID: UUID
        let frame: CGRect
        let idleTint: String
        let completionTint: String

        var arguments: [String: Any] {
            [
                "taskID": taskID.uuidString, "commandID": commandID.uuidString,
                "x": Double(frame.minX), "y": Double(frame.minY),
                "width": Double(frame.width), "height": Double(frame.height),
                "idleTint": idleTint, "completionTint": completionTint
            ]
        }
    }

    struct Surface {
        let bounds: CGRect
        let items: [Item]

        init(items: [Item]) {
            // Keep the renderer warm between clicks without covering the scroll view.
            let bounds = items.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            self.bounds = bounds.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : bounds
            self.items = items.map { item in
                Item(taskID: item.taskID, commandID: item.commandID,
                     frame: item.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY),
                     idleTint: item.idleTint, completionTint: item.completionTint)
            }
        }
    }

    let items: [Item]
    let onReady: (Bool) -> Void
    let onStarted: (UUID, UUID) -> Void
    let onFinished: (UUID, UUID) -> Void

    static func pageHTML(script: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><style>
        html,body { margin: 0; height: 100%; overflow: hidden; background: transparent; }
        body > svg { display: block; width: 100%; height: 100%; }
        </style></head><body><svg aria-hidden="true"></svg><script>
        window.emitCompletion = event => window.webkit?.messageHandlers?.completion?.postMessage(event);
        \(script)
        </script></body></html>
        """
    }

    func makeCoordinator() -> Coordinator { Coordinator(view: self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "completion")
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = .clear
        web.navigationDelegate = context.coordinator
        context.coordinator.web = web

        if let resource = Bundle.main.url(
            forResource: "today-completion-feedback", withExtension: "js", subdirectory: "Web"
        ), let script = try? String(contentsOf: resource, encoding: .utf8) {
            web.loadHTMLString(Self.pageHTML(script: script), baseURL: nil)
        }
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.view = self
        context.coordinator.sync()
    }

    static func dismantleNSView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate()
        web.configuration.userContentController.removeScriptMessageHandler(forName: "completion")
        web.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        weak var web: WKWebView?
        var view: TodayCompletionSVGView
        private var ready = false
        private var sent: [Item] = []
        private var sending: Task<Void, Never>?

        init(view: TodayCompletionSVGView) { self.view = view }

        func sync() {
            guard ready, sending == nil, sent != view.items, let web else { return }
            let items = view.items
            sending = Task { [weak self, weak web] in
                guard let self, let web, !Task.isCancelled else { return }
                do {
                    _ = try await web.callAsyncJavaScript(
                        "window.dailyCompletionFeedback.sync(items)",
                        arguments: ["items": items.map(\.arguments)], contentWorld: .page
                    )
                    guard !Task.isCancelled else { return }
                    sent = items
                    sending = nil
                    sync()
                } catch {
                    guard !Task.isCancelled else { return }
                    fail()
                }
            }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let event = message.body as? [String: String],
                  let type = event["type"] else { return }
            if type == "ready" {
                ready = true
                view.onReady(true)
                sync()
                return
            }
            guard ready, let task = event["taskID"].flatMap(UUID.init(uuidString:)),
                  let command = event["commandID"].flatMap(UUID.init(uuidString:)) else { return }
            if type == "started" { view.onStarted(task, command) }
            if type == "finished" { view.onFinished(task, command) }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { fail() }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { fail() }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail() }

        func invalidate() {
            ready = false
            sending?.cancel()
            sending = nil
            sent = []
        }

        private func fail() {
            invalidate()
            view.onReady(false)
        }
    }
}
