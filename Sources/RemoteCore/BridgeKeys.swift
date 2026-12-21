import AppKit
import ApplicationServices

public enum BridgeKeyEvent: Equatable, Sendable {
    case down, up, quit, replay, lost
}

/// Open Voice Bridge 0.4.0 posts custom chords with this marker. The marker
/// and bundle identifier filter accidental input. Neither authenticates a user.
struct BridgeKeyState {
    static let marker: Int64 = 0x5849_414F
    static let bundleID = "com.kingwell.XiaomiRemoteBridgeMac"

    enum Decision: Equatable {
        case pass
        case consume(BridgeKeyEvent?)
    }

    // macOS virtual key codes, not Bluetooth HID usages.
    private enum Key: Int64 {
        case voice = 105, home = 107, menu = 113  // F13, F14, F15
    }

    private var pressed: Set<Key> = []
    private(set) var owner: pid_t?
    var voiceDown: Bool { pressed.contains(.voice) }

    // In OVB's shared mode macOS repeats the remote's native F5 after the
    // mapped F13 down. Only inspect a key code for this narrow repeat case.
    // These fields match the observed stream, not a unique device identity.
    func suppressNativeRepeat(marker: Int64, down: Bool, repeating: @autoclosure () -> Bool,
                              modified: @autoclosure () -> Bool, pid: @autoclosure () -> Int64,
                              stateID: @autoclosure () -> Int64, keyboardType: @autoclosure () -> Int64,
                              code: @autoclosure () -> Int64) -> Bool {
        marker == 0 && down && pressed.contains(.voice) && repeating() && !modified()
            && pid() == 0 && stateID() == 1 && keyboardType() == 40 && code() == 96
    }

    mutating func accept(marker: Int64, code: Int64, pid: pid_t, bundleID: String?,
                         down: Bool, repeating: Bool, modified: Bool) -> Decision {
        guard marker == Self.marker, let key = Key(rawValue: code), !modified,
              pid > 0, bundleID == Self.bundleID else { return .pass }
        guard owner == nil || owner == pid else { return .consume(.lost) }
        if down {
            guard !repeating, pressed.insert(key).inserted else { return .consume(nil) }
            owner = pid
            switch key {
            case .voice: return .consume(.down)
            case .home: return .consume(.quit)
            case .menu: return .consume(.replay)
            }
        }
        guard pressed.remove(key) != nil else { return .consume(nil) }
        if pressed.isEmpty { owner = nil }
        // A disconnect can also synthesize key-up. Never use this to approve work.
        return .consume(key == .voice ? .up : nil)
    }
}

/// Main-thread only. Swallow the three unmodified bridge keys and matching
/// native F5 repeats during a voice hold. On loss, a fresh start is required.
public final class BridgeKeys {
    private let handler: (BridgeKeyEvent) -> Void
    private var state = BridgeKeyState()
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var monitor: Timer?
    private var generation: UInt64 = 0

    public init(handler: @escaping (BridgeKeyEvent) -> Void) {
        self.handler = handler
    }

    deinit { tearDown() }

    private var permitted: Bool {
        AXIsProcessTrusted() && CGPreflightListenEventAccess()
    }

    /// Key delivery to Menu is asynchronous. Check the tap's own state too,
    /// so a queued release or lost listener wins over a late AX reply.
    public var voiceDown: Bool {
        precondition(Thread.isMainThread)
        guard let port, CFMachPortIsValid(port), CGEvent.tapIsEnabled(tap: port),
              state.voiceDown, let owner = state.owner else { return false }
        return sender(owner) == BridgeKeyState.bundleID
    }

    @discardableResult
    public func start() -> Bool {
        precondition(Thread.isMainThread)
        if port != nil { return checkHealth() }
        guard permitted else { return false }
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
                 | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let keys = Unmanaged<BridgeKeys>.fromOpaque(context).takeUnretainedValue()
                return keys.consume(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let input = CFMachPortCreateRunLoopSource(nil, tap, 0),
              CGEvent.tapIsEnabled(tap: tap) else {
            CFMachPortInvalidate(tap)
            return false
        }
        generation &+= 1
        port = tap
        source = input
        CFRunLoopAddSource(CFRunLoopGetMain(), input, .commonModes)
        // Even if no more events arrive, a dead sender cannot strand a hold.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            _ = self?.checkHealth()
        }
        monitor = timer
        RunLoop.main.add(timer, forMode: .common)
        return true
    }

    /// Cancels queued deliveries as well. The owner tears down its session on stop.
    public func stop() {
        precondition(Thread.isMainThread)
        tearDown()
    }

    /// Exercise the actual watchdog on this instance's own tap. Never post
    /// a key event or affect another listener. Only available in field tests.
    public func disableOwnTapForTest() -> Bool {
        precondition(Thread.isMainThread)
        let args = CommandLine.arguments
        guard args.contains("--field-trace"), args.contains("--test-listener-loss"),
              let port, state.owner == nil, CGEvent.tapIsEnabled(tap: port) else { return false }
        CGEvent.tapEnable(tap: port, enable: false)
        return !CGEvent.tapIsEnabled(tap: port)
    }

    private func tearDown() {
        generation &+= 1
        monitor?.invalidate()
        monitor = nil
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        state = BridgeKeyState()
    }

    private func sender(_ pid: pid_t) -> String? {
        guard pid > 0, let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated else { return nil }
        return app.bundleIdentifier
    }

    private func checkHealth() -> Bool {
        guard let port else { return false }
        if !CFMachPortIsValid(port) || !CGEvent.tapIsEnabled(tap: port) || !permitted
            || (state.owner.map { sender($0) != BridgeKeyState.bundleID } ?? false) {
            deliver(.lost)
            return false
        }
        return true
    }

    private func consume(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard port != nil else { return false }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            deliver(.lost)
            return false
        }
        guard type == .keyDown || type == .keyUp else { return false }
        let marker = event.getIntegerValueField(.eventSourceUserData)
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        guard marker == BridgeKeyState.marker else {
            return state.suppressNativeRepeat(
                marker: marker, down: type == .keyDown,
                repeating: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                modified: !event.flags.intersection(modifiers).isEmpty,
                pid: event.getIntegerValueField(.eventSourceUnixProcessID),
                stateID: event.getIntegerValueField(.eventSourceStateID),
                keyboardType: event.getIntegerValueField(.keyboardEventKeyboardType),
                code: event.getIntegerValueField(.keyboardEventKeycode)
            )
        }
        guard let pid = pid_t(exactly: event.getIntegerValueField(.eventSourceUnixProcessID))
        else { return false }
        let result = state.accept(
            marker: marker, code: event.getIntegerValueField(.keyboardEventKeycode),
            pid: pid, bundleID: sender(pid), down: type == .keyDown,
            repeating: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            modified: !event.flags.intersection(modifiers).isEmpty
        )
        guard case .consume(let action) = result else { return false }
        if let action { deliver(action) }
        return true
    }

    private func deliver(_ event: BridgeKeyEvent) {
        if event == .lost { tearDown() }
        // Never run AX, UI or audio work in the system's keyboard callback.
        let token = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == token else { return }
            self.handler(event)
        }
    }
}
