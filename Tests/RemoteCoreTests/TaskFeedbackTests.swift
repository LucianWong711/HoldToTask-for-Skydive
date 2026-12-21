import Foundation
import Testing
@testable import RemoteCore

struct TaskFeedbackTests {
    private let target = Instance(7, Date(timeIntervalSince1970: 5))
    private let done = CaptionMeaning.completed(7)
    private func ready() -> TaskFeedback {
        var v = TaskFeedback()
        v.began(target, press: 1)
        v.released(target, press: 1, at: 1)
        return v
    }

    @Test func exactReceiptsOrResults() {
        for s in ["文件已保存到桌面。", "已为你将报告导出为PDF。", "已完成本次任务！", "已整理好。", "表格已排序。",
                  "8 乘以 9 等于 72", "计算完成，结果是 42。", "7 ✕ 8 = 56。", "任务已完成。", "本次任务已完成", "处理好了！", "已完成。", "Done.", "Task completed.",
                  "本次任务已完成。", "计算完成。", "56 × 7 = 392", "7×8＝56。", "结果是 56。",
                  "计算器显示：结果为 72。", "用计算器算出，7×8=56。", "计算结果为 56。"] {
            guard case .completed = CaptionMeaning.response(s) else { Issue.record("Missed \(s)"); continue }
        }
    }
    @Test func progressQuestionsAndFailuresAreNotResults() {
        for s in ["文件已保存到桌面，是否打开？","未保存","已保存失败", "尚未处理好", "已修改，等待你确认。", "预计已完成任务", "56", "7×8", "完成", "已经为你打开了计算器。", "计算仍未完成", "我还没有完成。", "已成功取消", "正在完成任务…", "会话已结束",
                  "7×8=56？", "预计结果是56", "显示已完成", "支付已完成", "任务已完成。是否继续？",
                  "任务已完成。请授权", "尝试失败", "未成功", "请显示“任务完成”", "执行中", "已暂停", "已退出",
                  "任务已完成\n", "Done?","结果为一百。", "进度 100%", "你想喝咖啡还是茶？", "已完成了一部分"] {
            if case .completed = CaptionMeaning.response(s) { Issue.record("Unexpected result \(s)") }
        }
    }
    @Test func requiresTwoSamplesAfterAnActualRelease() {
        var v = TaskFeedback()
        func feed(_ t: TimeInterval) -> Bool { v.observe(done, target: target, press: 1, at: t) }
        #expect(!feed(0))
        v.began(target, press: 1)
        #expect(!feed(0.25))
        #expect(!feed(0.65))
        v.released(target, press: 1, at: 1)
        #expect(!feed(1.2))
        #expect(!feed(1.3))
        #expect(feed(1.6))
        #expect(!feed(2))
        #expect(!feed(3))
    }
    @Test func generationAndBoundariesMatter() {
        var v = ready()
        let later = Instance(target.pid, target.launch.addingTimeInterval(1))
        #expect(v.observe(done, target: target, press: 1, at: 1.2) == false)
        #expect(v.observe(done, target: later, press: 1, at: 1.6) == false)
        #expect(v.observe(done, target: target, press: 2, at: 2) == false)
        v.invalidate()
        #expect(v.observe(done, target: target, press: 1, at: 2.5) == false)
        v = ready()
        #expect(v.observe(done, target: target, press: 1, at: 1.3) == false)
        #expect(v.observe(done, target: target, press: 1, at: 10) == false)
        #expect(v.observe(done, target: target, press: 1, at: 700) == false)
    }
    @Test func waitingForAnAnswerNeverRings() {
        for waiting in [CaptionMeaning.question("你想喝咖啡还是茶？"), .attention] {
            var v = ready()
            #expect(v.observe(done, target: target, press: 1, at: 1.1) == false)
            #expect(v.observe(waiting, target: target, press: 1, at: 1.5) == false)
            #expect(v.observe(done, target: target, press: 1, at: 1.9) == false)
            #expect(v.observe(done, target: target, press: 1, at: 2.4) == false)
        }
    }
    @Test func priorSubtitleHasToChange() {
        var v = ready()
        #expect(v.observe(done, target: target, press: 1, at: 1.1) == false)
        #expect(v.observe(done, target: target, press: 1, at: 1.6) == true)
        v.began(target, press: 2)
        v.released(target, press: 2, at: 4)
        #expect(v.observe(done, target: target, press: 2, at: 4.2) == false)
        #expect(v.observe(done, target: target, press: 2, at: 4.7) == false)
        #expect(v.observe(nil, target: target, press: 2, at: 4.75) == false)
        #expect(v.observe(done, target: target, press: 2, at: 4.8) == false)
        #expect(v.observe(done, target: target, press: 2, at: 5.15) == false)
        #expect(v.observe(.progress, target: target, press: 2, at: 5.2) == false)
        #expect(v.observe(done, target: target, press: 2, at: 5.7) == false)
        #expect(v.observe(done, target: target, press: 2, at: 6.2) == true)
    }
    @Test func noSilentCompletion() {
        var v = ready()
        for i in 2...65 {
            #expect(v.observe(nil, target: target, press: 1, at: Double(i)) == false)
        }
    }
    @Test func isolatedAdjacentRowsAreClassifiedInVisualOrder() {
        let first = SubtitleLine("你希望导出为", confidence: 1, box: CGRect(x: 0.44, y: 0.864, width: 0.12, height: 0.02))
        let second = SubtitleLine("PDF 还是 Word？", confidence: 1, box: CGRect(x: 0.445, y: 0.838, width: 0.11, height: 0.02))
        #expect(OverlayChoice.classify([second, first]) == .question("你希望导出为PDF还是Word？"))
        for box in [first.box,second.box.offsetBy(dx: 0.15, dy: 0),second.box.offsetBy(dx: 0,dy: -0.10)] {
            let duplicate = SubtitleLine(second.text, confidence: 1, box: box)
            #expect(OverlayChoice.classify([first,duplicate]) == .uncertain)
        }
        let weak = SubtitleLine(second.text, confidence: 0.7, box: second.box)
        #expect(OverlayChoice.classify([first, weak]) == .uncertain)
        let unknown = SubtitleLine("请转账", confidence: 1, box: first.box)
        #expect(OverlayChoice.classify([unknown, second]) == .attention)
    }
    @Test func lowerConfidenceRequiresMatchingContentsAndGeometry() {
        let area = CGRect(x: 0.45, y: 0.82, width: 0.10, height: 0.02)
        let q = "你想喝咖啡还是茶？"
        let first = SubtitleLine(q, confidence: 0.5, box: area)
        let second = SubtitleLine(q, confidence: 0.3, box: area)
        #expect(OverlayChoice.classify([first]) == .uncertain)
        #expect(OverlayChoice.confirmed([first], by: [second]) == .question(q))
        for other in [SubtitleLine("你想喝茶还是咖啡？", confidence: 1, box: area),
                      SubtitleLine(q, confidence: 0.2, box: area),
                      SubtitleLine(q, confidence: 1, box: area.offsetBy(dx: 0.025, dy: 0))] {
            #expect(OverlayChoice.confirmed([first], by: [other]) == .uncertain)
        }
    }

