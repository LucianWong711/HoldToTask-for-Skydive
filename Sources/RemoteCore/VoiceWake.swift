/// Separates a physical press from the request to open Skydive. Audio stamps
/// and the press clock use CLOCK_MONOTONIC_RAW nanoseconds, as in AudioRelay.
public struct VoiceWake {
    private var began: UInt64?
    private var streamBegan: UInt64?
    private var deferred = false

    public init() {}

    public mutating func down(_ control: inout Control, at now: UInt64) -> [Effect] {
        guard !control.held else { return [] }
        let effects = control.down()
        began = now
        streamBegan = nil
        deferred = effects.contains(.launch)
        // Mute and cancel playback immediately, but hold the launch request.
        return effects.filter { $0 != .launch }
    }

    public mutating func reset(_ control: inout Control) {
        // Only withdraw a request that has not yet reached NSWorkspace. An
        // actual in-flight launch must still honor Home after the user lets go.
        if deferred { _ = control.launchFailed() }
        self = VoiceWake()
    }

    public mutating func poll(_ control: Control, at now: UInt64, stream: Bool,
                              exclusiveWriter: Bool, signal: UInt64?) -> [Effect] {
        guard control.held, control.phase == .waiting, control.quitting == nil else { return [] }
        if control.app != nil { deferred = false }
        guard stream, exclusiveWriter else {
            streamBegan = nil
            return []
        }
        if streamBegan == nil { streamBegan = now }
        guard deferred, qualified(at: now, signal: signal) else { return [] }
        deferred = false
        return [.launch]
    }

    /// An existing session also requires fresh evidence for each new hold.
    public func qualified(at now: UInt64, signal: UInt64?) -> Bool {
        guard let began, now >= began, (250_000_000..<12_000_000_000).contains(now - began),
              let streamBegan, let signal, signal >= streamBegan, signal <= now else { return false }
        return true
    }
}
