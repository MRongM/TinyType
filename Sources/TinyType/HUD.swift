import SwiftUI

@MainActor
final class HUDState: ObservableObject {
    enum Mode: Equatable {
        case preparing, recording, transcribing
        case notice(String, symbol: String, warning: Bool)
        case result(String, copyFailed: Bool)
    }
    @Published private(set) var mode: Mode = .preparing
    @Published private(set) var levels = Array(repeating: CGFloat(0), count: 24)
    @Published private(set) var seconds = 0
    @Published var canEscape = false
    var onVisibility: ((Bool) -> Void)?
    var onCopy: (() -> Void)?
    var onDismiss: (() -> Void)?
    var isResult: Bool {
        if case .result = mode { return true }
        return false
    }
    var size: NSSize { NSSize(width: 408, height: isResult ? 199 : 86) }
    private var dismissal: Timer?

    func show(_ mode: Mode) {
        dismissal?.invalidate()
        dismissal = nil
        if mode == .recording {
            levels = Array(repeating: 0, count: 24)
            seconds = 0
        }
        self.mode = mode
        onVisibility?(true)
    }

    func update(_ level: CGFloat, seconds: Int) {
        levels.removeFirst()
        levels.append(level)
        if self.seconds != seconds { self.seconds = seconds }
    }

    func notice(_ text: String, symbol: String, warning: Bool = false) {
        show(.notice(text, symbol: symbol, warning: warning))
        dismissal = Timer.scheduledTimer(withTimeInterval: warning ? 3.6 : 1.15, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
    }

    func hide() {
        dismissal?.invalidate()
        dismissal = nil
        onVisibility?(false)
        if isResult { mode = .preparing }
    }
}

struct HUDView: View {
    @ObservedObject var state: HUDState
    private let mint = Color(red: 0.39, green: 0.94, blue: 0.77)
    private var isNotice: Bool {
        if case .notice = state.mode { return true }
        return false
    }

    var body: some View {
        if case let .result(text, failed) = state.mode {
            resultCard(text, failed: failed)
        } else {
            indicator
        }
    }

    private func resultCard(_ text: String, failed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "waveform").foregroundStyle(mint)
                Text("转写完成").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { state.onDismiss?() } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(.white.opacity(0.09), in: Circle())
                }
                .accessibilityLabel("关闭并清除转写")
            }
            Text(verbatim: text)
                .font(.system(size: 15)).lineSpacing(2).lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 55, maxHeight: 60, alignment: .topLeading)
                .privacySensitive()
            HStack {
                Text(failed ? "复制失败，请重试" : (state.canEscape ? "未自动粘贴 · Esc 关闭" : "未自动粘贴"))
                    .font(.system(size: 12)).foregroundStyle(failed ? Color.orange : .white.opacity(0.68))
                Spacer()
                Button { state.onCopy?() } label: {
                    Label("复制", systemImage: "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.04, green: 0.15, blue: 0.14))
                        .frame(width: 87, height: 31)
                        .background(mint, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("复制完整转写")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.vertical, 14).padding(.horizontal, 17)
        .frame(width: 372, height: 163)
        .background(Color(red: 0.058, green: 0.102, blue: 0.11), in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
        .frame(width: state.size.width, height: state.size.height)
        .preferredColorScheme(.dark)
    }

    private var indicator: some View {
        HStack(spacing: 13) {
            switch state.mode {
            case .result: EmptyView()
            case .preparing:
                ProgressView().controlSize(.small).tint(mint)
                Text("正在启动麦克风")
            case .recording:
                Image(systemName: "mic.fill").foregroundStyle(mint)
                HStack(alignment: .center, spacing: 2.8) {
                    ForEach(state.levels.indices, id: \.self) { index in
                        Capsule()
                            .fill(mint.opacity(0.40 + Double(index) / 40))
                            .frame(width: 2.8, height: 3 + 25 * state.levels[index])
                    }
                }
                Text(String(format: "%02d:%02d", state.seconds / 60, state.seconds % 60))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
            case .transcribing:
                ProgressView().controlSize(.small).tint(mint)
                Text("正在本地转写")
            case let .notice(text, symbol, warning):
                Image(systemName: symbol).foregroundStyle(warning ? Color.orange : mint)
                Text(text).lineLimit(1).minimumScaleFactor(0.86)
            }
            if !isNotice && state.canEscape {
                Text("esc").font(.system(size: 11, weight: .medium, design: .rounded))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .frame(height: 50)
        .background(Color(red: 0.058, green: 0.102, blue: 0.11).opacity(0.97), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
        .frame(width: 408, height: 86)
        .preferredColorScheme(.dark)
    }
}

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class HUDHost: NSHostingView<HUDView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class HUDPresenter {
    private let panel: NSPanel
    private let state: HUDState

    init(state: HUDState) {
        self.state = state
        panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: state.size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = HUDHost(rootView: HUDView(state: state))
        host.sizingOptions = []
        panel.contentView = host
        state.onVisibility = { [weak self] in self?.setVisible($0) }
    }

    private func setVisible(_ visible: Bool) {
        guard visible else { panel.orderOut(nil); return }
        panel.ignoresMouseEvents = !state.isResult
        if panel.isVisible && panel.frame.size == state.size { return }
        let screen = (panel.isVisible ? panel.screen : nil)
            ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        panel.setContentSize(state.size)
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 26))
        }
        panel.orderFrontRegardless()
    }
}
