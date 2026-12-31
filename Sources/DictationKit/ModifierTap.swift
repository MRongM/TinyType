import AppKit

/// 同一次按下与松开之间不能夹杂另一按键、点击或滚动。
public struct ModifierTap {
    private var pending: (code: UInt16, time: TimeInterval, activity: UInt32)?
    private var blocked = false
    public init() {}

    public mutating func observe(keyCode: UInt16, flags: NSEvent.ModifierFlags,
                                 time: TimeInterval, activity: UInt32) -> KeyboardShortcut? {
        let held = flags.intersection([.shift, .option, .command, .control, .function])
        if held.isEmpty {
            defer { self = ModifierTap() }
            guard !blocked, let pending, pending.code == keyCode,
                  pending.activity == activity, (0...0.75).contains(time - pending.time) else { return nil }
            return try? KeyboardShortcut(keyCode: keyCode, flags: [])
        }
        guard !blocked, pending == nil,
              let key = KeyboardShortcut.modifierKeys[Int(keyCode)], held == key.flag else {
            blocked = true
            return nil
        }
        pending = (keyCode, time, activity)
        return nil
    }

    public mutating func observe(_ event: NSEvent) -> KeyboardShortcut? {
        guard event.type == .flagsChanged else { return nil }
        // 仅比较系统事件计数，不读取其他按键的键码或输入内容。
        let types: [CGEventType] = [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let activity = types.reduce(UInt32(0)) { count, type in
            count &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: type)
        }
        return observe(keyCode: event.keyCode, flags: event.modifierFlags, time: event.timestamp, activity: activity)
    }

    public var label: String? {
        guard !blocked, let pending else { return nil }
        return KeyboardShortcut.modifierKeys[Int(pending.code)]?.label
    }
}