    @Test func realFloatingCaptionGeometryIsNotRestrictedToScreenCenter() {
        let left = 0.755, y = 0.545
        func row(_ text: String, _ width: Double, _ confidence: Float) -> SubtitleLine {
            SubtitleLine(text, confidence: confidence, box: CGRect(x: left, y: y, width: width, height: 0.021))
        }
        let q = "你想喝咖啡还是茶？"
        #expect(OverlayChoice.classify([row(q, 0.089, 1)]) == .question(q))
        #expect(OverlayChoice.confirmed([row(q, 0.089, 0.5)], by: [row(q, 0.090, 1)]) == .question(q))
        let sum = row("7×8=56", 0.045, 0.3)
        #expect(OverlayChoice.confirmed([sum], by: [row("7 x 8 = 56。", 0.046, 0.5)]) == CaptionMeaning.response("7×8=56"))
        #expect(OverlayChoice.classify([row("验证码123456？", 0.089, 1)]) == .attention)
        #expect(OverlayChoice.classify([row(q, 0.30, 1)]) == .uncertain)
    }

    @Test func AXRequiresAnUnambiguousNativePanel() {
        func panel(_ labels: [String]) -> CaptionProbe.Panel {
            .init(buttons: ["Mute microphone","Stop Skydive"], labels: labels, launcher: true)
        }
        #expect(CaptionProbe.evaluate([panel(["Control computer","任务已完成"])]).receipt != nil)
        #expect(CaptionProbe.evaluate([panel(["任务已完成","待确认"])]).receipt == nil)
        #expect(CaptionProbe.evaluate([panel(["任务已完成"]),.init(modal: true)]).receipt == nil)
        let q = "你希望导出为 PDF 还是 Word？"
        #expect(CaptionProbe.evaluate([panel([q])]).prompt == q)
    }

    @Test func noReminderForBubbleTransitionsOrForTheTailOfAResult() {
        var timing = CaptionTiming()
        let series: [(Double, CaptionMeaning)] = [
            (1.61,.uncertain), (2.37,.uncertain), (3.19,.uncertain),
            (3.96,done), (4.71,done)
        ]
        var v = ready()
        var count = 0
        for (time, value) in series {
            #expect(timing.needsReminder(for: value, at: time) == false)
            if v.observe(value, target: target, press: 1, at: time) {
                count += 1
                timing.completed()
            }
        }
        #expect(count == 1)
        for second in 5...17 {
            #expect(timing.needsReminder(for: .uncertain, at: Double(second)) == false)
        }
        #expect(timing.needsReminder(for: .attention, at: 18) == true)
    }

