import Foundation

/// Only a fresh hardware gesture that launched this session can request
/// restoration. Unknown notices and exhausted allowances never qualify.
public struct WakePause {
    private var press: Int?
    private var instance: Instance?
    private var began = 0.0
    private var firstSeen: TimeInterval?
    public init() {}

    public mutating func launched(press: Int, at time: TimeInterval) {
        self = WakePause()
        self.press = press
        began = time
    }

    public func inScope(press: Int, target: Instance, at time: TimeInterval) -> Bool {
        self.press == press && time >= began && time - began < 10
            && (instance == nil || instance == target)
    }

    public mutating func consume(press: Int, target: Instance, at time: TimeInterval,
                                 eligible: Bool, holding: Bool) -> Bool {
        guard holding, inScope(press: press, target: target, at: time) else {
            self = WakePause()
            return false
        }
        instance = target
        guard eligible else { firstSeen = nil; return false }
        guard let firstSeen else { self.firstSeen = time; return false }
        guard time - firstSeen >= 0.10 else { return false }
        self = WakePause()
        return true
    }

    static func permits(buttons: [String], labels: [String]) -> Bool {
        guard Set(buttons) == ["Stop Skydive", "Speak to Skydive", "Continue"],
              labels.contains("Usage") else { return false }
        let lines = Set(labels.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        }).subtracting(["", "Paused", "Usage", "Control computer"])
        guard lines.count == 1, let line = lines.first else { return false }
        let format = #"\A(?:Paused(?: [·•–-] | ))?(?:[1-9]|[1-4][0-9]|50)% of (?:your )?(?:weekly|5-hour) limit left\z"#
        return line.range(of: format, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
