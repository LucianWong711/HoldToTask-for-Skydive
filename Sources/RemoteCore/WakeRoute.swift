import Foundation
import CoreGraphics

/// Only a target already present at the start of this press can qualify.
/// Failure on either observation rules out reopening it for this entire hold.
public struct BackgroundWake {
    private var candidate: Instance?
    private var press = -1
    private var first: TimeInterval?
    public init() {}

    public mutating func begin(_ target: Instance?, press: Int) {
        candidate = target
        self.press = press
        first = nil
    }

    public mutating func reset() { self = BackgroundWake() }

    public mutating func needsCheck(target: Instance, press: Int, at time: TimeInterval) -> Bool {
        guard target == candidate, self.press == press else { reset(); return false }
        guard let first else { return true }
        guard time >= first, time - first < 2 else { reset(); return false }
        return time - first >= 0.30
    }

    public mutating func observe(target: Instance, press: Int, at time: TimeInterval,
                                 windowless: Bool) -> Bool {
        guard target == candidate, self.press == press, windowless,
              time.isFinite, time >= 0 else { reset(); return false }
        guard first != nil else { first = time; return false }
        guard needsCheck(target: target, press: press, at: time) else { return false }
        reset()
        return true
    }
}

/// No stored coordinates. A second sample must refer to the same on-screen
/// button and window, even while the sidebar animation is in progress.
public struct WakePoint: Equatable {
    public let frame: CGRect
    public let window: CGRect
    public let pid: Int32
    public let windowID: CGWindowID
    public var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }

    public init?(frame: CGRect, window: CGRect, pid: Int32, windowID: CGWindowID) {
        guard pid > 0, windowID != kCGNullWindowID,
              [frame, window].allSatisfy({
                  $0.origin.x.isFinite && $0.origin.y.isFinite &&
                  $0.size.width.isFinite && $0.size.height.isFinite && !$0.isEmpty
              }), (12...520).contains(frame.size.width),
              (12...112).contains(frame.size.height), window.contains(frame)
        else { return nil }
        self.frame = frame
        self.window = window
        self.pid = pid
        self.windowID = windowID
    }

    /// Quartz may round a fractional button center on a scaled display.
    /// Never pull the pointer back if the user moved it during the hover.
    public func pointerMatches(_ cursor: CGPoint?) -> Bool {
        guard let cursor, frame.contains(cursor) else { return false }
        return abs(cursor.x - center.x) <= 1 && abs(cursor.y - center.y) <= 1
    }

    public func permits(_ next: WakePoint?, hit: Bool, foreground: Bool, idle: Bool,
                        permitted: Bool) -> Bool {
        next == self && hit && foreground && idle && permitted
    }
}
