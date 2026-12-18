import Testing
@testable import RemoteCore

// Synthetic observations only. Never inspect an application or launch Skydive.
struct CaptionProbeTests {
    typealias Panel = CaptionProbe.Panel

    @Test func missingTreeGetsOneFreshReadAndCannotReuseOldProof() {
        let missing = CaptionSnapshot()
        let listening = CaptionProbe.evaluate([Panel(buttons: ["Expand voice input", "Stop Skydive"], launcher: true)])
        let paused = CaptionProbe.evaluate([Panel(buttons: ["Continue", "Speak to Skydive", "Stop Skydive"], launcher: true)])
        #expect(paused.blocked && !paused.listening && paused.prompt == CaptionProbe.resumeReminder)
        for final in [missing, listening, paused] {
            var calls = 0, pauses = 0
            let sample = CaptionProbe.retryMissing(read: {
                calls += 1
                return calls == 1 ? missing : final
            }, pause: { pauses += 1 })
            #expect(sample.retried && sample.snapshot == final)
            #expect(calls == 2 && pauses == 1)
        }
    }

    @Test func pauseAndExplicitMicStatesAreNeverRetried() {
        for button in ["Continue", "Paused", "Unmute microphone", "Speak to Skydive", "Cancel voice connection", "Voice paused"] {
            let first = CaptionProbe.evaluate([Panel(buttons: [button], launcher: true)])
            #expect(first.readable && !first.listening)
            var calls = 0
            let sample = CaptionProbe.retryMissing(read: { calls += 1; return first },
                                                   pause: { Issue.record("Unexpected retry") })
            #expect(calls == 1 && !sample.retried && sample.snapshot == first)
        }
    }

    @Test func absentOrUnattributedTextDoesNotCount() {
        #expect(CaptionProbe.evaluate([]) == CaptionSnapshot())
        let unknown = Panel(buttons: ["Stop", "Microphone"], labels: ["Listening", "你想用蓝色还是绿色？"])
        #expect(CaptionProbe.evaluate([unknown]) == CaptionSnapshot())
        #expect(!CaptionProbe.evaluate([Panel(disabled: ["Listening"])]).listening)
    }

    @Test func onlyRecognizedControlsInTheSamePanel() {
        #expect(CaptionProbe.evaluate([Panel(buttons: ["Listening"])]).listening)
        #expect(CaptionProbe.evaluate([Panel(buttons: ["停止聆听"])]).listening)
        let liveControl = Panel(buttons: ["Mute microphone"])
        let labelOnly = Panel(labels: ["Listening"])
        #expect(!CaptionProbe.evaluate([liveControl]).listening)
        #expect(!CaptionProbe.evaluate([liveControl, labelOnly]).listening)
        #expect(CaptionProbe.evaluate([Panel(buttons: ["Mute microphone"], labels: ["Listening"])]).listening)
        #expect(!CaptionProbe.evaluate([Panel(buttons: ["Not listening"])]).listening)
        #expect(!CaptionProbe.evaluate([Panel(buttons: ["Listening"], disabled: ["Mute microphone"])]).listening)
        #expect(!CaptionProbe.evaluate([Panel(buttons: ["Stop listening"]), liveControl]).listening)
    }

    @Test func idleStartingOrMutedWinsOverStaleStatus() {
        for control in ["Starting voice", "Speak to Skydive", "Cancel voice connection",
                        "Unmute microphone", "Voice paused", "麦克风已静音", "正在连接", "Starting voice…",
                        "Not listening", "Reconnecting...", "正在连接…"] {
            let panel = Panel(buttons: ["Listening", control])
            let state = CaptionProbe.evaluate([panel])
            #expect(state.readable)
            #expect(!state.listening)
            #expect(state.prompt == nil)
        }
    }

