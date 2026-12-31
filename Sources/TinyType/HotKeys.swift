import AppKit
import Carbon.HIToolbox
import DictationKit

/// 组合键和 Esc 由 Carbon 注册。单独的修饰键只订阅 flagsChanged。
final class HotKeys {
    private static let signature: OSType = 0x54545950 // TTYP
    private static let toggleID: UInt32 = 1
    private static let escapeID: UInt32 = 2
    private var handler: EventHandlerRef?
    private var toggleRef: EventHotKeyRef?
    private var escapeRef: EventHotKeyRef?
    private var held = Set<UInt32>()
    private var registered: KeyboardShortcut?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var tap = ModifierTap()
    var isChoosingShortcut = false {
        didSet { tap = ModifierTap() }
    }
    var isReady: Bool { registered?.isModifierOnly == true ? globalMonitor != nil : toggleRef != nil }
    var onToggle: (() -> Void)?
    var onCancel: (() -> Void)?

    init() {
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, user in
            guard let user, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard status == noErr, key.signature == HotKeys.signature else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<HotKeys>.fromOpaque(user).takeUnretainedValue()
            owner.receive(key.id, pressed: GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func receive(_ id: UInt32, pressed: Bool) {
        if !pressed {
            held.remove(id)
            return
        }
        guard held.insert(id).inserted else { return }
        if id == Self.escapeID { onCancel?() }
        if id == Self.toggleID { onToggle?() }
    }

    /// 成功取得新组合键后再释放旧键，冲突时保持原设置。
    func replace(with key: KeyboardShortcut) -> Bool {
        if key == registered { return true }
        if key.isModifierOnly {
            if let toggleRef { UnregisterEventHotKey(toggleRef) }
            toggleRef = nil
            held.remove(Self.toggleID)
            tap = ModifierTap()
            registered = key
            refreshModifierAccess()
            return true
        }
        guard handler != nil, !Self.systemUses(key) else { return false }
        var candidate: EventHotKeyRef?
        let result = RegisterEventHotKey(UInt32(key.keyCode), key.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: Self.toggleID),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &candidate)
        guard result == noErr, let candidate else { return false }
        if let toggleRef { UnregisterEventHotKey(toggleRef) }
        removeMonitors()
        held.remove(Self.toggleID)
        toggleRef = candidate
        registered = key
        return true
    }

    func refreshModifierAccess() {
        guard registered?.isModifierOnly == true else { return }
        guard AXIsProcessTrusted() || CGPreflightListenEventAccess() else {
            removeMonitors()
            return
        }
        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.receiveModifier(event)
            }
        }
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.receiveModifier(event)
                return event
            }
        }
    }

    func receiveModifier(_ event: NSEvent) {
        guard !isChoosingShortcut, let registered, registered.isModifierOnly,
              tap.observe(event) == registered else { return }
        onToggle?()
    }

    private func removeMonitors() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        tap = ModifierTap()
    }

    private static func systemUses(_ key: KeyboardShortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains { entry in
            entry[kHISymbolicHotKeyEnabled as String] as? Bool == true &&
            (entry[kHISymbolicHotKeyCode as String] as? NSNumber)?.intValue == Int(key.keyCode) &&
            (entry[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == key.modifiers
        }
    }

    @discardableResult
    func enableEscape(_ enable: Bool) -> Bool {
        if enable && escapeRef == nil {
            RegisterEventHotKey(UInt32(kVK_Escape), 0,
                                EventHotKeyID(signature: Self.signature, id: Self.escapeID),
                                GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &escapeRef)
        } else if !enable, let escapeRef {
            UnregisterEventHotKey(escapeRef)
            self.escapeRef = nil
            held.remove(Self.escapeID)
        }
        return escapeRef != nil
    }

    deinit {
        removeMonitors()
        if let toggleRef { UnregisterEventHotKey(toggleRef) }
        if let escapeRef { UnregisterEventHotKey(escapeRef) }
        if let handler { RemoveEventHandler(handler) }
    }
}
