import AVFoundation
import DictationKit
import XCTest

final class RecognitionTests: XCTestCase {
    private func example(_ name: String) throws -> [Float] {
        let path = Fixtures.root.appendingPathComponent(".build/speech/\(name).wav")
        let source = try AVAudioFile(forReading: path)
        XCTAssertEqual(source.processingFormat.sampleRate, 16_000)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: source.processingFormat,
                                                   frameCapacity: AVAudioFrameCount(source.length)))
        try source.read(into: buffer)
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        return Array(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
    }

    func testMandarinBecomesTextWithoutIntercharacterSpaces() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let text = try await recognizer.transcribe(example("zh"), language: .simplified)
        XCTAssertTrue(text.contains("今天天气很好"), text)
        XCTAssertTrue(text.contains("公园散步"), text)
    }

    func testAutomaticLanguageFollowsEachRecording() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let english = try await recognizer.transcribe(example("en"), language: .automatic)
        XCTAssertTrue(english.lowercased().contains("good morning"), english)
        XCTAssertTrue(english.lowercased().contains("voice input"), english)
        let chinese = try await recognizer.transcribe(example("zh"), language: .automatic)
        XCTAssertTrue(chinese.contains("今天天气很好"), chinese)
    }

    func testSilenceCannotInsertText() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        for language in [DictationLanguage.automatic, .simplified] {
            do {
                _ = try await recognizer.transcribe(Array(repeating: 0, count: 48_000), language: language)
                XCTFail("静音不应产生输入")
            } catch RecognitionError.noSpeech { }
        }
    }

    func testTraditionalOutputAndSwitchBackToSimplified() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let voice = try example("zh")
        let traditional = try await recognizer.transcribe(voice, language: .traditional)
        XCTAssertTrue(traditional.contains("天氣"), traditional)
        XCTAssertTrue(traditional.contains("公園"), traditional)
        let simplified = try await recognizer.transcribe(voice, language: .simplified)
        XCTAssertTrue(simplified.contains("天气"), simplified)
    }

    func testRepeatedSentencesAcrossMultipleChunksDoNotLoseTheEnd() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let one = try example("zh") + [Float](repeating: 0, count: 16_000)
        let audio = Array(repeating: one, count: 8).flatMap { $0 }
        let text = try await recognizer.transcribe(audio, language: .simplified)
        XCTAssertEqual(text.components(separatedBy: "公园").count - 1, 8, text)
        XCTAssertFalse(text.contains("。 今"), text)
    }

    func testAutoModeFindsSpeechAfterLongInitialSilence() async throws {
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let audio = try [Float](repeating: 0, count: 61 * 16_000) + example("en")
        let text = try await recognizer.transcribe(audio, language: .automatic)
        XCTAssertTrue(text.lowercased().contains("voice input"), text)
    }
}