    @Test func aModalOrUsageBlockerWithholdsTheQuestion() {
        let live = Panel(buttons: ["Listening"], labels: ["你想用蓝色还是绿色？"])
        for obstacle in [Panel(modal: true), Panel(labels: ["Allow microphone access to use voice"]),
                         Panel(labels: ["你的用量已达到上限"]), Panel(labels: ["Couldn’t start voice"]),
                         Panel(buttons: ["Retry"])] {
            let state = CaptionProbe.evaluate([live, obstacle])
            #expect(!state.listening)
            #expect(state.blocked && state.readable)
            #expect(state.prompt == "需要你查看屏幕")
        }
    }

    @Test func onlyTheExactNativeFailureHasASpecificSpokenReminder() {
        for label in ["Couldn’t start voice", "Couldn't start voice", "无法启动语音"] {
            let failure = Panel(buttons: ["Retry", "Stop Skydive", "Listening"], labels: [label], launcher: true)
            let result = CaptionProbe.evaluate([failure])
            #expect(result.prompt == CaptionProbe.voiceFailureReminder)
            #expect(result.blocked && !result.listening && !result.includedPause)
            #expect(CaptionProbe.evaluate([failure, Panel(modal: true)]).prompt == CaptionProbe.reminder)
        }
        for other in [Panel(buttons: ["Retry"], launcher: true),
                      Panel(buttons: ["Retry"], labels: ["Couldn’t start voice"]),
                      Panel(buttons: ["Retry"], labels: ["Couldn’t start voice"], modal: true, launcher: true)] {
            let result = CaptionProbe.evaluate([other])
            #expect(result.blocked && result.prompt == CaptionProbe.reminder)
        }
    }
    @Test func managedComposerNeedsBothButtonsAndNoUsagePrompt() {
        let mic = "Mute microphone", stop = "Stop Skydive"
        func check(_ names: [String], _ launcher: Bool = true) -> CaptionSnapshot {
            CaptionProbe.evaluate([Panel(buttons: names, launcher: launcher)])
        }
        #expect(check([mic, stop]).listening)
        #expect(check([mic, stop]).nativeLauncher)
        #expect(!check([mic, stop], false).listening)
        #expect(!check([mic]).listening)
        #expect(check(["Expand voice input", stop]).nativeLauncher)
        #expect(!check(["Expand voice input", stop, "Continue"]).listening)
        #expect(!check(["Expand voice input", stop, "Speak to Skydive"]).listening)
        #expect(!check([stop, "Speak to Skydive"]).listening)
        #expect(!check([stop, "Cancel voice connection"]).listening)
        #expect(!check([stop, mic, "Continue"]).listening)
        #expect(check([stop, mic, "Continue"]).blocked)
    }

    @Test func onlySimpleChoicesCanBeReadVerbatim() {
        for question in ["你想用蓝色还是绿色？", "要把图表放在第一页还是第二页？", "将图片放在左边还是右边?"] {
            let state = CaptionProbe.evaluate([Panel(buttons: ["Listening"], labels: [question, question])])
            #expect(state.prompt == question)
            #expect(!state.blocked)
        }
    }

    @Test func progressOrAnUnrelatedPanelCannotSupplyAQuestion() {
        let live = Panel(buttons: ["Listening"], labels: ["正在计算", "Control computer"])
        let other = Panel(labels: ["你想用蓝色还是绿色？"])
        #expect(CaptionProbe.evaluate([other, live]).prompt == nil)
    }

    @Test func uncertainOrSensitiveRequestsAreNeverQuoted() {
        for labels in [
            ["请确认删除文件"], ["即将发送消息"], ["请支付 100 元"], ["请提供验证码 123456"],
            ["你想用蓝色还是绿色？\n密码是 1234"], ["要发给谁？"], ["把报告发到 a@b.example？"],
            ["你想用蓝色还是绿色？", "是否发送？"], ["Would you like to continue?"],
            ["你想用蓝色还是绿色？\u{202e}"], ["你想用蓝色还是绿色？\n"]
        ] {
            let state = CaptionProbe.evaluate([Panel(buttons: ["Listening"], labels: labels)])
            #expect(state.prompt == "需要你查看屏幕")
        }
    }
}
