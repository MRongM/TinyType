import SwiftUI
import DictationKit

struct SoundMark: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.08, green: 0.68, blue: 0.54),
                                              Color(red: 0.00, green: 0.36, blue: 0.33)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            HStack(spacing: size * 0.065) {
                ForEach(Array([0.19, 0.42, 0.62, 0.34, 0.17].enumerated()), id: \.offset) { index, height in
                    Capsule()
                        .fill(index == 4 ? Color(red: 0.77, green: 1.0, blue: 0.58) : .white)
                        .frame(width: size * 0.075, height: size * height)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SettingsView: View {
    @ObservedObject var model: DictationController
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var accent: Color {
        dark ? Color(red: 0.40, green: 0.91, blue: 0.75) : Color(red: 0, green: 0.40, blue: 0.34)
    }
    private var label: Color { dark ? .white : Color(red: 0.07, green: 0.13, blue: 0.14) }
    private var secondary: Color { dark ? .white.opacity(0.68) : Color(red: 0.33, green: 0.39, blue: 0.40) }
    private var base: Color { dark ? Color(white: 0.118) : Color(red: 0.977, green: 0.982, blue: 0.98) }
    private var panel: Color { dark ? Color(white: 0.16) : .white }
    private var stroke: Color { label.opacity(dark ? 0.13 : 0.10) }
    private var idle: Bool { model.session.phase == .idle }

    var body: some View {
        VStack(spacing: 18) {
            header
            keyboard
            options
            footer
        }
        .padding(.horizontal, 26)
        .padding(.top, 34)
        .padding(.bottom, 21)
        .frame(width: 516)
        .foregroundStyle(label)
        .background(base)
        .tint(accent)
    }

    private var header: some View {
        HStack(spacing: 12) {
            SoundMark(size: 39)
                .shadow(color: accent.opacity(0.14), radius: 5, y: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text("TinyType").font(.system(size: 21, weight: .bold, design: .rounded))
                Text("本地语音输入").font(.system(size: 12)).foregroundStyle(secondary)
            }
            Spacer()
            Label("完全离线", systemImage: "lock.shield.fill")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(accent)
        }
    }

    private var keyboard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("听写快捷键").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("恢复默认", action: model.restoreShortcut)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent)
                    .disabled(model.shortcut == .standard || !idle || model.choosingShortcut)
                    .opacity(model.shortcut == .standard ? 0.48 : 1)
            }
            .frame(height: 18)
            keyGroup.frame(height: 86)
            Text(shortcutHint)
                .font(.system(size: 13))
                .foregroundStyle(model.shortcutStatus == nil ? secondary : (dark ? Color.orange : Color(red: 0.69, green: 0.23, blue: 0.08)))
                .frame(height: 20)
                .lineLimit(1).minimumScaleFactor(0.85)
            HStack(spacing: 9) {
                if !model.choosingShortcut {
                    preset(.rightOption)
                    preset(.rightCommand)
                }
                Button {
                    if model.choosingShortcut { model.stopChoosing() } else { model.chooseShortcut() }
                } label: {
                    Label(model.choosingShortcut ? "取消录制" : "录制快捷键",
                          systemImage: model.choosingShortcut ? "xmark" : "keyboard")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .frame(minWidth: 122, minHeight: 33)
                        .background(Color(red: 0.015, green: 0.415, blue: 0.35),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .buttonStyle(.plain)
            .disabled(!idle).opacity(idle ? 1 : 0.5)
            .padding(.top, 14)
        }
        .padding(.horizontal, 20).padding(.top, 17).padding(.bottom, 20)
        .background(accent.opacity(dark ? 0.095 : 0.058), in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17)
            .strokeBorder(accent.opacity(model.choosingShortcut ? 0.9 : 0.19), lineWidth: model.choosingShortcut ? 1.5 : 1))
    }

    private func preset(_ shortcut: DictationKit.KeyboardShortcut) -> some View {
        let selected = model.shortcut == shortcut
        return Button { model.useShortcut(shortcut) } label: {
            HStack(spacing: 5) {
                if selected { Image(systemName: "checkmark").fontWeight(.semibold) }
                Text(shortcut.keyLabels.joined())
            }
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 11)
            .frame(minWidth: 105, minHeight: 33)
            .foregroundStyle(selected ? accent : label)
            .background(panel, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? accent : stroke))
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var shortcutHint: String {
        if let error = model.shortcutStatus { return error }
        if model.choosingShortcut { return "轻按并松开单个键，或按组合键，Esc 取消" }
        if !idle { return "结束本次听写后可以更改快捷键" }
        return "轻按一次开始，第二次自动粘贴 · 无输入框时可选择复制"
    }

    @ViewBuilder private var keyGroup: some View {
        if model.choosingShortcut && model.pressedLabels.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                Text("请按下快捷键").font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(accent).padding(.horizontal, 22).frame(height: 52)
            .background(panel.opacity(0.6), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11)
                .strokeBorder(accent.opacity(0.55), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4])))
        } else {
            let labels = model.choosingShortcut ? model.pressedLabels : model.shortcut.keyLabels
            HStack(spacing: 10) {
                ForEach(labels.indices, id: \.self) { i in
                    let key = labels[i]
                    Text(key)
                        .font(.system(size: key.count > 1 ? 17 : 24, weight: .medium, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, labels.count == 1 ? 19 : 9)
                        .frame(minWidth: key == "空格" ? 109 : 55, minHeight: 49)
                        .background(panel, in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(stroke))
                        .compositingGroup()
                        .shadow(color: .black.opacity(dark ? 0.32 : 0.115), radius: 0, y: 3)
                        .shadow(color: .black.opacity(0.05), radius: 4, y: 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(labels.joined(separator: " + "))
        }
    }

    private var options: some View {
        VStack(spacing: 0) {
            settingRow(icon: "globe", title: "识别语言") {
                HStack(spacing: 2) {
                    ForEach(DictationLanguage.allCases) { language in
                        let selected = language == model.language
                        Button { model.language = language } label: {
                            Text(language.title)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? accent : secondary)
                                .padding(.horizontal, 8).frame(height: 25)
                                .background(selected ? panel : .clear, in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(label.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
                .disabled(!idle || model.choosingShortcut)
                .help("自动模式为每次录音选择中文或英文")
            }
            Divider().padding(.leading, 46)
            settingRow(icon: "mic", title: "麦克风", detail: "用于录制语音") {
                permissionButton(granted: model.micPermission == .authorized,
                                 label: model.micPermission == .notDetermined ? "允许录音" : "打开设置",
                                 action: model.requestMicrophone)
            }
            Divider().padding(.leading, 46)
            settingRow(icon: "text.cursor", title: "辅助功能", detail: "用于全局单键和自动粘贴") {
                permissionButton(granted: model.accessibility, label: "允许访问", action: model.requestAccessibility)
            }
        }
        .padding(.vertical, 2)
        .background(panel, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(stroke))
    }

    private func permissionButton(granted: Bool, label: String, action: @escaping () -> Void) -> some View {
        Group {
            if granted {
                Label("已允许", systemImage: "checkmark.circle.fill").foregroundStyle(accent)
            } else {
                Button(action: action) {
                    Text(label).foregroundStyle(accent)
                        .padding(.horizontal, 12).frame(height: 26)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .disabled(model.choosingShortcut || !idle)
            }
        }
        .font(.system(size: 12, weight: .medium))
    }

    private func settingRow<Content: View>(icon: String, title: String, detail: String? = nil,
                                           @ViewBuilder trailing: () -> Content) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium))
                .frame(width: 19).foregroundStyle(secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail { Text(detail).font(.system(size: 11.5)).foregroundStyle(secondary) }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 17)
        .frame(height: detail == nil ? 46 : 56)
    }

    private var footer: some View {
        HStack(spacing: 11) {
            if model.canCopy {
                Button(action: model.copyRecent) { Label("复制上次转写", systemImage: "doc.on.doc") }
                    .foregroundStyle(accent)
                Button("清除", action: model.clearRecent).foregroundStyle(secondary)
            } else {
                Text("按 Esc 取消听写 · 不保存录音").foregroundStyle(secondary)
            }
            Spacer()
            Button("退出 TinyType") { NSApp.terminate(nil) }.foregroundStyle(secondary)
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .frame(height: 18)
    }
}
