import XCTest
import DictationKit

final class DictationSessionTests: XCTestCase {
    func testTapToBeginTapToFinish() throws {
        var session = DictationSession()
        let id = try XCTUnwrap(session.begin())
        XCTAssertTrue(session.didStart(id))
        XCTAssertEqual(session.phase, .recording)
        XCTAssertEqual(session.stop(), id)
        XCTAssertEqual(session.phase, .transcribing)
        XCTAssertTrue(session.finish(id))
        XCTAssertEqual(session.phase, .idle)
    }

    func testCancelAndRestartDoesNotAcceptPreviousRecording() throws {
        var session = DictationSession()
        let first = try XCTUnwrap(session.begin())
        XCTAssertTrue(session.didStart(first))
        XCTAssertEqual(session.stop(), first)
        XCTAssertNil(session.stop())
        XCTAssertNil(session.begin())
        session.finish(first)
        let second = try XCTUnwrap(session.begin())
        XCTAssertFalse(session.didStart(first))
        XCTAssertFalse(session.finish(first))
        XCTAssertTrue(session.didStart(second))
        XCTAssertEqual(session.phase, .recording)
    }

    func testTypingRequiresUnchangedTarget() {
        let start = InputLocation(process: 7, field: "body", selection: NSRange(location: 2, length: 0))
        XCTAssertTrue(start.permitsTyping(at: start, secure: false))
        XCTAssertFalse(start.permitsTyping(at: start, secure: true))
        XCTAssertFalse(start.permitsTyping(at: nil, secure: false))
        let elsewhere = InputLocation(process: 7, field: "title", selection: start.selection)
        XCTAssertFalse(start.permitsTyping(at: elsewhere, secure: false))
        let moved = InputLocation(process: 7, field: "body", selection: NSRange(location: 5, length: 0))
        XCTAssertFalse(start.permitsTyping(at: moved, secure: false))
        let other = InputLocation(process: 8, field: "body", selection: start.selection)
        XCTAssertFalse(start.permitsTyping(at: other, secure: false))
    }
}
