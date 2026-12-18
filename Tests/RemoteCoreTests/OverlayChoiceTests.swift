import Foundation
import Testing
@testable import RemoteCore

struct OverlayChoiceTests {
    private let question = "你想用蓝色还是绿色？"
    private let area = CGRect(x: 0.43, y: 0.86, width: 0.09, height: 0.02)

    @Test func acceptsOnlyCompleteAllowedQuestions() {
        for line in [question, "你想用 蓝色　还是绿色 ?", " 你 想 用 蓝 色 还 是 绿 色 ？ "] {
            #expect(OverlayChoice.read(line, confidence: 1, box: area, observations: 1) == question)
        }
        let layout = "将图片放在左边还是右边？"
        #expect(OverlayChoice.read(layout, confidence: 0.99, box: area, observations: 1) == layout)
    }

    @Test func rejectsFragmentsAndPrivateContentWithoutTruncation() {
        for line in ["你想用蓝色还是绿色", "你想用蓝色还是？", "是否确认付款？", "需要你查看屏幕",
                     "验证码1234" + question, question + "请授权", question + question,
                     question + "\n", "你想用蓝色\n还是绿色？", "蓝色\u{202e}还是绿色？",
                     String(repeating: " ", count: 150) + question] {
            #expect(OverlayChoice.read(line, confidence: 1, box: area, observations: 1) == nil)
        }
    }

    @Test func rejectsUncertainOrMultipleObservations() {
        for score in [Float.nan, -.infinity, .infinity, 0, 0.949, 1.01] {
            #expect(OverlayChoice.read(question, confidence: score, box: area, observations: 1) == nil)
        }
        for count in [0, 2, 3] {
            #expect(OverlayChoice.read(question, confidence: 1, box: area, observations: count) == nil)
        }
    }

    @Test func rejectsWrongPositionAndMalformedBounds() {
        for box in [CGRect.zero, area.offsetBy(dx: 0.3, dy: 0), area.offsetBy(dx: 0, dy: -0.4),
                    CGRect(x: 0.43, y: 0.86, width: -0.09, height: 0.02),
                    CGRect(x: 0.43, y: 0.86, width: 0.09, height: 0.10),
                    CGRect(x: CGFloat.nan, y: 0.86, width: 0.09, height: 0.02)] {
            #expect(OverlayChoice.read(question, confidence: 1, box: box, observations: 1) == nil)
        }
    }
}
