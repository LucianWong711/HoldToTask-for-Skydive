import CoreAudio
import Testing
@testable import RemoteCore

struct DormantProbeTests {
    @Test func requiresCompleteWindowInventoryWithoutAnyTargetLayer() {
        #expect(DormantProbe.noVisibleWindow(pid: 42, owners: [1, 9, 9]))
        for owners: [pid_t?] in [[], [1, 42], [42, 1], [1, nil], [0], [-1]] {
            #expect(!DormantProbe.noVisibleWindow(pid: 42, owners: owners))
        }
        #expect(!DormantProbe.noVisibleWindow(pid: 0, owners: [1]))
    }

    private func idle(_ state: UInt32?, owner: pid_t?) -> Bool {
        DormantProbe.captureIdle([1, 2, 3], controller: 15, running: {
            $0 == 1 ? 0 : $0 == 2 ? 1 : state
        }, pid: { $0 == 2 ? 15 : owner })
    }

    @Test func onlyTheRelayMayBeReading() {
        #expect(idle(0, owner: nil))
        #expect(idle(1, owner: 15))
        // Skydive, replayd, and all other concurrent capture block a retry.
        for owner: pid_t? in [42, 37, 0, -1, nil] {
            #expect(!idle(1, owner: owner))
        }
    }

    @Test func missingOrMalformedHALStateIsInconclusive() {
        #expect(!idle(nil, owner: 15))
        #expect(!idle(2, owner: 15))
        for clients: [AudioObjectID] in [[], [0], [2, 0]] {
            #expect(!DormantProbe.captureIdle(clients, controller: 15,
                                              running: { _ in 0 }, pid: { _ in nil }))
        }
    }
}
