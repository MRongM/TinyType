import Foundation

/// 只比对应用、控件和选区位置，不读取输入框正文。
public struct InputLocation<Field: Equatable>: Equatable {
    public let process: Int32
    public let field: Field
    public let selection: NSRange?

    public init(process: Int32, field: Field, selection: NSRange?) {
        self.process = process
        self.field = field
        self.selection = selection
    }

    public func permitsTyping(at current: Self?, secure: Bool) -> Bool {
        !secure && current == self
    }
}
