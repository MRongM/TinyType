import AppKit
import AVFoundation
import Carbon.HIToolbox
import DictationKit

@MainActor
final class DictationController: ObservableObject {
    @Published private(set) var session = DictationSession()
    @Published private(set) var shortcut: KeyboardShortcut
    @Published private(set) var shortcutEnabled = false
    @Published private(set) var choosingShortcut = false
    @Published private(set) var pressedLabels = [String]()
    @Published private(set) var shortcutError: String?
    @Published private(set) var micPermission: AVAuthorizationStatus = .notDetermined
    @Published private(set) var accessibility = false
    @Published private(set) var canCopy = false
    @Published var language: DictationLanguage {
        didSet { defaults.set(language.rawValue, forKey: "language") }
    }

    let hud = HUDState()
    var statusChanged: (() -> Void)?
    var hideSettings: (() -> Void)?

    private let defaults: UserDefaults
    private let microphone: AudioCapture
    private let recognizer: LocalRecognizer
    private var keys: HotKeys?
    private var recordedTap = ModifierTap()
    private let input: TextInput
    private var target: TextInput.Focus = .unavailable
    private var transcription: Task<Void, Never>?
    private var recent: String?
    private var expiry: Timer?

    init(defaults: UserDefaults = .standard, input: TextInput = TextInput(),
         microphone: AudioCapture = Microphone(),
         models: URL = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Models")) {
        self.defaults = defaults
        self.input = input
        self.microphone = microphone
        self.recognizer = LocalRecognizer(models: models)
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(KeyboardShortcut.self, from: $0) } ?? .standard
        language = defaults.string(forKey: "language").flatMap(DictationLanguage.init) ?? .simplified
        hud.onCopy = { [weak self] in self?.copyRecent() }
        hud.onDismiss = { [weak self] in self?.clearRecent() }
    }

    func launch() {
        let keys = HotKeys()
        keys.onToggle = { [weak self] in self?.toggle() }
        keys.onCancel = { [weak self] in self?.cancel() }
        self.keys = keys
        if !keys.replace(with: shortcut) { shortcutError = "快捷键已占用，请重新录制" }
        refreshPermissions()
        statusChanged?()
    }

    func refreshPermissions() {
        let mic = microphone.permission
        let trusted = AXIsProcessTrusted()
        if mic != micPermission { micPermission = mic }
        if trusted != accessibility { accessibility = trusted }
        keys?.refreshModifierAccess()
        updateShortcutStatus()
    }

    private func updateShortcutStatus() {
        let enabled = keys?.isReady == true
        guard shortcutEnabled != enabled else { return }
        shortcutEnabled = enabled
        statusChanged?()
    }

    var shortcutStatus: String? {
        if let shortcutError { return shortcutError }
        if !choosingShortcut && !shortcutEnabled && shortcut.isModifierOnly {
            return accessibility ? "请重启 TinyType 以启用单键听写" : "请在下方允许辅助功能，以启用全局单键"
        }
        return nil
    }

    func requestMicrophone() {
        if microphone.permission == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async { self?.refreshPermissions() }
            }
        } else {
            openPrivacy("Microphone")
        }
    }

    func requestAccessibility() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        refreshPermissions()
    }

    private func openPrivacy(_ section: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(section)") {
            NSWorkspace.shared.open(url)
        }
    }

    func chooseShortcut() {
        guard session.phase == .idle else { return }
        if hud.isResult { clearRecent() }
        recordedTap = ModifierTap()
        keys?.isChoosingShortcut = true
        choosingShortcut = true
        shortcutError = nil
        pressedLabels = []
    }

    func stopChoosing() {
        recordedTap = ModifierTap()
        keys?.isChoosingShortcut = false
        choosingShortcut = false
        pressedLabels = []
        shortcutError = shortcutEnabled || shortcut.isModifierOnly ? nil : "快捷键已占用，请重新录制"
    }

    func handleShortcutEvent(_ event: NSEvent) -> Bool {
        guard choosingShortcut else { return false }
        if event.type == .flagsChanged {
            if let single = recordedTap.observe(event) {
                useShortcut(single)
            } else {
                pressedLabels = recordedTap.label.map { [$0] } ?? KeyboardShortcut.labels(for: event.modifierFlags)
            }
            return true
        }
        guard event.type == .keyDown else { return false }
        recordedTap = ModifierTap()
        if event.isARepeat { return true }
        if event.keyCode == kVK_Escape {
            stopChoosing()
        } else {
            do {
                try save(KeyboardShortcut(keyCode: event.keyCode, flags: event.modifierFlags))
            } catch {
                shortcutError = error.localizedDescription
            }
        }
        return true
    }

    func restoreShortcut() { useShortcut(.standard) }

    func useShortcut(_ key: KeyboardShortcut) {
        guard session.phase == .idle else { return }
        do { try save(key) }
        catch { shortcutError = error.localizedDescription }
    }

    private func save(_ next: KeyboardShortcut) throws {
        let data = try JSONEncoder().encode(next)
        guard keys?.replace(with: next) == true else {
            shortcutError = "此组合键已被占用，请换一个"
            return
        }
        defaults.set(data, forKey: "shortcut")
        shortcut = next
        updateShortcutStatus()
        stopChoosing()
        statusChanged?()
    }

    func toggle() {
        if choosingShortcut { stopChoosing(); return }
        hideSettings?()
        switch session.phase {
        case .idle: begin()
        case .preparing: cancel()
        case .recording: stop()
        case .transcribing: break
        }
    }

    private func begin() {
        refreshPermissions()
        clearRecent()
        if case .secure = input.current() {
            hud.notice("密码框中已停用听写", symbol: "lock.fill", warning: true)
            return
        }
        guard let id = session.begin() else { return }
        statusChanged?()
        hud.canEscape = keys?.enableEscape(true) == true
        switch micPermission {
        case .authorized: capture(id)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard let self, self.session.id == id else { return }
                    self.refreshPermissions()
                    if allowed { self.capture(id) }
                    else { self.fail(id, "请在菜单栏设置中允许麦克风") }
                }
            }
        default: fail(id, "请在菜单栏设置中允许麦克风")
        }
    }

    private func capture(_ id: UUID) {
        hud.show(.preparing)
        microphone.start(id) { [weak self] event in
            guard let self, self.session.id == id else { return }
            switch event {
            case .started:
                guard self.session.didStart(id) else { return }
                self.hud.show(.recording)
                self.statusChanged?()
            case let .level(level, seconds):
                if self.session.phase == .recording { self.hud.update(level, seconds: seconds) }
            case .timeLimit: self.stop()
            case .stopped(let samples): self.recognize(samples, id)
            case .failure(let message): self.fail(id, message)
            }
        }
    }

    private func stop() {
        guard let id = session.stop() else { return }
        microphone.stop(id, discard: false)
        target = input.current()
        hud.show(.transcribing)
        statusChanged?()
    }

    private func recognize(_ samples: [Float], _ id: UUID) {
        guard session.phase == .transcribing else { return }
        transcription = Task { [weak self, recognizer, language] in
            do {
                let result = try await recognizer.transcribe(samples, language: language)
                try Task.checkCancellation()
                self?.deliver(result, id)
            } catch is CancellationError {
                return
            } catch {
                self?.fail(id, error.localizedDescription)
            }
        }
    }

    private func deliver(_ result: String, _ id: UUID) {
        guard session.id == id, session.phase == .transcribing else { return }
        let destination = target
        finish(id)
        presentResult(result, at: destination)
    }

    func presentResult(_ result: String, at destination: TextInput.Focus) {
        guard session.phase == .idle, !result.isEmpty else { return }
        remember(result)
        switch input.deliver(result, to: destination) {
        case .pasteRequested: hud.notice("已复制 · 已请求粘贴", symbol: "doc.on.clipboard")
        case .copiedOnly: hud.notice("已复制 · 未确认粘贴", symbol: "doc.on.clipboard", warning: true)
        case .offerCopy:
            hud.canEscape = keys?.enableEscape(true) == true
            hud.show(.result(result, copyFailed: false))
        }
    }

    func cancel(quietly: Bool = false) {
        if hud.isResult { clearRecent(); return }
        guard let id = session.id else { return }
        transcription?.cancel()
        microphone.stop(id, discard: true)
        finish(id)
        if quietly { hud.hide() }
        else { hud.notice("已取消", symbol: "xmark") }
    }

    private func fail(_ id: UUID, _ message: String) {
        guard session.id == id else { return }
        finish(id)
        hud.notice(message, symbol: "exclamationmark.circle", warning: true)
    }

    private func finish(_ id: UUID) {
        session.finish(id)
        target = .unavailable
        transcription = nil
        keys?.enableEscape(false)
        statusChanged?()
    }

    private func remember(_ text: String) {
        clearRecent()
        recent = text
        canCopy = true
        expiry = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.clearRecent() }
        }
    }

    func clearRecent() {
        if hud.isResult {
            keys?.enableEscape(false)
            hud.hide()
        }
        expiry?.invalidate()
        expiry = nil
        recent = nil
        canCopy = false
    }

    func copyRecent() {
        guard let recent else { return }
        if input.copy(recent) {
            if hud.isResult { keys?.enableEscape(false) }
            hud.notice("已复制", symbol: "doc.on.doc")
        } else {
            hud.canEscape = keys?.enableEscape(true) == true
            hud.show(.result(recent, copyFailed: true))
        }
    }

    func suspend() {
        cancel(quietly: true)
        hud.hide()
        clearRecent()
        stopChoosing()
    }
}
