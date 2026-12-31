import AVFoundation
import DictationKit

protocol AudioCapture {
    var permission: AVAuthorizationStatus { get }
    func start(_ id: UUID, report: @escaping (Microphone.Event) -> Void)
    func stop(_ id: UUID, discard: Bool)
}

/// 会话配置、样本和停止操作都在同一串行队列，不向磁盘写入音频。
final class Microphone: NSObject, AudioCapture, AVCaptureAudioDataOutputSampleBufferDelegate {
    enum Event {
        case started
        case level(CGFloat, seconds: Int)
        case timeLimit
        case stopped([Float])
        case failure(String)
    }

    var permission: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }
    private let queue = DispatchQueue(label: "local.tinytype.microphone", qos: .userInitiated)
    private var session: AVCaptureSession?
    private var output: AVCaptureAudioDataOutput?
    private var ticket: UUID?
    private var callback: ((Event) -> Void)?
    private var samples = [Float]()
    private var lastLevel = 0
    private var lastFrame: TimeInterval = 0
    private let limit = 10 * 60 * SpeechPCM.rate

    func start(_ id: UUID, report: @escaping (Event) -> Void) {
        queue.async { [self] in
            reset()
            ticket = id
            callback = report
            guard let device = AVCaptureDevice.default(for: .audio),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                fail("没有可用的麦克风")
                return
            }
            let session = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            guard session.canAddInput(input) else { return fail("无法连接麦克风") }
            session.addInput(input)
            guard session.canAddOutput(output) else { return fail("无法配置麦克风") }
            session.addOutput(output)
            output.audioSettings = SpeechPCM.settings
            output.setSampleBufferDelegate(self, queue: queue)
            self.output = output
            self.session = session
            session.startRunning()
            guard session.isRunning else { return fail("麦克风启动失败") }
            lastFrame = ProcessInfo.processInfo.systemUptime
            send(.started)
            checkInput(id)
        }
    }

    func stop(_ id: UUID, discard: Bool) {
        queue.async { [self] in
            guard ticket == id else { return }
            if !discard { send(.stopped(samples)) }
            reset()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard output === self.output, samples.count < limit else { return }
        guard let audio = try? SpeechPCM.read(buffer) else { return fail("麦克风格式不支持") }
        guard !audio.isEmpty else { return }
        lastFrame = ProcessInfo.processInfo.systemUptime
        samples.append(contentsOf: audio.prefix(limit - samples.count))
        if samples.count - lastLevel >= SpeechPCM.rate / 20 {
            let energy = samples[lastLevel...].reduce(Float(0)) { $0 + $1 * $1 }
            let rms = sqrt(energy / Float(samples.count - lastLevel))
            let normalized = max(0, min(1, (20 * log10(max(rms, 0.0001)) + 56) / 46))
            lastLevel = samples.count
            send(.level(CGFloat(normalized), seconds: samples.count / SpeechPCM.rate))
        }
        if samples.count == limit { send(.timeLimit) }
    }

    private func checkInput(_ id: UUID) {
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.ticket == id else { return }
            if ProcessInfo.processInfo.systemUptime - self.lastFrame > 3 {
                self.fail("麦克风已断开，请重新录音")
            } else {
                self.checkInput(id)
            }
        }
    }

    private func send(_ event: Event) {
        guard let callback else { return }
        DispatchQueue.main.async { callback(event) }
    }

    private func fail(_ message: String) {
        send(.failure(message))
        reset()
    }

    private func reset() {
        output?.setSampleBufferDelegate(nil, queue: nil)
        session?.stopRunning()
        session = nil
        output = nil
        callback = nil
        ticket = nil
        samples = []
        lastLevel = 0
    }
}
