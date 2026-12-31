import AppKit
import DictationKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = DictationController()
    private lazy var statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: SettingsPanel?
    private var hud: HUDPresenter?
    private var primaryInstance = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        let own = NSRunningApplication.current
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: {
               $0.processIdentifier != own.processIdentifier && !$0.isTerminated
           }) {
            primaryInstance = false
            NSApp.terminate(nil)
            return
        }
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        hud = HUDPresenter(state: model.hud)
        model.statusChanged = { [weak self] in self?.refreshStatus() }
        model.hideSettings = { [weak self] in self?.panel?.close() }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(suspending), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(suspending),
            name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        model.launch()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if primaryInstance { showSettings() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        model.suspend()
    }

    @objc private func suspending() { model.suspend() }

    private func refreshStatus() {
        let icon: String
        let label: String
        switch model.session.phase {
        case .idle:
            icon = model.shortcutEnabled ? "waveform" : "exclamationmark.triangle"
            label = model.shortcutEnabled ? model.shortcut.keyLabels.joined() + " 开始听写" : (model.shortcutStatus ?? "点此设置快捷键")
        case .preparing: icon = "mic"; label = "正在准备"
        case .recording: icon = "record.circle.fill"; label = "正在听写，再按一次停止"
        case .transcribing: icon = "ellipsis.circle"; label = "正在本地转写"
        }
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: "TinyType · " + label)
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = "TinyType · " + label
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            quickMenu()
        } else if model.session.phase != .idle {
            if model.session.phase == .transcribing { model.cancel() } else { model.toggle() }
        } else if let panel, panel.isVisible && panel.isKeyWindow {
            panel.close()
        } else {
            showSettings()
        }
    }

    @objc private func showSettings() {
        if panel == nil { panel = SettingsPanel(model: model) }
        panel?.present()
    }
    @objc private func toggle() { model.toggle() }
    @objc private func cancel() { model.cancel() }
    @objc private func copyResult() { model.copyRecent() }
    @objc private func quit() { NSApp.terminate(nil) }

    private func quickMenu() {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        switch model.session.phase {
        case .idle: add("开始听写    " + model.shortcut.keyLabels.joined(), #selector(toggle))
        case .recording: add("完成并输入", #selector(toggle))
        default: break
        }
        if model.session.phase != .idle { add("取消听写", #selector(cancel)) }
        if model.canCopy { add("复制上次转写", #selector(copyResult)) }
        menu.addItem(.separator())
        add("快捷键与设置…", #selector(showSettings))
        add("退出 TinyType", #selector(quit))
        if let button = statusItem.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 3), in: button)
        }
    }
}
