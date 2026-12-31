import AppKit
import ApplicationServices
import Carbon.HIToolbox
import DictationKit

struct TextInput {
    struct Field: Equatable {
        let element: AXUIElement
        static func == (lhs: Self, rhs: Self) -> Bool { CFEqual(lhs.element, rhs.element) }
    }
    typealias Location = InputLocation<Field>
    enum Focus { case secure, unavailable, editable(Location) }
    enum Delivery { case pasted, offerCopy }

    var current: () -> Focus = TextInput.systemFocus
    var pasteboard: () -> NSPasteboard = { .general }
    var makePaste: (Location) -> (() -> Void)? = TextInput.pasteCommand

    /// 停止听写时确定目的地。推理结束后先复核光标，再接触剪贴板。
    func deliver(_ text: String, to target: Focus) -> Delivery {
        guard !text.isEmpty, case let .editable(original) = target,
              case let .editable(now) = current(),
              original.permitsTyping(at: now, secure: false),
              let paste = makePaste(now), copy(text) else { return .offerCopy }
        paste()
        return .pasted
    }

    @discardableResult
    func copy(_ text: String) -> Bool {
        let board = pasteboard()
        board.prepareForNewContents(with: .currentHostOnly)
        return board.setString(text, forType: .string)
    }

    private static func pasteCommand(_ location: Location) -> (() -> Void)? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == location.process,
              let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return nil }
        down.flags = .maskCommand
        up.flags = .maskCommand
        return {
            // 仅发给复核过的进程，避免全局事件误投到刚切换的应用。
            down.postToPid(location.process)
            up.postToPid(location.process)
        }
    }

    private static func systemFocus() -> Focus {
        guard !IsSecureEventInputEnabled() else { return .secure }
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return .unavailable }
        let process = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(process, 0.25)
        guard let raw = attribute(process, kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return .unavailable }
        let element = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.25)
        let role = attribute(element, kAXRoleAttribute) as? String
        let subrole = attribute(element, kAXSubroleAttribute) as? String
        if subrole == kAXSecureTextFieldSubrole || role == "AXSecureTextField"
            || attribute(element, "AXProtectedContent") as? Bool == true { return .secure }

        let editable = attribute(element, "AXEditable") as? Bool
        guard attribute(element, kAXEnabledAttribute) as? Bool != false,
              attribute(element, "AXReadOnly") as? Bool != true,
              editable != false else { return .unavailable }
        let textRole = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role ?? "")
        let range = selectedRange(element)
        guard editable == true || isSettable(element, kAXSelectedTextAttribute)
              || (textRole && (range != nil || isSettable(element, kAXValueAttribute))) else {
            return .unavailable
        }
        return .editable(Location(process: app.processIdentifier, field: Field(element: element), selection: range))
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func isSettable(_ element: AXUIElement, _ key: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, key as CFString, &settable) == .success
            && settable.boolValue
    }

    private static func selectedRange(_ element: AXUIElement) -> NSRange? {
        guard let raw = attribute(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(raw as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0 else { return nil }
        return NSRange(location: range.location, length: range.length)
    }
}
