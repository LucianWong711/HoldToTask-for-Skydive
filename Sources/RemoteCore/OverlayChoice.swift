import Foundation

/// Normalized Vision geometry (origin at lower left) from one isolated window.
/// The raw recognition is discarded immediately after classifying this frame.
public struct SubtitleLine {
    let text: String
    public let confidence: Float
    public let box: CGRect
    public init(_ text: String, confidence: Float, box: CGRect) {
        self.text = text
        self.confidence = confidence
        self.box = box
    }
}

public enum OverlayChoice {
    // Preserve the strict single-line API. Never drop an extra observation.
    public static func read(_ line: String, confidence: Float, box: CGRect, observations: Int) -> String? {
        guard observations == 1, (0.40...0.60).contains(box.midX),
              box.minY >= 0.70, box.maxY <= 0.99, box.width <= 0.50,
              case .question(let question) = classify([SubtitleLine(line, confidence: confidence, box: box)])
        else { return nil }
        return question
    }

    public static func classify(_ input: [SubtitleLine]) -> CaptionMeaning {
        classify(input, minimum: 0.95)
    }

    // Chinese text receives coarse scores from Vision. A lower score needs
    // exact agreement with a separate render, then stability across frames.
    public static func confirmed(_ a: [SubtitleLine], by b: [SubtitleLine]) -> CaptionMeaning {
        guard a.count == b.count, (1...3).contains(a.count) else { return .uncertain }
        let a = a.sorted { $0.box.midY > $1.box.midY }
        let b = b.sorted { $0.box.midY > $1.box.midY }
        for (x,y) in zip(a,b) {
            guard abs(x.box.midX - y.box.midX) < 0.015,
                  abs(x.box.midY - y.box.midY) < 0.010,
                  abs(x.box.width - y.box.width) < 0.022 else { return .uncertain }
        }
        let first = classify(a, minimum: 0.30)
        guard first == classify(b, minimum: 0.30) else { return .uncertain }
        return first
    }

    // At a bubble edge Vision sometimes joins the pointer to a result.
    // Retry only a single geometrically matching line. Never vote away
    // a question, an extra line, a different result or an explicit request.
    public static func canRetryReceipt(_ a: [SubtitleLine], _ b: [SubtitleLine]) -> Bool {
        guard a.count == 1, b.count == 1, a[0].confidence >= 0.30, b[0].confidence >= 0.30,
              abs(a[0].box.midX - b[0].box.midX) < 0.015,
              abs(a[0].box.midY - b[0].box.midY) < 0.010,
              abs(a[0].box.width - b[0].box.width) < 0.027 else { return false }
        let first = classify(a, minimum: 0.30), second = classify(b, minimum: 0.30)
        let weaker: SubtitleLine
        switch (first, second) {
        case (.completed, .uncertain): weaker = b[0]
        case (.uncertain, .completed): weaker = a[0]
        default: return false
        }
        let text = weaker.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.utf8.count <= 192 else { return false }
        // Vision can flip a short equation upside down at just one scale.
        // Never use the flipped text as a result. A fresh pass must agree
        // with the entire upright equation including every digit.
        let compact = text.replacingOccurrences(of: " ", with: "")
        if compact.range(of: #"\A[A-Z0-9]{1,12}[=＝][A-Z0-9]{1,12}[×xX*+÷−-][A-Z0-9]{1,12}\z"#,
                         options: .regularExpression) != nil {
            let upright = first == .uncertain ? b[0].text : a[0].text
            return upright.contains("=") || upright.contains("＝")
        }
        let suffix = CharacterSet(charactersIn: "/|()（）\\ ")
        let trimmed = text.trimmingCharacters(in: suffix)
        guard text.count - trimmed.count <= 3,
              case let .completed(key) = CaptionMeaning.response(trimmed)
        else { return false }
        return first == .completed(key) || second == .completed(key)
    }

    public static func confirmReceipt(_ a: [SubtitleLine], _ b: [SubtitleLine],
                                      by third: [SubtitleLine]) -> CaptionMeaning {
        guard canRetryReceipt(a, b) else { return .uncertain }
        for original in [a, b] {
            if case let .completed(token) = confirmed(original, by: third) { return .completed(token) }
        }
        return .uncertain
    }

    private static func classify(_ input: [SubtitleLine], minimum: Float) -> CaptionMeaning {
        guard (1...3).contains(input.count) else { return .uncertain }
        let lines = input.sorted { $0.box.midY > $1.box.midY }
        var previous: CGRect?
        var text = ""
        for line in lines {
            let box = line.box
            guard line.confidence.isFinite, (minimum...1).contains(line.confidence),
                  !line.text.isEmpty, line.text.utf8.count <= 192,
                  !line.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !line.text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                  box.size.width > 0, box.size.height > 0,
                  (0.008...0.60).contains(box.width), (0.008...0.06).contains(box.height),
                  // In the isolated, signed layer the caption follows the
                  // active app, including windows at the right-hand edge.
                  box.minY >= 0.01, box.maxY <= 0.99,
                  box.minX >= 0.005, box.maxX <= 0.995 else { return .uncertain }
            if let above = previous {
                // Only join adjacent, aligned rows of a single subtitle. Reject
                // columns, overlaps, unrelated panels and mixed type sizes.
                let gap = above.minY - box.maxY
                guard gap >= -0.12 * box.height, gap <= 1.10 * box.height,
                      (0.65...1.55).contains(above.height / box.height),
                      abs(above.midX - box.midX) <= 0.035 || abs(above.minX - box.minX) <= 0.025
                else { return .uncertain }
            }
            previous = box
            text += line.text
        }
        guard text.utf8.count <= 192 else { return .uncertain }
        let compact = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
            .replacingOccurrences(of: "?", with: "？")
        if let question = SpokenQuestion.read(compact), text.utf8.count <= 144,
           lines.contains(where: { $0.box.width >= 0.03 }) {
            return .question(question)
        }
        return CaptionMeaning.response(compact)
    }
}
