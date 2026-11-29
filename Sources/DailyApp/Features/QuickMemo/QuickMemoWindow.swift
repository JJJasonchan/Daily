import AppKit
import Observation
import SwiftUI
import WebKit

private final class QuickMemoPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Floating quick-memo window invoked by global shortcut Command-Shift-M.
@MainActor
@Observable
final class QuickMemoWindow {
    @ObservationIgnored private var window: NSPanel?
    @ObservationIgnored private weak var editor: WKWebView?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private let model: AppModel
    private var memoID = UUID()
    private var lastSavedText = ""
    private var isFinishing = false

    private(set) var text = ""
    private(set) var saveFailed = false
    private(set) var previewFailed = false
    var isVisible: Bool { window?.isVisible == true }

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        if let window, window.isVisible {
            window.appearance = NSAppearance.from(colorSchemeMode: model.colorSchemeMode)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            focusEditor()
            return
        }

        memoID = UUID()
        text = ""
        lastSavedText = ""
        saveFailed = false
        previewFailed = false
        editor = nil

        let panel = QuickMemoPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 270),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.appearance = NSAppearance.from(colorSchemeMode: model.colorSchemeMode)
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.center()
        panel.contentView = NSHostingView(rootView: QuickMemoContent(
            memo: self,
            colorScheme: model.colorSchemeMode.swiftUIColorScheme
        ))

        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    fileprivate func editorReady(_ view: WKWebView) {
        guard isVisible, view.window === window else { return }
        editor = view
        focusEditor()
    }

    private func focusEditor() {
        guard let editor else { return }
        window?.makeFirstResponder(editor)
        editor.evaluateJavaScript("window.__memoFocus()")
    }

    fileprivate func usePlainText() {
        editor = nil
        previewFailed = true
    }

    fileprivate func changeText(_ newValue: String) {
        guard isVisible, newValue != text else { return }
        text = newValue
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            self?.save()
        }
    }

    @discardableResult
    private func save() -> Bool {
        guard text != lastSavedText,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            saveFailed = false
            return true
        }
        guard model.saveQuickMemo(id: memoID, body: text) else {
            saveFailed = true
            return false
        }
        lastSavedText = text
        saveFailed = false
        return true
    }

    @discardableResult
    func finish(editorsText: String? = nil) async -> Bool {
        guard isVisible, !isFinishing else { return !isVisible }
        isFinishing = true
        defer { isFinishing = false }

        if let editorsText {
            text = editorsText
        } else if let editor {
            do {
                if let latest = try await editor.evaluateJavaScript("window.__memoGetDoc()") as? String {
                    text = latest
                }
            } catch {
                // The most recent editor change remains available if the web process exited.
            }
        }

        saveTask?.cancel()
        saveTask = nil
        guard save() else { return false }
        window?.orderOut(nil)
        window = nil
        editor = nil
        return true
    }
}

private struct QuickMemoContent: View {
    let memo: QuickMemoWindow
    let colorScheme: ColorScheme?
    @FocusState private var focusPlainText: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label {
                    Text("快速备忘录")
                } icon: {
                    Image(systemName: "square.and.pencil")
                        .foregroundStyle(ColorTokens.accent)
                }
                .font(.headline)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭备忘录")
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            ZStack(alignment: .topLeading) {
                if memo.text.isEmpty {
                    Text("写下想记住的事…")
                        .foregroundStyle(.secondary)
                        .padding(.leading, 18)
                        .padding(.top, 14)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if memo.previewFailed {
                    TextEditor(text: Binding(get: { memo.text }, set: memo.changeText))
                        .padding(.horizontal, 13)
                        .scrollContentBackground(.hidden)
                        .focused($focusPlainText)
                        .defaultFocus($focusPlainText, true)
                        .onKeyPress(.escape) {
                            close()
                            return .handled
                        }
                } else {
                    MemoLivePreviewWebView(
                        text: memo.text,
                        onChange: memo.changeText,
                        quickActions: .init(
                            onReady: memo.editorReady,
                            onClose: { text in Task { await memo.finish(editorsText: text) } },
                            onFailure: memo.usePlainText
                        )
                    )
                }
            }
            .frame(maxHeight: .infinity)

            if memo.saveFailed || memo.previewFailed {
                HStack {
                    Text(memo.saveFailed ? "保存失败，内容仍在此窗口。" : "预览暂不可用，可以继续输入。")
                        .font(.caption)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .frame(width: 400, height: 270)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(.rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .preferredColorScheme(colorScheme)
        .tint(ColorTokens.accent)
    }

    private func close() {
        Task { await memo.finish() }
    }
}