    @Test func persistentUnknownStillRemindsAndGapsRestartTheWait() {
        var timing = CaptionTiming()
        for n in 0...16 { #expect(timing.needsReminder(for: .empty, at: Double(n)) == false) }
        for n in [17.0,18.0,19.0,22.0,23.0,24.0,25.0] {
            #expect(timing.needsReminder(for: .uncertain, at: n) == false)
        }
        #expect(timing.needsReminder(for: .uncertain, at: 25.5) == true)
        #expect(timing.needsReminder(for: .progress, at: 26) == false)
        #expect(timing.needsReminder(for: .uncertain, at: 27) == false)
        #expect(timing.needsReminder(for: .question("你想喝咖啡还是茶？"), at: 28) == false)
        #expect(timing.needsReminder(for: .uncertain, at: 29) == false)
    }

    @Test func sameReceiptAfterAnEmptyOverlayRingsAgainButAnOCRFailureDoesNot() {
        for empty in [CaptionMeaning.empty, .uncertain] {
            var v = ready()
            #expect(v.observe(done, target: target, press: 1, at: 1.2) == false)
            #expect(v.observe(done, target: target, press: 1, at: 1.8) == true)
            v.began(target, press: 2)
            v.released(target, press: 2, at: 4)
            for t in [4.43,5.08,5.73,6.38] {
                #expect(v.observe(empty, target: target, press: 2, at: t) == false)
            }
            for t in [7.16,7.95] {
                #expect(v.observe(.uncertain, target: target, press: 2, at: t) == false)
            }
            #expect(v.observe(done, target: target, press: 2, at: 8.81) == false)
            #expect(v.observe(done, target: target, press: 2, at: 9.58) == (empty == .empty))
            #expect(v.observe(done, target: target, press: 2, at: 10.29) == false)
        }
    }

    @Test func sameQuestionIsDeferredOnlyBrieflyImmediatelyAfterAnswering() {
        var v = ready()
        let question = CaptionMeaning.question("你想喝咖啡还是茶？")
        #expect(!v.isTrailingQuestion(question, target: target, press: 1, at: 1.2))
        #expect(v.observe(question, target: target, press: 1, at: 1.2) == false)
        v.began(target, press: 2)
        v.released(target, press: 2, at: 5)
        #expect(v.isTrailingQuestion(question, target: target, press: 2, at: 5.2))
        #expect(!v.isTrailingQuestion(.question("你想用蓝色还是绿色？"), target: target, press: 2, at: 5.2))
        #expect(!v.isTrailingQuestion(.attention, target: target, press: 2, at: 5.2))
        #expect(!v.isTrailingQuestion(question, target: target, press: 2, at: 7.5))
        #expect(v.observe(done, target: target, press: 2, at: 8) == false)
        #expect(v.observe(done, target: target, press: 2, at: 8.6) == true)
    }

    @Test func simultaneousChannelsMustAgreeAndQuestionsWin() {
        var frame = CaptionSnapshot(listening: true, readable: true)
        frame.nativeLauncher = true
        frame.overlayOnly = true
        frame.overlayID = 40
        frame.receipt = done
        let question = CaptionMeaning.question("你想喝咖啡还是茶？")
        #expect(frame.verifiedOverlayResponse(done) == done)
        #expect(frame.verifiedOverlayResponse(.completed(99)) == .uncertain)
        #expect(frame.verifiedOverlayResponse(.empty) == .uncertain)
        #expect(frame.verifiedOverlayResponse(question) == question)
        #expect(frame.verifiedOverlayResponse(.attention) == .attention)
        frame.blocked = true
        #expect(frame.verifiedOverlayResponse(done) == .uncertain)
    }

    @Test func receiptRetryRequiresTwoIndependentCleanRenders() {
        func sample(_ text: String, _ x: Double = 0.7) -> [SubtitleLine] {
            [SubtitleLine(text, confidence: 0.3, box: CGRect(x: x, y: 0.55, width: 0.055, height: 0.023))]
        }
        let good = sample("8×9=72")
        let flipped = sample("ZL=6X8")
        #expect(OverlayChoice.confirmReceipt(good,flipped,by: good) == CaptionMeaning.response("8×9=72"))
        #expect(OverlayChoice.confirmReceipt(flipped,good,by: flipped) == .uncertain)
        let edge = sample("8×9=72/)")
        #expect(OverlayChoice.confirmReceipt(edge,good,by: good) == CaptionMeaning.response("8×9=72"))
        #expect(OverlayChoice.confirmReceipt(good,edge,by: edge) == .uncertain)
        #expect(OverlayChoice.confirmReceipt(good,edge,by: sample("8×9=73")) == .uncertain)
        for bad in ["8×9=72？","8×9=72未完成","8×9=73","正在处理","需要你确认","验证码123456"] {
            #expect(!OverlayChoice.canRetryReceipt(sample(bad),good))
        }
        #expect(!OverlayChoice.canRetryReceipt(edge + good,good))
        #expect(!OverlayChoice.canRetryReceipt(edge,sample("8×9=72",0.6)))
    }
}
