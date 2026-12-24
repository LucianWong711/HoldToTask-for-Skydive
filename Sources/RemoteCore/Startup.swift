import Foundation

/// Only an installed copy with an explicit, persisted opt-in may arm itself.
/// Inspection and authorization modes must remain passive.
public enum Startup: Equatable {
    case menuCheck, prepareAccess, standby, confirm, idle

    public static func select(arguments: [String], installed: Bool, optedIn: Bool) -> Self {
        if arguments.contains("--menu-check") { return .menuCheck }
        if arguments.contains("--prepare-access") { return .prepareAccess }
        if installed && optedIn { return .standby }
        return arguments.contains("--voice-test") ? .confirm : .idle
    }

    public enum Step { case wait, start, retry, ready, end }

    public static func step(expired: Bool, permitted: Bool, busy: Bool,
                            active: Bool, healthy: Bool) -> Step {
        if busy || expired { return .end }
        if !permitted { return active ? .end : .wait }
        if !active { return .start }
        return healthy ? .ready : .retry
    }
}

/// A system pause may preserve the user's standby choice, never a press or
/// session. Desktop notifications can be early, duplicated or absent.
public struct StandbyReturn {
    public private(set) var pending = false
    private var firstUnlocked: TimeInterval?
    public init() {}
    public mutating func pause(optedIn: Bool, eligible: Bool, ready: Bool) {
        firstUnlocked = nil
        pending = optedIn && eligible && (pending || ready)
    }
    public mutating func cancel() { self = StandbyReturn() }

    /// Require two recent positive observations. A screen wake alone cannot
    /// unlock a session. Long waits for login should not consume the intent.
    public mutating func takeIfReady(optedIn: Bool, atDesktop: Bool, idle: Bool,
                                     now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard pending else { return false }
        guard optedIn, idle else { cancel(); return false }
        guard atDesktop, now.isFinite else { firstUnlocked = nil; return false }
        guard let start = firstUnlocked, (0...2).contains(now - start) else {
            firstUnlocked = now
            return false
        }
        guard now - start >= 0.45 else { return false }
        cancel()
        return true
    }
}
