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
