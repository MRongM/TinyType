import AppKit
import Carbon.HIToolbox
import DictationKit
import XCTest

final class ShortcutTests: XCTestCase {
    func testModifierShortcutsPreserveThePhysicalSideAndPreviousCombination() throws {
        for (key, label) in [(kVK_RightOption, "右 Option"), (kVK_RightCommand, "右 Command"),
                             (kVK_Option, "左 Option"), (kVK_Command, "左 Command")] {
            let shortcut = try KeyboardShortcut(keyCode: UInt16(key), flags: [])
            XCTAssertTrue(shortcut.isModifierOnly)
            XCTAssertEqual(shortcut.keyLabels, [label])
            XCTAssertEqual(try JSONDecoder().decode(KeyboardShortcut.self, from: JSONEncoder().encode(shortcut)), shortcut)
        }
        let saved = Data(#"{"modifiers":2048,"keyCode":49}"#.utf8)
        let previous = try JSONDecoder().decode(KeyboardShortcut.self, from: saved)
        XCTAssertFalse(previous.isModifierOnly)
        XCTAssertEqual(previous.keyLabels, ["⌥", "空格"])
    }

    func testRecordedShortcutSurvivesRelaunchWithoutDeviceFlags() throws {
        let shortcut = try KeyboardShortcut(keyCode: UInt16(kVK_ANSI_K), flags: [.command, .option, .capsLock])
        XCTAssertEqual(shortcut.keyLabels, ["⌥", "⌘", "K"])
        let saved = try JSONEncoder().encode(shortcut)
        XCTAssertEqual(try JSONDecoder().decode(KeyboardShortcut.self, from: saved), shortcut)
    }

    func testRecordingDoesNotTakeOverTypingOrCommonCommands() throws {
        XCTAssertThrowsError(try KeyboardShortcut(keyCode: UInt16(kVK_ANSI_A), flags: []))
        XCTAssertThrowsError(try KeyboardShortcut(keyCode: UInt16(kVK_ANSI_K), flags: [.shift]))
        XCTAssertThrowsError(try KeyboardShortcut(keyCode: UInt16(kVK_ANSI_C), flags: [.command]))
        XCTAssertThrowsError(try KeyboardShortcut(keyCode: UInt16(kVK_Escape), flags: [.command]))
        let key = try KeyboardShortcut(keyCode: UInt16(kVK_F14), flags: [.function])
        XCTAssertEqual(key.keyLabels, ["F14"])
        XCTAssertEqual(KeyboardShortcut.standard, .rightOption)
    }

    func testModifierFiresOnlyOnceOnTheMatchingRelease() {
        var tap = ModifierTap()
        let option = UInt16(kVK_RightOption)
        XCTAssertNil(tap.observe(keyCode: option, flags: [.option], time: 3, activity: 12))
        XCTAssertEqual(tap.observe(keyCode: option, flags: [], time: 3.15, activity: 12), .rightOption)
        XCTAssertNil(tap.observe(keyCode: option, flags: [], time: 3.16, activity: 12))
        let command = UInt16(kVK_RightCommand)
        XCTAssertNil(tap.observe(keyCode: command, flags: [.command, .capsLock], time: 4, activity: 13))
        XCTAssertEqual(tap.observe(keyCode: command, flags: [.capsLock], time: 4.1, activity: 13), .rightCommand)
    }

    func testChordMouseAndLongHoldCannotBecomeStandaloneTap() {
        var tap = ModifierTap()
        let option = UInt16(kVK_RightOption)
        let command = UInt16(kVK_RightCommand)
        XCTAssertNil(tap.observe(keyCode: option, flags: [.option], time: 1, activity: 4))
        XCTAssertNil(tap.observe(keyCode: option, flags: [], time: 1.1, activity: 5))
        XCTAssertNil(tap.observe(keyCode: command, flags: [.command], time: 2, activity: 7))
        XCTAssertNil(tap.observe(keyCode: option, flags: [.option, .command], time: 2.1, activity: 7))
        XCTAssertNil(tap.observe(keyCode: command, flags: [.option], time: 2.2, activity: 7))
        XCTAssertNil(tap.observe(keyCode: option, flags: [], time: 2.3, activity: 7))
        XCTAssertNil(tap.observe(keyCode: option, flags: [.option], time: 3, activity: 7))
        XCTAssertNil(tap.observe(keyCode: option, flags: [], time: 5, activity: 7))
        XCTAssertNil(tap.observe(keyCode: option, flags: [.option], time: 6, activity: 7))
        XCTAssertNil(tap.observe(keyCode: UInt16(kVK_Option), flags: [], time: 6.2, activity: 7))
    }
}
