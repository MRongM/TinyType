#if DEBUG
import SwiftUI

@MainActor
enum RenderPreviews {
    static func run() throws {
        let folder = URL(fileURLWithPath: "build/Previews", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = DictationController()
        for scheme in [ColorScheme.light, .dark] {
            let view = SettingsView(model: model).environment(\.colorScheme, scheme)
            try write(view, folder.appendingPathComponent("settings-\(scheme).png"))
        }
        model.chooseShortcut()
        try write(SettingsView(model: model).environment(\.colorScheme, .light), folder.appendingPathComponent("record-shortcut.png"))
        model.hud.canEscape = true
        model.hud.show(.recording)
        for sample: CGFloat in [0.12,0.18,0.28,0.21,0.16,0.45,0.88,0.72,0.58,0.25,0.16,0.06,
                                0.28,0.42,0.63,0.55,0.47,0.77,0.50,0.14,0.08,0.26,0.41,0.21] {
            model.hud.update(sample, seconds: 12)
        }
        try write(HUDView(state: model.hud), folder.appendingPathComponent("listening.png"))
        model.hud.show(.result("明天下午两点在会议室见。请记得带上上次讨论的设计稿。", copyFailed: false))
        try write(HUDView(state: model.hud), folder.appendingPathComponent("copy-result.png"))

        let iconset = folder.appendingPathComponent("TinyType.iconset", isDirectory: true)
        try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                let length = CGFloat(size)
                let icon = SoundMark(size: length * 0.825)
                    .shadow(color: .black.opacity(0.16), radius: length * 0.022, y: length * 0.025)
                    .frame(width: length, height: length)
                try write(icon, iconset.appendingPathComponent(name), scale: CGFloat(scale))
            }
        }
    }

    private static func write<Content: View>(_ content: Content, _ url: URL, scale: CGFloat = 2) throws {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
#endif
