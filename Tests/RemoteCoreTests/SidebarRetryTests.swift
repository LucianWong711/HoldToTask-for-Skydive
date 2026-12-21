import Foundation
import Testing
@testable import RemoteCore

struct SidebarRetryTests {
    /// Fake time lets the tests exercise a long restore without AppKit,
    /// launching a host or sending any accessibility actions.
    private final class Probe {
        var elapsed: TimeInterval = 0
        var valid = true
        var attempts = 0
        var notices = 0

        func find(waking: Bool = true, duringWait: () -> Void = {},
                  search: () -> Int?) -> Int? {
            SidebarRetry.find(until: SidebarRetry.wakeBudget, waking: waking,
                              now: { self.elapsed },
                              sleep: { self.elapsed += $0; duringWait() },
                              valid: { self.valid },
                              search: { _ in self.attempts += 1; return search() },
                              onRetry: { self.notices += 1 })
        }
    }

    @Test func lastScanCannotRequestAnUnobservableReveal() {
        var delays: [TimeInterval?] = []
        let _: Int? = SidebarRetry.find(until: 7, waking: true, now: { 0 }, sleep: { _ in },
                                        valid: { true }, search: { delays.append($0); return nil },
                                        onRetry: {})
        #expect(delays == [0.35, 0.6, 0.9, 0.95, 0.95, 0.95, 0.95, 0.8, nil])
    }

    @Test func immediateMatchDoesNotRetry() {
        let probe = Probe()
        let found = probe.find { 7 }
        #expect(found == 7)
        #expect(probe.elapsed == 0 && probe.notices == 0 && probe.attempts == 1)
    }

    @Test func restoredSidebarAppearingLateIsFoundOnce() {
        let probe = Probe()
        var hits = 0
        let found = probe.find {
            guard probe.elapsed >= 5 else { return nil }
            hits += 1
            return 7
        }
        #expect(found == 7 && hits == 1)
        #expect(probe.notices == 1 && probe.elapsed < 7)
    }

    @Test func missingButtonHasBoundedAttemptsAndTime() {
        let probe = Probe()
        let found = probe.find { nil }
        #expect(found == nil && probe.notices == 1)
        #expect(probe.attempts == 9 && probe.elapsed >= 6 && probe.elapsed < 7)
    }

    @Test func coldStartupDoesNotResetDeadline() {
        let probe = Probe()
        probe.elapsed = 6.85
        let found = probe.find { nil }
        #expect(found == nil && probe.attempts == 1 && probe.notices == 0)
        #expect(probe.elapsed == 6.85)
    }

    @Test func cancellationBeforeSearchAndDuringBackoffStopsLookup() {
        let before = Probe()
        before.valid = false
        let stale = before.find { 7 }
        #expect(stale == nil && before.attempts == 0 && before.notices == 0)
        let during = Probe()
        let found = during.find(duringWait: { during.valid = false }) {
            during.attempts == 1 ? nil : 7
        }
        #expect(found == nil && during.attempts == 1 && during.notices == 1)
    }

    @Test func staleOrLateResultsAreRejectedEvenOnMatch() {
        let stale = Probe()
        let first = stale.find { stale.valid = false; return 7 }
        #expect(first == nil && stale.notices == 0)
        let slow = Probe()
        let second = slow.find { slow.elapsed = SidebarRetry.wakeBudget; return 7 }
        #expect(second == nil && slow.notices == 0)
    }

    @Test func diagnosticCheckRemainsShortAndPassive() {
        let probe = Probe()
        let found = probe.find(waking: false) { nil }
        #expect(found == nil && probe.attempts == 2 && probe.notices == 0)
        #expect(probe.elapsed < 0.5)
    }
}
