import AVFoundation
import DictationKit
import XCTest

final class CaptureTests: XCTestCase {
    func testMicrophoneOutputFormatCanBeTranscribed() async throws {
        let asset = AVURLAsset(url: Fixtures.root.appendingPathComponent(".build/speech/zh.aiff"))
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: try XCTUnwrap(tracks.first), outputSettings: SpeechPCM.settings)
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var audio = [Float]()
        while let sample = output.copyNextSampleBuffer() {
            audio.append(contentsOf: try SpeechPCM.read(sample))
        }
        XCTAssertTrue(reader.status == .completed)
        XCTAssertGreaterThan(audio.count, 16_000)
        let recognizer = LocalRecognizer(models: Fixtures.modelFolder)
        let text = try await recognizer.transcribe(audio, language: .simplified)
        XCTAssertTrue(text.contains("公园"), text)
    }
}
