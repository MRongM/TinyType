import AppKit
import AVFoundation
import DictationKit
import XCTest
@testable import TinyType

/// 仅替换硬件输入，用系统生成的语音走完整的 TinyASR 转写流程。
private final class ExampleMic: AudioCapture {
    let permission: AVAuthorizationStatus = .authorized
    private var report: ((Microphone.Event) -> Void)?
    private let audio: [Float]

    init(root: URL) throws {
        let file = try AVAudioFile(forReading: root.appendingPathComponent(".build/speech/zh.wav"))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        audio = Array(UnsafeBufferPointer(start: try XCTUnwrap(buffer.floatChannelData?[0]), count: Int(buffer.frameLength)))
    }

    func start(_ id: UUID, report: @escaping (Microphone.Event) -> Void) {
        self.report = report
        report(.started)
    }

    func stop(_ id: UUID, discard: Bool) {
        if !discard { report?(.stopped(audio)) }
        report = nil
    }
}

final class DictationFlowTests: XCTestCase {
    @MainActor
    func testSecondTapUsesCurrentCaretAndCancelNeverCopies() async throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let mic = try ExampleMic(root: root)
        let directory = ProcessInfo.processInfo.environment["TINYTYPE_TEST_APP"]
            .map { URL(fileURLWithPath: $0).appendingPathComponent("Contents/Resources") } ?? root
        let suite = "TinyTypeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let board = NSPasteboard.withUniqueName()
        defer { defaults.removePersistentDomain(forName: suite); board.releaseGlobally() }
        var focus = TextInput.Focus.unavailable
        let paste = expectation(description: "有光标时自动粘贴")
        let offer = expectation(description: "无光标时只展示复制按钮")
        let input = TextInput(current: { focus }, pasteboard: { board }, makePaste: { _ in { paste.fulfill() } })
        let app = DictationController(defaults: defaults, input: input, microphone: mic,
                                      models: directory.appendingPathComponent("Models"))
        app.hud.onVisibility = { [weak app] shown in
            if shown, app?.hud.isResult == true { offer.fulfill() }
        }
        XCTAssertEqual(app.shortcut, .rightOption)
        let before = board.changeCount
        app.toggle()
        XCTAssertEqual(app.session.phase, .recording)
        app.cancel()
        XCTAssertEqual(app.session.phase, .idle)
        app.toggle()
        app.toggle()
        XCTAssertEqual(app.session.phase, .transcribing)
        app.cancel()
        XCTAssertEqual(board.changeCount, before)

        app.toggle()
        focus = .editable(.init(process: getpid(), field: .init(element: AXUIElementCreateApplication(getpid())),
                                selection: .init(location: 3, length: 0)))
        app.toggle()
        await fulfillment(of: [paste], timeout: 10)
        XCTAssertTrue(board.string(forType: .string)?.contains("公园散步") == true)
        let after = board.changeCount
        app.toggle()
        focus = .unavailable
        app.toggle()
        await fulfillment(of: [offer], timeout: 10)
        XCTAssertEqual(board.changeCount, after)
        app.cancel()
        XCTAssertFalse(app.canCopy)
        XCTAssertEqual(board.changeCount, after)
    }
}
