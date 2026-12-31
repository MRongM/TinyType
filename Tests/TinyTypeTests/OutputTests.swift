import AppKit
import DictationKit
import XCTest
@testable import TinyType

final class OutputTests: XCTestCase {
    @MainActor
    func testDroppedPasteCannotReportThatTextWasInserted() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = location()
        let input = TextInput(current: { .editable(editor) }, pasteboard: { board }, makePaste: { _ in {} })
        let controller = DictationController(input: input)
        controller.presentResult("测试", at: .editable(editor))
        XCTAssertEqual(controller.hud.mode, .notice("已复制 · 已请求粘贴", symbol: "doc.on.clipboard", warning: false))
        XCTAssertEqual(board.string(forType: .string), "测试")
    }

    @MainActor
    func testNoCursorOffersCopyAndEscapeDiscardsWithoutChangingClipboard() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        XCTAssertTrue(board.setString("原有内容", forType: .string))
        let before = board.changeCount
        let controller = DictationController(input: TextInput(current: { .unavailable }, pasteboard: { board }))
        controller.presentResult("第一次", at: .unavailable)
        XCTAssertTrue(controller.hud.isResult)
        XCTAssertEqual(board.changeCount, before)
        controller.cancel()
        XCTAssertFalse(controller.hud.isResult)
        XCTAssertFalse(controller.canCopy)
        XCTAssertEqual(board.changeCount, before)
        XCTAssertEqual(board.string(forType: .string), "原有内容")

        controller.presentResult("第二次", at: .unavailable)
        XCTAssertEqual(board.changeCount, before)
        controller.hud.onCopy?()
        XCTAssertEqual(board.string(forType: .string), "第二次")
        XCTAssertFalse(controller.hud.isResult)
    }

    @MainActor
    func testClosingResultOrLockingScreenReleasesPendingText() async {
        let controller = DictationController(input: TextInput(current: { .unavailable }, pasteboard: {
            XCTFail("未点复制")
            return .withUniqueName()
        }))
        controller.presentResult("第一句", at: .unavailable)
        controller.hud.onDismiss?()
        XCTAssertFalse(controller.hud.isResult)
        XCTAssertFalse(controller.canCopy)
        controller.presentResult("第二句", at: .unavailable)
        controller.suspend()
        XCTAssertFalse(controller.hud.isResult)
        XCTAssertFalse(controller.canCopy)
    }

    private func location(cursor: Int = 2) -> TextInput.Location {
        TextInput.Location(process: getpid(), field: TextInput.Field(element: AXUIElementCreateApplication(getpid())),
                           selection: NSRange(location: cursor, length: 0))
    }

    @MainActor
    func testEditorCopiesThenPastesOnceWithoutUserAction() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = location()
        var pastes = [String]()
        let input = TextInput(current: { .editable(editor) }, pasteboard: { board }, makePaste: { target in
            XCTAssertEqual(target, editor)
            return { pastes.append(board.string(forType: .string) ?? "") }
        })
        let text = "试试这段文字。\nA second line."
        XCTAssertEqual(input.deliver(text, to: .editable(editor)), .pasteRequested)
        XCTAssertEqual(pastes, [text])
        XCTAssertEqual(board.string(forType: .string), text)
    }

    @MainActor
    func testNoTargetOrChangedFocusDoesNotEvenOpenTheClipboard() async {
        let original = location()
        let moved = location(cursor: 10)
        var now = TextInput.Focus.editable(moved)
        let input = TextInput(current: { now }, pasteboard: {
            XCTFail("需点复制后才能访问剪贴板")
            return .withUniqueName()
        }, makePaste: { _ in { XCTFail("焦点变化时禁止粘贴") } })
        XCTAssertEqual(input.deliver("示例", to: .unavailable), .offerCopy)
        XCTAssertEqual(input.deliver("示例", to: .editable(original)), .offerCopy)
        now = .secure
        XCTAssertEqual(input.deliver("示例", to: .editable(original)), .offerCopy)
        now = .unavailable
        XCTAssertEqual(input.deliver("示例", to: .editable(original)), .offerCopy)
    }
}
