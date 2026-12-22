import Foundation
import Testing
@testable import RemoteCore

struct ReplyQueueTests {
    private let target = Instance(7, Date(timeIntervalSince1970: 5))
    private let words = "午后可能有小雨，出门记得带伞。"
    private var answer: CaptionFrame { CaptionFrame(.uncertain, words: words) }

    private func delivered() -> ReplyQueue {
        var queue = ReplyQueue()
        queue.release(target, press: 1, at: 1)
        #expect(queue.observe(answer, target: target, press: 1, at: 1.1) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 2.6) == words)
        return queue
    }

    @Test func requiresReleaseAndMatchingPressAndProcessLifetime() {
        var queue = ReplyQueue()
        #expect(queue.observe(answer, target: target, press: 1, at: 1) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 3) == nil)
        #expect(queue.replay(target, press: 1, at: 4) == nil)
        let reusedPID = Instance(target.pid, Date(timeIntervalSince1970: 6))
        for (app, press) in [(target, 2), (reusedPID, 1)] {
            queue.release(target, press: 1, at: 5)
            #expect(queue.observe(answer, target: app, press: press, at: 6) == nil)
            #expect(queue.observe(answer, target: app, press: press, at: 8) == nil)
            #expect(delivered().replay(app, press: press, at: 9) == nil)
        }
    }

    @Test func waitsForStableWordsAndRejectsStaleSamples() {
        var queue = ReplyQueue()
        queue.release(target, press: 1, at: 1)
        let fragment = CaptionFrame(.uncertain, words: "午后可能有小雨。")
        #expect(queue.observe(fragment, target: target, press: 1, at: 1.1) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 2.6) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 3.0) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 6.0) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 7.5) == words)
    }

    @Test func oncePerTurnEvenWhenTheLayerFlickersOrThePunctuationChanges() {
        var queue = delivered()
        let changed = CaptionFrame(.uncertain, words: "午后可能有小雨，出门记得带伞！")
        let frames = [answer, .uncertain, CaptionFrame(.empty), answer, answer, changed, changed]
        for (i, frame) in frames.enumerated() {
            #expect(queue.observe(frame, target: target, press: 1, at: 4 + 1.5 * Double(i)) == nil)
        }
        #expect(queue.replay(target, press: 1, at: 15) == words)
        #expect(queue.observe(answer, target: target, press: 1, at: 16) == nil)
    }

    @Test func newHoldForgetsReplayAndRejectsALingeringAnswer() {
        var queue = delivered()
        queue.clear(keepFingerprint: true)
        #expect(queue.replay(target, press: 1, at: 3) == nil)
        #expect(queue.observe(answer, target: target, press: 1, at: 4) == nil)
        queue.release(target, press: 2, at: 5)
        #expect(queue.observe(answer, target: target, press: 2, at: 5.2) == nil)
        #expect(queue.observe(answer, target: target, press: 2, at: 7) == nil)
        #expect(queue.replay(target, press: 2, at: 7.1) == nil)
        let fresh = CaptionFrame(.uncertain, words: "傍晚会放晴。")
        #expect(queue.observe(fresh, target: target, press: 2, at: 8) == nil)
        #expect(queue.observe(fresh, target: target, press: 2, at: 9.5) == fresh.words)
        #expect(queue.replay(target, press: 2, at: 10) == "傍晚会放晴。")
    }

    @Test func newHoldAlsoCancelsWordsStillBeingVerified() {
        var queue = ReplyQueue()
        queue.release(target, press: 1, at: 1)
        #expect(queue.observe(answer, target: target, press: 1, at: 1.1) == nil)
        queue.clear(keepFingerprint: true)
        #expect(queue.observe(answer, target: target, press: 1, at: 2.6) == nil)
        #expect(queue.replay(target, press: 1, at: 3) == nil)
    }

    @Test func unreadableFramesAndOneBlankDoNotMakeAnOldAnswerFresh() {
        var queue = delivered()
        queue.clear(keepFingerprint: true)
        queue.release(target, press: 2, at: 5)
        #expect(queue.observe(CaptionFrame(.empty), target: target, press: 2, at: 5.2) == nil)
        #expect(queue.observe(.uncertain, target: target, press: 2, at: 6) == nil)
        let variant = CaptionFrame(.uncertain, words: "午后可能有小雨，出门记得带伞！")
        #expect(queue.observe(variant, target: target, press: 2, at: 7) == nil)
        #expect(queue.observe(variant, target: target, press: 2, at: 8.3) == nil)
        #expect(queue.replay(target, press: 2, at: 9) == nil)
    }

