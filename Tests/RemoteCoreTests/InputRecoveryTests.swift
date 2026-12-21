import Foundation
import Testing
@testable import RemoteCore

struct InputRecoveryTests {
    @Test func onlyLossCanScheduleWork() {
        var r = InputRecovery()
        r.started(at: 0)
        #expect(r.step(at: 60) == .wait)
        #expect(!r.pending)
        r.lost(at: 60)
        r.lost(at: 60.4)
        #expect(r.step(at: 60.45) == .wait)
        #expect(r.step(at: 60.5) == .reconnect)
        #expect(r.step(at: 60.51) == .wait)
        r.started(at: 60.55)
        #expect(r.step(at: 61) == .wait)
        #expect(r.step(at: 61.3) == .verify)
        r.reset()
        #expect(!r.pending)
        #expect(r.step(at: 5000) == .wait)
    }

    @Test func longOutageBacksOffAndRemainsRecoverable() {
        var r = InputRecovery()
        r.lost(at: 0)
        for time in [0.5, 1.5, 3.5, 7.5, 15.5, 31.5, 61.5, 91.5] {
            #expect(r.step(at: time - 0.01) == .wait)
            #expect(r.step(at: time) == .reconnect)
        }
        r.started(at: 91.5)
        #expect(r.step(at: 92.3) == .verify)
        r.reset()
        r.lost(at: 93)
        #expect(r.step(at: 93.5) == .reconnect)
    }

    @Test func secondFaultInvalidatesPendingVerification() {
        var r = InputRecovery()
        r.lost(at: 0)
        #expect(r.step(at: 0.5) == .reconnect)
        r.started(at: 0.5)
        r.lost(at: 0.9)
        #expect(r.step(at: 1.2) == .wait)
        #expect(r.step(at: 1.5) == .reconnect)
        r.started(at: 1.6)
        #expect(r.step(at: 2.3) == .verify)
        #expect(r.step(at: 2.4) == .wait)
        #expect(r.step(at: 3.5) == .reconnect)
    }

    @Test func manualStopCancelsAllPhases() {
        for phase in 0...2 {
            var r = InputRecovery()
            r.lost(at: 0)
            if phase > 0 { _ = r.step(at: 0.6) }
            if phase > 1 { r.started(at: 0.7) }
            r.reset()
            #expect(!r.pending)
            #expect(r.step(at: 1.4) == .wait)
            #expect(r.step(at: 60) == .wait)
        }
    }

    @Test func startupJitterAndIdleSilenceAreNotFailures() {
        var r = InputRecovery()
        let fault0 = r.stalled(healthy: false, at: 0)
        #expect(!fault0)
        let fault1_9 = r.stalled(healthy: false, at: 1.9)
        #expect(!fault1_9)
        let fault2 = r.stalled(healthy: true, at: 2)
        #expect(!fault2)
        let fault86400 = r.stalled(healthy: true, at: 86400)
        #expect(!fault86400)
        let fault86401 = r.stalled(healthy: false, at: 86401)
        #expect(!fault86401)
        let fault86403 = r.stalled(healthy: false, at: 86403)
        #expect(fault86403)
        r.lost(at: 86403)
        let fault86409 = r.stalled(healthy: false, at: 86409)
        #expect(!fault86409)
    }

    @Test func releaseDuringSearchAllowsImmediateNextLaunch() {
        var control = Control(), wake = VoiceWake()
        _ = wake.down(&control, at: 0)
        _ = wake.poll(control, at: 1, stream: true, exclusiveWriter: true, signal: 1)
        #expect(wake.poll(control, at: 300_000_000, stream: true, exclusiveWriter: true,
                          signal: 2) == [.launch])
        let old = WakeLookup()
        let press = control.press
        old.withdraw(&control)
        wake.reset(&control)
        _ = control.up()
        #expect(old.cancelled)
        #expect(control.down().contains(.launch))
        #expect(control.press > press)
        #expect(control.waitExpired(press).isEmpty)
        #expect(control.phase == .waiting)
    }

    @Test func homeWhileSearchingCannotQuitAnUnrelatedFutureTarget() {
        let lookup = WakeLookup()
        var control = Control()
        #expect(control.down().contains(.launch))
        lookup.withdraw(&control)
        #expect(control.quit().isEmpty)
        #expect(control.observe(Instance(7, Date())).isEmpty)
        #expect(lookup.cancelled)
    }

    @Test func recoveryForgetsVoiceAndDoesNotReplayReceipts() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let tail = StreamTail(file: url)
        defer { tail.close() }
        #expect(tail.begin())
        let writer = try FileHandle(forWritingTo: url)
        defer { try? writer.close() }
        let receipt = Data("ATVV STREAM START session=1\n".utf8)
        try writer.write(contentsOf: receipt)
        tail.down(at: 0)
        #expect(tail.poll(at: 0.05) && tail.witness.active)
        tail.close()
        #expect(!tail.witness.active)
        #expect(tail.begin())
        try writer.write(contentsOf: receipt)
        #expect(tail.begin())
        tail.down(at: 1)
        #expect(tail.poll(at: 1.02) && !tail.witness.active)
        try writer.write(contentsOf: Data("ATVV STREAM START session=2\n".utf8))
        #expect(tail.poll(at: 1.04) && tail.witness.active)
    }

    @Test func voiceStateRequiresNewDownAfterTapRebuild() {
        var state = BridgeKeyState()
        func send(_ down: Bool, repeatKey: Bool = false) {
            _ = state.accept(marker: BridgeKeyState.marker, code: 105, pid: 123,
                             bundleID: BridgeKeyState.bundleID, down: down,
                             repeating: repeatKey, modified: false)
        }
        send(true)
        #expect(state.voiceDown)
        state = BridgeKeyState()
        send(true, repeatKey: true)
        #expect(!state.voiceDown)
        send(false)
        #expect(!state.voiceDown)
        send(true)
        #expect(state.voiceDown)
        send(false)
        #expect(!state.voiceDown)
    }
}
