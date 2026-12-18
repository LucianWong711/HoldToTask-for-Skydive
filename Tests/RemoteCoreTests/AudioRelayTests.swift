import Darwin
import Testing
@testable import RemoteCore

/// Synthetic interleaved floats only. No HAL enumeration, permissions or audio units.
struct AudioRelayTests {
    private func packet(_ values: [Float]) -> [Float] {
        values.flatMap { [$0, -$0] + [Float](repeating: 0.99, count: 14) }
    }

    private func input(_ gate: inout RelayGate, _ samples: [Float], _ now: UInt64) {
        let data = packet(samples)
        data.withUnsafeBufferPointer { gate.receive($0.baseAddress!, frames: samples.count, at: now) }
    }

    private func output(_ gate: inout RelayGate, _ frames: Int, _ now: UInt64) -> [Float] {
        var dst = [Float](repeating: 0, count: frames * 2)
        gate.render(&dst, frames: frames, at: now)
        return dst
    }

    private func primed() -> RelayGate {
        var gate = RelayGate(capacity: 4)
        input(&gate, [0.5], 1)
        _ = output(&gate, 1, 2)
        return gate
    }

    @Test func defaultClosedAndNoGreetingOrEarlierSamplesEscape() {
        var gate = RelayGate(capacity: 4)
        #expect(!gate.healthy(at: 1))
        input(&gate, [0.1], 1)
        #expect(!gate.healthy(at: 2))
        let silent = output(&gate, 1, 2)
        #expect(silent == [0, 0])
        #expect(gate.healthy(at: 2))
        #expect(!gate.open(at: 2))
        input(&gate, [0.4], 3)
        gate.arm(at: 4)
        let inFlight = packet([0.5])
        inFlight.withUnsafeBufferPointer { gate.receive($0.baseAddress!, frames: 1, at: 5, started: 3) }
        input(&gate, [0.6, 0.8], 5)
        let stereo = output(&gate, 3, 6)
        #expect(stereo == [0.6, -0.6, 0.8, -0.8, 0, 0])
        input(&gate, [0.2], 7)
        gate.close()
        gate.arm(at: 8)
        let flushed = output(&gate, 2, 9)
        #expect(flushed == [0, 0, 0, 0])
    }

    @Test func digitalSilenceAndOtherChannelsCannotProveMicArrival() {
        var gate = RelayGate(capacity: 4)
        input(&gate, [0, 0], 5)
        #expect(gate.signalAt == nil)
        input(&gate, [0.000001], 6)
        #expect(gate.signalAt == 6)
        gate.close()
        #expect(gate.signalAt == nil)
    }

    @Test func stereoToWideBusWritesOnlyFirstPair() {
        var gate = primed()
        gate.arm(at: 10)
        let input: [Float] = [0.1, 0.2, 0.3, 0.4]
        input.withUnsafeBufferPointer { gate.receive($0.baseAddress!, frames: 2, at: 11, stride: 2) }
        var output = [Float](repeating: 0, count: 32)
        gate.render(&output, frames: 2, at: 12, stride: 16)
        #expect(Array(output.prefix(2)) == [0.1, 0.2])
        #expect(Array(output[16...17]) == [0.3, 0.4])
        #expect(output.filter { $0 != 0 }.count == 4)
    }

    @Test func fifoBoundsLatencyAndDoesNotRepeatOldSamples() {
        var gate = primed()
        gate.arm(at: 3)
        input(&gate, [0.1, 0.2, 0.3, 0.4, 0.5], 4)
        let first = output(&gate, 1, 5)
        #expect(first == [0.2, -0.2])
        let rest = output(&gate, 4, 6)
        #expect(rest == [0.3, -0.3, 0.4, -0.4, 0.5, -0.5, 0, 0])
    }

    @Test func staleLeaseOrDeviceLossRequiresExplicitReset() {
        for reason in ["source", "sink", "lease", "route", "invalid"] {
            var gate = primed()
            let step = RelayGate.timeout / 2
            gate.arm(at: 3)
            input(&gate, [0.2], 4)
            if reason != "source" { input(&gate, [0.3], step) }
            if reason != "sink" { _ = output(&gate, 1, step) }
            gate.check(valid: reason != "route", at: reason == "lease" ? 5 : step)
            if reason == "invalid" { input(&gate, [.nan], step + 1) }
            let now = RelayGate.timeout + 10
            let result = output(&gate, 2, now)
            #expect(result == [0, 0, 0, 0])
            #expect(gate.tripped)
            input(&gate, [0.5], now)
            gate.arm(at: now)
            #expect(!gate.open(at: now))
            gate.close()
            gate.arm(at: now)
            #expect(gate.open(at: now))
        }
    }

    @Test func routingRejectsUnsafeDefaultsAndNonexclusiveBridge() throws {
        func route(_ source: UInt32 = 16, _ sink: UInt32 = 2, input: UInt32? = 2,
                   output: UInt32? = 7, alerts: UInt32? = 7) -> RelayRoute? {
            RelayRoute(source: source, sink: sink, defaultInput: input,
                       defaultOutput: output, systemOutput: alerts)
        }
        #expect(route(2, 2) == nil)
        #expect(route(input: 16) == nil)
        #expect(route(output: 2) == nil)
        #expect(route(alerts: 16) == nil)
        #expect(route(output: nil) == nil)
        #expect(route(input: nil) == nil)
        #expect(route(alerts: nil) == nil)
        let chain = try #require(route())
        #expect(chain.ownsSink(getpid(), outputs: [16, 2], directionsVerified: true))
        #expect(chain.ownsSink(getpid(), outputs: [2, 7], directionsVerified: true))
        #expect(!chain.ownsSink(getpid(), outputs: [16], directionsVerified: true))
        #expect(!chain.ownsSink(getpid(), outputs: [16, 2], directionsVerified: false))
        #expect(!chain.ownsSink(getpid() + 1, outputs: [16, 2], directionsVerified: true))
        let id = "com.kingwell.XiaomiRemoteBridgeMac"
        #expect(chain.permitsWriter(6, bundle: id, outputs: [16], expectedPID: 6))
        #expect(!chain.permitsWriter(6, bundle: nil, outputs: [16], expectedPID: 6))
        #expect(!chain.permitsWriter(6, bundle: id, outputs: [2], expectedPID: 6))
        #expect(!chain.permitsWriter(6, bundle: id, outputs: [16, 7], expectedPID: 6))
        #expect(!chain.permitsWriter(6, bundle: id, outputs: [16], expectedPID: 7))
    }
}
