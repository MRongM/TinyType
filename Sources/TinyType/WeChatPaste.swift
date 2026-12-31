import AppKit
import DictationKit

/// 微信 4 的自绘编辑器有时只提供「编辑 → 粘贴」，不提供 AXFocusedUIElement。
struct WeChatPaste {
    let item: AXUIElement
    let activity: UInt32

    /// 只检查标准菜单项、窗口状态和事件计数，不读取聊天标题或正文。
    static func target(in app: AXUIElement, id: String?, pid: pid_t, focusError: AXError,
                       activity: UInt32, read: (AXUIElement, String) -> CFTypeRef?) -> TextInput.Focus {
        guard id == "com.tencent.xinWeChat",
              focusError == .noValue || focusError == .attributeUnsupported else { return .unavailable }

        func element(_ key: String) -> AXUIElement? {
            guard let value = read(app, key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        func children(_ item: AXUIElement) -> [AXUIElement] {
            read(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        guard let window = element(kAXFocusedWindowAttribute),
              read(window, kAXRoleAttribute) as? String == kAXWindowRole,
              read(window, kAXModalAttribute) as? Bool == false,
              read(window, kAXMinimizedAttribute) as? Bool == false,
              let bar = element(kAXMenuBarAttribute) else { return .unavailable }
        let titles = ["编辑", "編輯", "Edit", "编辑(E)", "编辑(&E)"]
        guard let edit = children(bar).first(where: { titles.contains(read($0, kAXTitleAttribute) as? String ?? "") })
        else { return .unavailable }
        for menu in children(edit) {
            for item in children(menu) {
                guard (read(item, kAXMenuItemCmdCharAttribute) as? String)?.uppercased() == "V",
                      (read(item, kAXMenuItemCmdModifiersAttribute) as? NSNumber)?.intValue == 0,
                      ["粘贴", "貼上", "粘貼", "Paste"].contains(read(item, kAXTitleAttribute) as? String ?? ""),
                      read(item, kAXEnabledAttribute) as? Bool == true else { continue }
                let field = TextInput.Field(element: window, menu: WeChatPaste(item: item, activity: activity))
                return .editable(TextInput.Location(process: pid, field: field, selection: nil))
            }
        }
        return .unavailable
    }

    static var activityCount: UInt32 {
        // 组合键的松键不会切换聊天。只检查可能改变输入目的地的交互。
        let events: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        return events.reduce(UInt32(0)) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
    }
}
