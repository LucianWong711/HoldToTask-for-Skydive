import Foundation

/// The owner's live timer drives these steps. A manual stop discards the
/// entire schedule. No delayed callback can silently re-enable an old session.
public struct InputRecovery {
    public enum Step: Equatable { case wait, reconnect, verify }
    private var nextAttempt: TimeInterval?
    private var verifyAt: TimeInterval?
    private var delay: TimeInterval = 1
    private var unhealthySince: TimeInterval?
    public var pending: Bool { nextAttempt != nil }
    public init() {}

    /// No remote writer and digital silence are both normal in standby.
    /// Only sustained loss of actual HAL callbacks counts as a fault.
    public mutating func stalled(healthy: Bool, at time: TimeInterval) -> Bool {
        guard !pending, !healthy else { unhealthySince = nil; return false }
        if unhealthySince == nil { unhealthySince = time }
        return time - (unhealthySince ?? time) >= 2
    }

    public mutating func lost(at time: TimeInterval) {
        unhealthySince = nil
        verifyAt = nil
        if !pending { nextAttempt = time + 0.5 }
    }

    public mutating func step(at time: TimeInterval) -> Step {
        guard let nextAttempt else { return .wait }
        if let verifyAt {
            guard time >= verifyAt else { return .wait }
            self.verifyAt = nil
            return .verify
        }
        guard time >= nextAttempt else { return .wait }
        self.nextAttempt = time + delay
        delay = min(30, delay * 2)
        return .reconnect
    }

    public mutating func started(at time: TimeInterval) {
        if pending { verifyAt = time + 0.65 }
    }
    public mutating func reset() { self = InputRecovery() }
}

/// The AX worker only reads cancellation. The main thread owns the request
/// and transfers it exactly once to the actual button press.
public final class WakeLookup: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    public init() {}
    public var cancelled: Bool { lock.withLock { stopped } }
    public func cancel() { lock.withLock { stopped = true } }

    /// A search that was never submitted must not consume the next press.
    /// This does not apply after the button was actually pressed.
    public func withdraw(_ control: inout Control) {
        cancel()
        _ = control.launchFailed()
    }
}
