import Foundation

/// An observed instance. A recycled PID alone never identifies a new session.
public struct Instance: Equatable, Sendable {
    public let pid: Int32
    public let launch: Date
    public init(_ pid: Int32, _ launch: Date) {
        self.pid = pid
        self.launch = launch
    }
}

public enum Effect: Equatable {
    case cancelAudio, closeGate, launch, requestQuit(Instance), exitSound
    case openGate(Int), alert(String)
}

/// Each observation must belong to the same physical press and Skydive instance.
/// A hold has no silence timer. A failed launch cannot open the gate later.
public struct Control {
    public private(set) var app: Instance?
    public private(set) var held = false
    public private(set) var press = 0
    public private(set) var phase: Phase = .idle
    public private(set) var quitting: Instance?
    public enum Phase: Equatable { case idle, waiting, talking, cancelled }
    // Before up(), VoiceWake and WakeLookup withdraw any unsent request.
    // Keep the most recent released click eligible for Home, independently
    // of a new press that is still collecting evidence or finding the button.
    private var waitingForLaunch = false
    private var releasedLaunch: Int?
    private var launchPending: Bool { waitingForLaunch || releasedLaunch != nil }
    private var cancelPendingLaunch = false
    public init() {}

    public mutating func observe(_ target: Instance?) -> [Effect] {
        guard target != app else { return [] }
        let previous = app
        app = target
        quitting = nil
        let cancel = cancelPendingLaunch && launchPending
        waitingForLaunch = false
        releasedLaunch = nil
        cancelPendingLaunch = false
        if target != nil {
            if cancel { return quit() }
            if previous != nil { return interrupt() }
            return []
        }
        return interrupt() + [.exitSound]
    }

    public mutating func down() -> [Effect] {
        guard !held else { return [] }
        held = true
        guard quitting == nil, !cancelPendingLaunch else {
            phase = .cancelled
            return []
        }
        press += 1
        phase = .waiting
        if app == nil {
            waitingForLaunch = true
            return [.closeGate, .cancelAudio, .launch]
        }
        return [.closeGate, .cancelAudio]
    }

    public mutating func up() -> [Effect] {
        guard held else { return [] }
        if waitingForLaunch {
            releasedLaunch = press
            waitingForLaunch = false
        }
        held = false
        phase = .idle
        return [.closeGate]
    }

    public mutating func interrupt() -> [Effect] {
        phase = held ? .cancelled : .idle
        return [.closeGate, .cancelAudio]
    }

    /// The service may pause shortly after opening its microphone. Forwarding
    /// must stop before the caller rechecks a fresh, launch-only usage notice.
    public mutating func awaitWakePause(_ target: Instance) -> [Effect] {
        guard held, phase == .talking, app == target, quitting == nil else { return interrupt() }
        phase = .waiting
        return [.closeGate, .cancelAudio]
    }

    public mutating func ready(_ n: Int, _ target: Instance, listening: Bool,
                               stream: Bool, route: Bool, isolated: Bool) -> [Effect] {
        guard app == target, press == n, held, phase == .waiting, quitting == nil,
              listening, stream, route, isolated else { return [] }
        phase = .talking
        return [.openGate(n)]
    }

    public mutating func waitExpired(_ n: Int) -> [Effect] {
        guard n == press, phase == .waiting else { return [] }
        return interrupt() + [.alert("尚未确认收音，请松开并检查连接")]
    }

    /// Drop a stale in-flight start on lock, but keep a Home request so
    /// it still applies if the process appears late.
    public mutating func clearSuspendedLaunch() -> Bool {
        guard launchPending, !cancelPendingLaunch else { return false }
        waitingForLaunch = false
        releasedLaunch = nil
        return true
    }

    /// A dispatched click can time out after release, even while a new hold
    /// is waiting for its first audio sample. Expire only the matching click.
    public mutating func launchExpired(_ n: Int) -> [Effect] {
        if releasedLaunch == n {
            releasedLaunch = nil
            if !waitingForLaunch { cancelPendingLaunch = false }
            return []
        }
        guard n == press else { return [] }
        return launchFailed()
    }

    /// Synchronous failure or withdrawal of the current hold only.
    public mutating func launchFailed() -> [Effect] {
        guard waitingForLaunch else { return [] }
        waitingForLaunch = false
        if releasedLaunch == nil { cancelPendingLaunch = false }
        return interrupt() + [.alert("唤醒未成功，请检查 Skydive")]
    }

    public mutating func quit() -> [Effect] {
        guard quitting == nil, app != nil || launchPending else { return [] }
        if launchPending { cancelPendingLaunch = true }
        var effects = interrupt()
        if let app {
            quitting = app
            effects.append(.requestQuit(app))
        }
        return effects
    }

    public mutating func quitFailed(_ target: Instance) -> [Effect] {
        guard target == quitting, app == target else { return [] }
        quitting = nil
        return [.alert("Skydive 仍在运行，请从程序坞退出")]
    }
}

/// Only a previously observed, verified process can complete the exit sequence.
/// Workspace termination may precede removal from the running-applications list.
public struct ExitWatch {
    public private(set) var tracked: Instance?
    private var absentSince: TimeInterval?
    public init() {}
    public mutating func inspect(_ matches: [Instance], terminated: Bool,
                                 now: TimeInterval) -> Instance? {
        if let first = matches.first {
            absentSince = nil
            if matches.count == 1 { tracked = first }
            else { tracked = nil }
            return tracked
        }
        guard terminated else { absentSince = nil; return tracked }
        if absentSince == nil { absentSince = now }
        if now - (absentSince ?? now) >= 0.30 { tracked = nil }
        return tracked
    }
}

/// Ephemeral, already-sanitized prompt. No text is written to disk.
public struct PromptQueue {
    private var pending: String?
    private var since: TimeInterval = 0
    private var delivered = false
    public init() {}
    public mutating func clear() { self = PromptQueue() }
    public mutating func update(_ prompt: String?, now: TimeInterval, muted: Bool,
                                replay: Bool = false) -> String? {
        guard let prompt, !prompt.isEmpty else { clear(); return nil }
        if pending != prompt {
            pending = prompt
            since = now
            delivered = false
        }
        guard !muted, now - since >= 0.4, !delivered || replay else { return nil }
        delivered = true
        return prompt
    }
}
