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


/// Re-arm only after a system suspension of an opted-in standby session.
/// A manual stop, a busy session or an invalid installation cancels this intent.
public struct StandbyReturn {
    public private(set) var pending = false
    public init() {}
    public mutating func pause(optedIn: Bool, eligible: Bool, ready: Bool) {
        pending = optedIn && eligible && (pending || ready)
    }
    public mutating func cancel() { pending = false }
    public mutating func takeIfReady(optedIn: Bool, atDesktop: Bool, idle: Bool) -> Bool {
        guard pending else { return false }
        guard optedIn, idle else { pending = false; return false }
        guard atDesktop else { return false }
        pending = false
        return true
    }
}
