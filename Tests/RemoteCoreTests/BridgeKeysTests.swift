import Testing
@testable import RemoteCore

// Input is entirely simulated. These tests never create a CGEventTap.
private extension BridgeKeyState {
    func nativeRepeat(marker: Int64 = 0, down: Bool = true, repeating: Bool = true,
                      modified: Bool = false, pid: Int64 = 0, stateID: Int64 = 1,
                      keyboardType: Int64 = 40, code: Int64 = 96) -> Bool {
        suppressNativeRepeat(marker: marker, down: down, repeating: repeating, modified: modified,
                             pid: pid, stateID: stateID, keyboardType: keyboardType, code: code)
    }

    mutating func sample(_ code: Int64 = 105, down: Bool = true, repeatKey: Bool = false,
                         modified: Bool = false, pid: Int32 = 40, marker: Int64 = 0x5849414F,
                         sender: String? = "com.kingwell.XiaomiRemoteBridgeMac") -> Decision {
        accept(marker: marker, code: code, pid: pid, bundleID: sender, down: down,
               repeating: repeatKey, modified: modified)
    }
}

struct BridgeKeysTests {
    @Test func nativeRepeatNeedsAValidatedBridgeHold() {
        var state = BridgeKeyState()
        #expect(!state.nativeRepeat())
        _ = state.sample(sender: "org.example.editor")
        _ = state.sample(107)
        _ = state.sample(113)
        #expect(!state.nativeRepeat())
        _ = state.sample()
        #expect(state.nativeRepeat())
        #expect(state.nativeRepeat())
        _ = state.sample(down: false)
        #expect(!state.nativeRepeat())
    }

    @Test func passesPhysicalEdgesAndOtherRepeatsDuringHold() {
        var state = BridgeKeyState()
        _ = state.sample()
        #expect(!state.nativeRepeat(repeating: false))
        #expect(!state.nativeRepeat(down: false))
        #expect(!state.nativeRepeat(modified: true))
        #expect(!state.nativeRepeat(marker: 1))
        #expect(!state.nativeRepeat(pid: 40))
        #expect(!state.nativeRepeat(stateID: 0))
        #expect(!state.nativeRepeat(keyboardType: 41))
        #expect(!state.nativeRepeat(code: 105))
        #expect(!state.nativeRepeat(code: 36))
        #expect(state.nativeRepeat())
    }

    @Test func rejectsUnrelatedKeysAndSenders() {
        var state = BridgeKeyState()
        let rejected = [
            state.sample(marker: 0), state.sample(107, sender: "org.example.editor"),
            state.sample(113, sender: nil), state.sample(pid: 0), state.sample(pid: -1),
            state.sample(36), state.sample(105, modified: true)
        ]
        #expect(rejected.allSatisfy { $0 == .pass })
        #expect(state.owner == nil)
    }

    @Test func voiceHoldsDeliverOnePairEach() {
        var state = BridgeKeyState()
        let results = [
            state.sample(down: false), state.sample(repeatKey: true),
            state.sample(), state.sample(), state.sample(repeatKey: true),
            state.sample(down: false, sender: nil), state.sample(down: false),
            state.sample(down: false), state.sample(pid: 41), state.sample(down: false, pid: 41)
        ]
        #expect(results == [
            .consume(nil), .consume(nil),
            .consume(.down), .consume(nil), .consume(nil),
            .pass, .consume(.up), .consume(nil), .consume(.down), .consume(.up)
        ])
        #expect(state.owner == nil)
    }

    @Test func homeDuringHoldCannotCauseAnotherWakeUntilRelease() {
        var state = BridgeKeyState()
        let results = [
            state.sample(), state.sample(107), state.sample(107), state.sample(107, down: false),
            state.sample(), state.sample(down: false), state.sample()
        ]
        #expect(results == [
            .consume(.down), .consume(.quit), .consume(nil), .consume(nil),
            .consume(nil), .consume(.up), .consume(.down)
        ])
    }

    @Test func menuOnlyReplaysOnFirstDown() {
        var state = BridgeKeyState()
        let results = [
            state.sample(113), state.sample(113, repeatKey: true), state.sample(113),
            state.sample(113, down: false), state.sample(113)
        ]
        #expect(results == [
            .consume(.replay), .consume(nil), .consume(nil), .consume(nil), .consume(.replay)
        ])
    }

    @Test func replacementProcessCannotInheritAHold() {
        var state = BridgeKeyState()
        let first = state.sample()
        #expect(first == .consume(.down))
        #expect(state.owner == 40)
        let replacement = state.sample(down: false, pid: 41)
        #expect(replacement == .consume(.lost))
    }
}
