import AppKit
import Carbon.HIToolbox

public struct KeyboardShortcut: Codable, Equatable {
    public let keyCode: UInt16
    public let modifiers: UInt32
    private static let special: [Int: String] = [
        kVK_Space: "空格", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_Home: "Home", kVK_End: "End",
        kVK_PageUp: "PgUp", kVK_PageDown: "PgDn", kVK_ANSI_KeypadEnter: "Enter",
    ]
    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
    private static let keys: [(NSEvent.ModifierFlags, Int, String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
        (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ]

    static let modifierKeys: [Int: (flag: NSEvent.ModifierFlags, label: String)] = [
        kVK_RightOption: (.option, "右 Option"), kVK_Option: (.option, "左 Option"),
        kVK_RightCommand: (.command, "右 Command"), kVK_Command: (.command, "左 Command"),
        kVK_RightControl: (.control, "右 Control"), kVK_Control: (.control, "左 Control"),
        kVK_RightShift: (.shift, "右 Shift"), kVK_Shift: (.shift, "左 Shift"),
        kVK_Function: (.function, "Fn"),
    ]
    public static let rightOption = KeyboardShortcut(keyCode: UInt16(kVK_RightOption), modifiers: 0)
    public static let rightCommand = KeyboardShortcut(keyCode: UInt16(kVK_RightCommand), modifiers: 0)
    public static let standard = rightOption
    public var isModifierOnly: Bool { Self.modifierKeys[Int(keyCode)] != nil && modifiers == 0 }

    private init(keyCode: UInt16, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public init(keyCode: UInt16, flags: NSEvent.ModifierFlags) throws {
        let modifiers = Self.keys.filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 }
        self.init(keyCode: keyCode, modifiers: UInt32(modifiers))
        try validate()
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(keyCode: try values.decode(UInt16.self, forKey: .keyCode),
                  modifiers: try values.decode(UInt32.self, forKey: .modifiers))
        try validate()
    }

    public enum Failure: LocalizedError {
        case modifier, reserved, unsupported
        public var errorDescription: String? {
            switch self {
            case .modifier: return "请轻按单个修饰键、F 键，或按下组合键"
            case .reserved: return "这个快捷键常用于系统或编辑操作，请换一个"
            case .unsupported: return "无法识别这个按键，请换一个"
            }
        }
    }

    private func validate() throws {
        let code = Int(keyCode)
        if Self.modifierKeys[code] != nil {
            guard isModifierOnly else { throw Failure.unsupported }
            return
        }
        guard code < 128, Int(modifiers) & ~(controlKey | optionKey | shiftKey | cmdKey) == 0,
              code != kVK_Escape, !keyName.isEmpty,
              keyName.rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.unsupported }
        if Self.functionKeys.contains(code) { return }
        guard Int(modifiers) & (controlKey | optionKey | cmdKey) != 0 else { throw Failure.modifier }
        let reserved = [kVK_ANSI_A, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_X, kVK_ANSI_Z, kVK_ANSI_Q,
                        kVK_ANSI_W, kVK_ANSI_S, kVK_ANSI_F, kVK_ANSI_H, kVK_Tab, kVK_Space]
        if Int(modifiers) == cmdKey && reserved.contains(code) { throw Failure.reserved }
    }

    public static func labels(for flags: NSEvent.ModifierFlags) -> [String] {
        keys.filter { flags.contains($0.0) }.map { $0.2 }
    }

    public var keyLabels: [String] {
        Self.keys.filter { modifiers & UInt32($0.1) != 0 }.map { $0.2 } + [keyName]
    }

    private var keyName: String {
        if let modifier = Self.modifierKeys[Int(keyCode)] { return modifier.label }
        if let label = Self.special[Int(keyCode)] { return label }
        if let index = Self.functionKeys.firstIndex(of: Int(keyCode)) { return "F\(index + 1)" }
        let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "" }
        let layoutData = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
        guard let data = CFDataGetBytePtr(layoutData) else { return "" }
        var state: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 8)
        let status = UCKeyTranslate(UnsafeRawPointer(data).assumingMemoryBound(to: UCKeyboardLayout.self),
                                    keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &state, 8, &length, &characters)
        guard status == noErr, length > 0 else { return "" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
