import Foundation

/// One automatic utterance per released voice turn, independent of transient
/// AX and window IDs. Retain the last words in memory for explicit replay.
public struct ReplyQueue {
    private var owner: Instance?
    private var turn: Int?
    private var released: TimeInterval?
    private var candidate: Int?
    private var since: TimeInterval = 0
    private var delivered: String?
    private var lastVisible: Int?
    private var carried: Int?
    private var emptySince: TimeInterval?

    public init() {}

    public mutating func clear(keepFingerprint: Bool = false) {
        let source = owner, old = lastVisible
        self = ReplyQueue()
        if keepFingerprint { owner = source; lastVisible = old }
    }

    public mutating func release(_ target: Instance, press: Int, at time: TimeInterval) {
        guard time.isFinite, owner != target || turn != press else { return }
        clear(keepFingerprint: owner == target)
        owner = target
        turn = press
        released = time
        carried = lastVisible
    }

    private func eligible(_ target: Instance, _ press: Int, _ time: TimeInterval) -> Bool {
        guard owner == target, turn == press, let released else { return false }
        return (0..<600).contains(time - released)
    }

    public func replay(_ target: Instance, press: Int, at time: TimeInterval) -> String? {
        eligible(target, press, time) ? delivered : nil
    }

    public mutating func observe(_ frame: CaptionFrame, target: Instance, press: Int,
                                 at time: TimeInterval) -> String? {
        guard eligible(target, press, time) else { return nil }
        switch frame.meaning {
        case .empty:
            candidate = nil
            if let t = emptySince, (0...2.5).contains(time - t) {
                if time - t >= 0.65 { carried = nil; lastVisible = nil }
            } else { emptySince = time }
            return nil
        case .progress:
            candidate = nil
            emptySince = nil
            carried = nil
            lastVisible = nil
            return nil
        default: emptySince = nil
        }
        guard let words = frame.words else { candidate = nil; return nil }
        let key = words.precomposedStringWithCompatibilityMapping.lowercased()
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: "✕", with: "x")
            .trimmingCharacters(in: CharacterSet(charactersIn: "。.!?！？")).hashValue
        lastVisible = key
        guard delivered == nil, key != carried else { candidate = nil; return nil }
        // If the bubble is still growing, restart the stability interval.
        guard candidate == key, (0...2.5).contains(time - since) else {
            candidate = key
            since = time
            return nil
        }
        let delay: TimeInterval
        switch frame.meaning {
        case .question, .completed: delay = 0.28
        default: delay = words.last.map { "。？！.!?".contains($0) } == true ? 0.65 : 1.05
        }
        guard time - since >= delay else { return nil }
        delivered = words
        candidate = nil
        return words
    }
}
