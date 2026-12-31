import CTinyASR
import Foundation

public enum DictationLanguage: String, CaseIterable, Identifiable {
    case automatic = "auto"
    case simplified = "zh-Hans"
    case traditional = "zh-Hant"
    case english = "en"
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: return "中英自动"
        case .simplified: return "简体"
        case .traditional: return "繁體"
        case .english: return "English"
        }
    }
}

public enum RecognitionError: LocalizedError {
    case noSpeech, modelUnavailable, invalidOutput

    public var errorDescription: String? {
        switch self {
        case .noSpeech: return "没有听到清晰语音"
        case .modelUnavailable: return "本地模型无法加载，请重新安装"
        case .invalidOutput: return "转写失败，请重试"
        }
    }
}

/// 引擎的单个会话不支持并发。所有 C 调用都在同一 actor 上串行执行。
public actor LocalRecognizer {
    private struct Word: Decodable {
        let text: String
        let join: Bool?
    }

    private let models: URL
    private var currentModel: OpaquePointer?
    private var detector: OpaquePointer?
    private var currentName = ""

    public init(models: URL) { self.models = models }

    deinit {
        tinyasr_free(currentModel)
        tinylid_free(detector)
    }

    public func transcribe(_ audio: [Float], language: DictationLanguage) throws -> String {
        try Task.checkCancellation()
        guard !audio.isEmpty else { throw RecognitionError.noSpeech }
        let language = language == .automatic ? try detect(audio) : language
        let engine = try load(name: language == .english ? "en-ru-uk.tzf" : "zh.tzf")
        guard let file = tinyasr_file_new(engine, language.rawValue, 4, nil, 0) else {
            throw RecognitionError.modelUnavailable
        }
        defer { tinyasr_file_free(file) }

        var text = ""
        let decoder = JSONDecoder()
        func readResults() throws {
            while let json = tinyasr_file_next(file) {
                try Task.checkCancellation()
                let data = Data(bytes: json, count: strlen(json))
                guard let words = try? decoder.decode([Word].self, from: data) else {
                    throw RecognitionError.invalidOutput
                }
                for word in words where !word.text.isEmpty {
                    if !text.isEmpty, word.join != true, !text.hasSuffix("\n"), !word.text.hasPrefix("\n") {
                        text += " "
                    }
                    text += word.text
                }
            }
        }

        try audio.withUnsafeBufferPointer { pcm in
            let chunk = SpeechPCM.rate
            for offset in stride(from: 0, to: pcm.count, by: chunk) {
                try Task.checkCancellation()
                tinyasr_file_push(file, pcm.baseAddress?.advanced(by: offset), min(chunk, pcm.count - offset))
                try readResults()
            }
        }
        tinyasr_file_finish(file)
        try readResults()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RecognitionError.noSpeech }
        return trimmed
    }

    private func detect(_ audio: [Float]) throws -> DictationLanguage {
        if detector == nil {
            guard let weights = try? Data(contentsOf: models.appendingPathComponent("tinylid.bin")),
                  let vad = try? Data(contentsOf: models.appendingPathComponent("silero_vad.onnx")),
                  let lid = weights.withUnsafeBytes({ tinylid_load($0.baseAddress?.assumingMemoryBound(to: UInt8.self), $0.count) })
            else { throw RecognitionError.modelUnavailable }
            let ready = vad.withUnsafeBytes { tinylid_set_vad(lid, $0.baseAddress?.assumingMemoryBound(to: UInt8.self), $0.count) }
            guard ready == 0 else {
                tinylid_free(lid)
                throw RecognitionError.modelUnavailable
            }
            tinylid_set_threads(lid, 4)
            detector = lid
        }
        return try audio.withUnsafeBufferPointer { pcm in
            // 先找有语音的片段。留一秒重叠，避免跨窗口的短句被截断。
            let window = SpeechPCM.rate * 60
            for start in stride(from: 0, to: pcm.count, by: window - SpeechPCM.rate) {
                try Task.checkCancellation()
                let count = min(pcm.count - start, window)
                var code = [CChar](repeating: 0, count: 32)
                let result = tinylid_detect(detector, pcm.baseAddress?.advanced(by: start), count,
                                            "zh-Hans,en", &code, 32, nil)
                if result == 1 { return String(cString: code) == "en" ? .english : .simplified }
                if result < 0 { throw RecognitionError.modelUnavailable }
                if start + count == pcm.count { break }
            }
            throw RecognitionError.noSpeech
        }
    }

    private func load(name: String) throws -> OpaquePointer {
        if let currentModel, currentName == name { return currentModel }
        guard let next = tinyasr_load_file(models.appendingPathComponent(name).path,
                                           models.appendingPathComponent("silero_vad.onnx").path, nil, 0)
        else { throw RecognitionError.modelUnavailable }
        guard tinyasr_set_para_file(next, models.appendingPathComponent("tinypar.tpar").path, nil, 0) == 1 else {
            tinyasr_free(next)
            throw RecognitionError.modelUnavailable
        }
        tinyasr_set_threads(next, 4)
        tinyasr_free(currentModel)
        currentName = name
        currentModel = next
        return next
    }
}
