import AppKit
import Carbon.HIToolbox
import DictationKit
import XCTest
@testable import TinyType

final class SettingsTests: XCTestCase {
    @MainActor
    private func modifierEvent(_ key: Int, _ flags: CGEventFlags) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: UInt16(key), keyDown: !flags.isEmpty))
        event.type = .flagsChanged
        event.flags = flags
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    @MainActor
    func testPanelRecordsEachRightModifierOnReleaseAndKeepsCombinations() async throws {
        _ = NSApplication.shared
        let suite = "TinyTypeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = DictationController(defaults: defaults)
        model.launch()
        let panel = SettingsPanel(model: model)
        for (key, flag, expected) in [(kVK_RightCommand, CGEventFlags.maskCommand, KeyboardShortcut.rightCommand),
                                      (kVK_RightOption, .maskAlternate, .rightOption)] {
            model.chooseShortcut()
            panel.sendEvent(try modifierEvent(key, flag))
            XCTAssertTrue(model.choosingShortcut)
            XCTAssertEqual(model.pressedLabels, expected.keyLabels)
            panel.sendEvent(try modifierEvent(key, []))
            XCTAssertFalse(model.choosingShortcut)
            XCTAssertEqual(model.shortcut, expected)
            XCTAssertEqual(DictationController(defaults: defaults).shortcut, expected)
        }
        model.chooseShortcut()
        panel.sendEvent(try modifierEvent(kVK_RightOption, .maskAlternate))
        let combined = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option, .control],
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: UInt16(kVK_F15)))
        panel.sendEvent(combined)
        XCTAssertFalse(model.choosingShortcut)
        XCTAssertEqual(model.shortcut.keyLabels, ["⌃", "⌥", "F15"])
        model.restoreShortcut()
        XCTAssertEqual(model.shortcut, .rightOption)
        XCTAssertFalse(panel.isVisible)
    }

    @MainActor
    func testOnlyBoundSideTogglesAndRecordingAShortcutCannotStartDictation() async throws {
        _ = NSApplication.shared
        let keys = HotKeys()
        var taps = 0
        keys.onToggle = { taps += 1 }
        XCTAssertTrue(keys.replace(with: .rightOption))
        func tap(_ code: Int, _ mask: CGEventFlags) throws {
            keys.receiveModifier(try modifierEvent(code, mask))
            keys.receiveModifier(try modifierEvent(code, []))
        }
        try tap(kVK_Option, .maskAlternate)
        try tap(kVK_RightCommand, .maskCommand)
        XCTAssertEqual(taps, 0)
        try tap(kVK_RightOption, .maskAlternate)
        XCTAssertEqual(taps, 1)
        keys.isChoosingShortcut = true
        try tap(kVK_RightOption, .maskAlternate)
        XCTAssertEqual(taps, 1)
        keys.isChoosingShortcut = false
        XCTAssertTrue(keys.replace(with: .rightCommand))
        try tap(kVK_RightOption, .maskAlternate)
        try tap(kVK_RightCommand, .maskCommand)
        XCTAssertEqual(taps, 2)
    }

    @MainActor
    func testPanelCanChangeAndCancelAKeyboardShortcutWithoutOpeningAWindow() async throws {
        _ = NSApplication.shared
        let suite = "TinyTypeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let flags: NSEvent.ModifierFlags = [.option, .control, .shift]
        let first = try KeyboardShortcut(keyCode: UInt16(kVK_F17), flags: flags)
        let second = try KeyboardShortcut(keyCode: UInt16(kVK_F18), flags: flags)
        defaults.set(try JSONEncoder().encode(first), forKey: "shortcut")
        let model = DictationController(defaults: defaults)
        model.launch()
        XCTAssertTrue(model.shortcutEnabled)
        let panel = SettingsPanel(model: model)
        XCTAssertFalse(panel.isVisible)
        func press(_ key: Int, _ modifiers: NSEvent.ModifierFlags) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: UInt16(key)))
            panel.sendEvent(event)
        }
        model.chooseShortcut()
        try press(kVK_ANSI_K, [])
        XCTAssertNotNil(model.shortcutError)
        XCTAssertEqual(model.shortcut, first)
        try press(kVK_Escape, [])
        XCTAssertFalse(model.choosingShortcut)
        XCTAssertEqual(model.shortcut, first)
        model.chooseShortcut()
        try press(kVK_F18, flags)
        XCTAssertNil(model.shortcutError)
        XCTAssertEqual(model.shortcut, second)
        XCTAssertFalse(model.choosingShortcut)
        XCTAssertEqual(DictationController(defaults: defaults).shortcut, second)
        XCTAssertFalse(panel.isVisible)
    }

    @MainActor
    func testOccupiedShortcutLeavesPreviousRegistrationInPlace() async throws {
        _ = NSApplication.shared
        let flags: NSEvent.ModifierFlags = [.control, .shift, .option]
        let original = try KeyboardShortcut(keyCode: UInt16(kVK_F16), flags: flags)
        let occupied = try KeyboardShortcut(keyCode: UInt16(kVK_F19), flags: flags)
        let keys = HotKeys()
        XCTAssertTrue(keys.replace(with: original))
        var reservation: EventHotKeyRef?
        let token = EventHotKeyID(signature: 0x54455354, id: 55)
        let target = GetApplicationEventTarget()
        let exclusive = OptionBits(kEventHotKeyExclusive)
        XCTAssertEqual(RegisterEventHotKey(UInt32(occupied.keyCode), occupied.modifiers, token,
                                           target, exclusive, &reservation), noErr)
        defer { if let reservation { UnregisterEventHotKey(reservation) } }
        XCTAssertFalse(keys.replace(with: occupied))
        var probe: EventHotKeyRef?
        XCTAssertNotEqual(RegisterEventHotKey(UInt32(original.keyCode), original.modifiers, token,
                                              target, exclusive, &probe), noErr)
        if let probe { UnregisterEventHotKey(probe) }
        XCTAssertTrue(keys.replace(with: original))
    }
}
