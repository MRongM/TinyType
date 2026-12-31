import AppKit
import SwiftUI

/// 只在用户点开设置、开始录制后接收本窗口的按键。
@MainActor
final class SettingsPanel: NSPanel, NSWindowDelegate {
    private let model: DictationController
    private var refresh: Timer?
    override var canBecomeKey: Bool { true }

    init(model: DictationController) {
        self.model = model
        let content = NSHostingView(rootView: SettingsView(model: model))
        super.init(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                   styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "TinyType · 语音输入"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        delegate = self
        contentView = content
        center()
    }

    func present() {
        model.refreshPermissions()
        makeKeyAndOrderFront(nil)
        if refresh == nil {
            refresh = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.model.refreshPermissions() }
            }
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if model.handleShortcutEvent(event) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if model.handleShortcutEvent(event) { return true }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { close() }

    func windowDidResignKey(_ notification: Notification) {
        if model.choosingShortcut { model.stopChoosing() }
    }

    func windowWillClose(_ notification: Notification) {
        refresh?.invalidate()
        refresh = nil
        if model.choosingShortcut { model.stopChoosing() }
    }
}
