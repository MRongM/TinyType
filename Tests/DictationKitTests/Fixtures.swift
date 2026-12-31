import Foundation

enum Fixtures {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static var modelFolder: URL {
        if let path = ProcessInfo.processInfo.environment["TINYTYPE_TEST_APP"] {
            return URL(fileURLWithPath: path).appendingPathComponent("Contents/Resources/Models")
        }
        return root.appendingPathComponent("Models")
    }
}
