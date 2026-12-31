import AppKit
import DictationKit
import XCTest
@testable import TinyType

/// 重放微信无焦点控件但标准粘贴菜单可用的状态。仅使用占位元素和隔离剪贴板。
private struct MenuFixture {
    let app = AXUIElementCreateApplication(201)
    var window = AXUIElementCreateApplication(202)
    let bar = AXUIElementCreateApplication(203)
    let edit = AXUIElementCreateApplication(204)
    let menu = AXUIElementCreateApplication(205)
    let paste = AXUIElementCreateApplication(206)
    var appID = "com.tencent.xinWeChat"
    var focusError = AXError.noValue
    var enabled = true
    var modal = false
    var minimized = false
    var activity: UInt32 = 100
    var modifiers = 0
    var title = "粘贴"

    func read(_ source: AXUIElement, key: String) -> CFTypeRef? {
        switch key {
        case kAXFocusedWindowAttribute where CFEqual(source, app): return window
        case kAXRoleAttribute where CFEqual(source, window): return kAXWindowRole as CFString
        case kAXModalAttribute: return modal as NSNumber
        case kAXMinimizedAttribute: return minimized as NSNumber
        case kAXMenuBarAttribute where CFEqual(source, app): return bar
        case kAXChildrenAttribute where CFEqual(source, bar): return [edit] as CFArray
        case kAXChildrenAttribute where CFEqual(source, edit): return [menu] as CFArray
        case kAXChildrenAttribute where CFEqual(source, menu): return [paste] as CFArray
        case kAXTitleAttribute where CFEqual(source, edit): return "编辑" as CFString
        case kAXTitleAttribute where CFEqual(source, paste): return title as CFString
        case kAXMenuItemCmdCharAttribute: return "V" as CFString
        case kAXMenuItemCmdModifiersAttribute: return modifiers as NSNumber
        case kAXEnabledAttribute where CFEqual(source, paste): return enabled as NSNumber
        case kAXValueAttribute, kAXSelectedTextAttribute: XCTFail("禁止读取正文")
        default: break
        }
        return nil
    }

    func target() -> TextInput.Focus {
        WeChatPaste.target(in: app, id: appID, pid: 201, focusError: focusError,
                           activity: activity, read: read)
    }
}

final class WeChatPasteTests: XCTestCase {
    @MainActor
    func testNoClipboardAccessForDisabledMenusOtherAppsOrMovingTargets() async {
        let start = MenuFixture()
        var other = start
        let input = TextInput(current: { other.target() }, pasteboard: {
            XCTFail("不可访问剪贴板")
            return .withUniqueName()
        }, makePaste: { _ in { XCTFail("不应发键盘事件") } }, pressMenu: { _ in
            XCTFail("不应执行菜单")
            return .failure
        })
        let changes: [(inout MenuFixture) -> Void] = [
            { $0.enabled = false }, { $0.activity += 1 }, { $0.window = AXUIElementCreateApplication(211) },
            { $0.modal = true }, { $0.minimized = true }, { $0.appID = "org.example.another-app" },
            { $0.focusError = .cannotComplete }, { $0.focusError = .success },
            { $0.title = "另一个操作" }, { $0.modifiers = 1 },
        ]
        for change in changes {
            other = start
            change(&other)
            XCTAssertEqual(input.deliver("测试", to: start.target()), .offerCopy)
        }
    }

    @MainActor
    func testMenuTimeoutNeverRetriesAndUnsupportedActionRechecksTarget() async {
        let start = MenuFixture()
        var now = start
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var pressed = 0
        var keyboard = 0
        var result = AXError.cannotComplete
        var moved = false
        let input = TextInput(current: { now.target() }, pasteboard: { board },
                              makePaste: { _ in { keyboard += 1 } }, pressMenu: { _ in
                                  pressed += 1
                                  if moved { now.activity += 1 }
                                  return result
                              })
        XCTAssertEqual(input.deliver("测试", to: start.target()), .copiedOnly)
        XCTAssertEqual(keyboard, 0)
        result = .actionUnsupported
        XCTAssertEqual(input.deliver("测试", to: start.target()), .pasteRequested)
        XCTAssertEqual(keyboard, 1)
        moved = true
        XCTAssertEqual(input.deliver("测试", to: start.target()), .copiedOnly)
        XCTAssertEqual(keyboard, 1)
        XCTAssertEqual(pressed, 3)
    }

    @MainActor
    func testWeChatWithoutAXEditorUsesEnabledPasteMenuExactlyOnce() async {
        let weChat = MenuFixture()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        var received = [String]()
        let input = TextInput(current: weChat.target, pasteboard: { board },
                              makePaste: { _ in { XCTFail("不应重复发送按键") } },
                              pressMenu: { item in
                                  XCTAssertTrue(CFEqual(item, weChat.paste))
                                  received.append(board.string(forType: .string) ?? "")
                                  return .success
                              })
        let result = input.deliver("这是测试", to: weChat.target())
        XCTAssertEqual(result, .pasteRequested)
        XCTAssertEqual(received, ["这是测试"])
    }
}
