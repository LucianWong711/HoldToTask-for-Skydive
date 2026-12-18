import Foundation

/// Vision boxes are normalized, with the origin at the bottom left.
/// Only a complete, isolated choice in the observed subtitle area may be spoken.
public enum OverlayChoice {
    public static func read(_ line: String, confidence: Float, box: CGRect, observations: Int) -> String? {
        guard observations == 1, confidence.isFinite, (0.95...1).contains(confidence),
              line.utf8.count <= 144, box.size.width > 0, box.size.height > 0,
              (0.03...0.50).contains(box.width), (0.008...0.06).contains(box.height),
              (0.40...0.60).contains(box.midX), box.minY >= 0.70, box.maxY <= 0.99
        else { return nil }

        // Never concatenate observations or guess missing words or punctuation.
        let text = line.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
            .replacingOccurrences(of: "?", with: "？")
        guard text.hasSuffix("？"), CaptionProbe.speech(for: [text]) == text else { return nil }
        return text
    }
}
