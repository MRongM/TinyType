import Foundation

public struct DictationSession {
    public enum Phase { case idle, preparing, recording, transcribing }
    public private(set) var phase: Phase = .idle
    public private(set) var id: UUID?

    public init() {}

    public mutating func begin() -> UUID? {
        guard phase == .idle else { return nil }
        id = UUID()
        phase = .preparing
        return id
    }

    public mutating func didStart(_ ticket: UUID) -> Bool {
        guard ticket == id, phase == .preparing else { return false }
        phase = .recording
        return true
    }

    public mutating func stop() -> UUID? {
        guard phase == .recording else { return nil }
        phase = .transcribing
        return id
    }

    @discardableResult
    public mutating func finish(_ ticket: UUID) -> Bool {
        guard ticket == id else { return false }
        phase = .idle
        id = nil
        return true
    }
}
