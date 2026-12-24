import Foundation
import Testing
@testable import RemoteCore

struct VoiceWakeTests {
    let start: UInt64 = 1_000_000_000
    let first: UInt64 = 1_060_000_000
    let ready: UInt64 = 1_250_000_000
    let target = Instance(17, Date(timeIntervalSince1970: 1))

    @Test func requiresHoldStartExclusiveWriterAndFreshSample() {
        for flags in 0..<16 {
            var c = Control(), gate = VoiceWake()
            #expect(gate.down(&c, at: start) == [.closeGate, .cancelAudio])
            let stream = flags & 1 != 0
            let writer = flags & 2 != 0
            let sample = flags & 4 != 0 ? first + 1 : first - 1
            let tick = flags & 8 != 0 ? ready : ready - 1
            #expect(gate.poll(c, at: first, stream: stream, exclusiveWriter: writer, signal: nil).isEmpty)
            let effects = gate.poll(c, at: tick, stream: stream, exclusiveWriter: writer, signal: sample)
            #expect(effects == (flags == 15 ? [.launch] : []))
            #expect(gate.poll(c, at: tick, stream: stream, exclusiveWriter: writer, signal: sample).isEmpty)
        }
    }

    @Test func quickReleaseOrHomeWithdrawsOnlyDeferredLaunch() {
        for home in [true, false] {
            var c = Control(), gate = VoiceWake()
            _ = gate.down(&c, at: start)
            _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: first)
            gate.reset(&c)
            if home { #expect(c.quit().isEmpty) }
            #expect(gate.poll(c, at: ready, stream: true, exclusiveWriter: true, signal: ready).isEmpty)
            _ = c.up()
            _ = gate.down(&c, at: start)
            _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: nil)
            #expect(gate.poll(c, at: ready, stream: true, exclusiveWriter: true, signal: first) == [.launch])
            gate.reset(&c)
            _ = c.up()
            _ = c.quit()
            #expect(c.observe(target).contains(.requestQuit(target)))
        }
    }

    @Test func expiredOrInterruptedPressCannotLaunch() {
        var c = Control(), gate = VoiceWake()
        _ = gate.down(&c, at: start)
        _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: first)
        _ = gate.poll(c, at: ready, stream: true, exclusiveWriter: false, signal: first)
        #expect(gate.poll(c, at: ready + 1, stream: true, exclusiveWriter: true, signal: first).isEmpty)
        let expired = start + 12_000_000_000
        #expect(gate.poll(c, at: expired, stream: true, exclusiveWriter: true, signal: expired).isEmpty)
        _ = c.waitExpired(c.press)
        gate.reset(&c)
        _ = c.up()
        #expect(c.down().contains(.launch))
    }

    @Test func retryDuringOldClickTimeoutRequiresFreshAudioAndSkipsLateTarget() {
        for lateTarget in [true, false] {
            var c = Control(), gate = VoiceWake()
            _ = gate.down(&c, at: start)
            _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: first)
            #expect(gate.poll(c, at: ready, stream: true, exclusiveWriter: true, signal: first) == [.launch])
            gate.reset(&c)
            _ = c.up()
            let offset: UInt64 = 15_000_000_000
            _ = gate.down(&c, at: start + offset)
            _ = gate.poll(c, at: first + offset, stream: true, exclusiveWriter: true, signal: first)
            #expect(c.launchExpired(1).isEmpty)
            #expect(c.phase == .waiting)
            #expect(gate.poll(c, at: ready + offset, stream: true, exclusiveWriter: true, signal: first).isEmpty)
            if lateTarget { _ = c.observe(target) }
            let retry = gate.poll(c, at: ready + offset, stream: true, exclusiveWriter: true, signal: first + offset)
            #expect(retry == (lateTarget ? [] : [.launch]))
            #expect(gate.poll(c, at: ready + offset + 1, stream: true, exclusiveWriter: true, signal: first + offset).isEmpty)
        }
    }

    @Test func withdrawingNewHoldPreservesHomeForPreviousClick() {
        for reachedLookup in [true, false] {
            var c = Control(), gate = VoiceWake()
            _ = c.down(); _ = c.up() // submitted, no process yet
            _ = gate.down(&c, at: start)
            if reachedLookup {
                _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: first)
                #expect(gate.poll(c, at: ready, stream: true, exclusiveWriter: true, signal: first) == [.launch])
                WakeLookup().withdraw(&c)
            }
            gate.reset(&c)
            _ = c.up()
            _ = c.quit()
            #expect(c.observe(target).contains(.requestQuit(target)))
        }
    }

    @Test func existingApplicationDoesNotRelaunchAndStillNeedsHoldForCue() {
        var c = Control(), gate = VoiceWake()
        _ = c.observe(target)
        _ = gate.down(&c, at: start)
        _ = gate.poll(c, at: first, stream: true, exclusiveWriter: true, signal: first)
        #expect(!gate.qualified(at: ready - 1, signal: first))
        #expect(gate.poll(c, at: ready, stream: true, exclusiveWriter: true, signal: first).isEmpty)
        #expect(gate.qualified(at: ready, signal: first))
        #expect(!gate.qualified(at: ready, signal: nil))
    }
}
