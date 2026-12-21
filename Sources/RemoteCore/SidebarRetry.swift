import Foundation

/// Search only. The owner of the physical hold must still validate the result
/// on the main thread before performing the one permitted button press.
public enum SidebarRetry {
    public static let wakeBudget: TimeInterval = 7

    public static func find<Item>(
        until deadline: TimeInterval, waking: Bool,
        now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: (TimeInterval) -> Void = Thread.sleep(forTimeInterval:),
        valid: () -> Bool, search: () -> Item?, onRetry: () -> Void
    ) -> Item? {
        // Keep the quick initial checks. A restored Electron window can need
        // several more seconds to expose its sidebar. Never extend the deadline.
        let firstRetry = 0.35
        let delays = waking ? [0, firstRetry, 0.6, 0.9, 0.95, 0.95, 0.95, 0.95, 0.8] : [0, firstRetry]
        func current() -> Bool {
            // Signature validation itself can take time.
            now() < deadline && valid() && now() < deadline
        }
        for (attempt, delay) in delays.enumerated() {
            guard now() + delay < deadline else { return nil }
            if delay > 0 { sleep(delay) }
            guard current() else { return nil }
            let item = search()
            guard current() else { return nil }
            if let item { return item }
            if waking && attempt == 0 && now() + firstRetry < deadline { onRetry() }
        }
        return nil
    }
}