    @Test func identicalAnswerIsFreshAfterVerifiedSilenceOrProgressOnTheNextTurn() {
        for progress in [false, true] {
            var queue = delivered()
            queue.clear(keepFingerprint: true)
            queue.release(target, press: 2, at: 5)
            if progress {
                #expect(queue.observe(CaptionFrame(.progress), target: target, press: 2, at: 6) == nil)
            } else {
                #expect(queue.observe(CaptionFrame(.empty), target: target, press: 2, at: 5.2) == nil)
                #expect(queue.observe(CaptionFrame(.empty), target: target, press: 2, at: 6.1) == nil)
            }
            #expect(queue.observe(answer, target: target, press: 2, at: 7) == nil)
            #expect(queue.observe(answer, target: target, press: 2, at: 8.5) == words)
        }
    }

    @Test func quitAndTimeoutRemoveSpeechAndReplay() {
        var queue = delivered()
        queue.clear()
        #expect(queue.replay(target, press: 1, at: 3) == nil)
        queue.release(target, press: 2, at: 4)
        #expect(queue.observe(answer, target: target, press: 2, at: 5) == nil)
        #expect(queue.observe(answer, target: target, press: 2, at: 6.5) == words)
        #expect(queue.replay(target, press: 2, at: 605) == nil)
        queue.release(target, press: 3, at: 610)
        let late = CaptionFrame(.uncertain, words: "雨已经停了。")
        #expect(queue.observe(late, target: target, press: 3, at: 1211) == nil)
        #expect(queue.observe(late, target: target, press: 3, at: 1213) == nil)
        #expect(queue.replay(target, press: 3, at: 1214) == nil)
    }

    private func row(_ text: String, _ index: Int, score: Float = 1, x: CGFloat = 0.30) -> SubtitleLine {
        SubtitleLine(text, confidence: score, box: CGRect(x: x, y: 0.8 - CGFloat(index) * 0.025,
                                                         width: 0.16, height: 0.02))
    }

    @Test func naturalRepliesKeepReadingOrderAndWordBoundaries() {
        let chinese = OverlayChoice.frame([row("出门记得带伞。", 3), row("适合散步。", 1),
                                           row("早上空气清新，", 0), row("午后可能有小雨，", 2)])
        #expect(chinese.words == "早上空气清新，适合散步。午后可能有小雨，出门记得带伞。")
        #expect(chinese.meaning == .uncertain)
        let english = OverlayChoice.frame([row("a great day for a walk.", 1), row("Today is", 0)])
        #expect(english.words == "Today is a great day for a walk.")
        #expect(english.meaning == .uncertain)
    }

    @Test func lowConfidenceNeedsBothTheSameTextAndGeometry() {
        let a = [row("预计明天", 0, score: 0.5), row("上午有雨。", 1, score: 0.5)]
        #expect(OverlayChoice.frame(a).words == nil)
        #expect(OverlayChoice.confirmedFrame(a, by: [a[1], a[0]]).words == "预计明天上午有雨。")
        #expect(OverlayChoice.confirmedFrame(a, by: [a[0], row("下午有雨。", 1)]).words == nil)
        #expect(OverlayChoice.confirmedFrame(a, by: [a[0], row("上午有雨。", 1, x: 0.6)]).words == nil)
        #expect(OverlayChoice.confirmedFrame(a, by: [a[0]]).words == nil)
    }

    @Test func rejectMixedPanelsSensitiveContentAndUnverifiedSurfaces() {
        #expect(OverlayChoice.frame([row(words, 0), row("今天晴。", 1, x: 0.6)]).words == nil)
        #expect(OverlayChoice.frame([row("请保管好验", 0), row("证码 1234。", 1)]).words == nil)
        for text in [CaptionProbe.reminder, "请确认付款。", "密码是蓝色。", "Control computer"] {
            #expect(OverlayChoice.frame([row(text, 0)]).words == nil)
        }
        var snapshot = CaptionSnapshot(listening: true, readable: true)
        #expect(snapshot.verifiedOverlayFrame(answer).words == nil)
        snapshot.nativeLauncher = true
        snapshot.overlayOnly = true
        snapshot.overlayID = 42
        #expect(snapshot.verifiedOverlayFrame(answer).words == words)
        snapshot.blocked = true
        #expect(snapshot.verifiedOverlayFrame(answer).words == nil)
    }

    @Test func thirdReadCanResolveOneGlyphButNeverDisputedFiguresOrSecrets() {
        let a = [row("蓝光更容易散射到眼晴里。", 0, score: 0.5)]
        let b = [row("蓝光更容易散射到眼睛里。", 0, score: 0.5)]
        #expect(OverlayChoice.confirmedFrame(a, by: b).words == nil)
        #expect(OverlayChoice.resolveWords(a, b, by: b).words == b[0].text)
        #expect(OverlayChoice.resolveWords(a, b, by: [row("蓝光更容易散射到眼镜里。", 0)]).words == nil)
        for pair in [("今天最高温度为21度。", "今天最高温度为22度。"),
                     ("今天最高温度为二十度。", "今天最高温度为三十度。"),
                     ("你的密码是今天的日期。", "你的暗码是今天的日期。")] {
            let x = [row(pair.0, 0)], y = [row(pair.1, 0)]
            #expect(OverlayChoice.resolveWords(x, y, by: y).words == nil)
        }
    }
}
