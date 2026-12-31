import AppKit

@main
enum TinyTypeApp {
    @MainActor
    static func main() throws {
        let application = NSApplication.shared
        #if DEBUG
        if CommandLine.arguments.contains("--render") {
            application.setActivationPolicy(.prohibited)
            try RenderPreviews.run()
            return
        }
        #endif
        application.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
