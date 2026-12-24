import Foundation
import Testing
@testable import RemoteCore

struct WakePauseTests {
    let keys = ["Stop Skydive", "Continue", "Speak to Skydive"]
    let target = Instance(42, Date(timeIntervalSince1970: 100))
    @Test func onlyRemainingIncludedUsageIsEligible() {
        for label in ["Paused · 44% of weekly limit left", "50% of 5-hour limit left", "1% of weekly limit left"] {
            #expect(WakePause.permits(buttons: keys, labels: ["Control computer", "Usage", label]))
            #expect(!WakePause.permits(buttons: keys + ["Buy credits"], labels: ["Control computer", "Usage", label]))
            #expect(!WakePause.permits(buttons: keys, labels: ["Control computer", "Usage", label, "Using credits"]))
            #expect(!WakePause.permits(buttons: ["Continue"], labels: ["Control computer", "Usage", label]))
        }
        for label in ["", "Paused", "Limit reached", "0% of weekly limit left", "100% of weekly limit left",
                      "51% of weekly limit left", "Using credits", "44% of weekly limit left?","Paused · 75% used",
                      "Confirm purchase", "Please approve", "44% of weekly limit left\nConfirm"] {
            #expect(!WakePause.permits(buttons: keys, labels: ["Control computer", "Usage", label]))
        }
    }
    @Test func onlyOneStableWakePerPhysicalLaunch() {
        var w = WakePause()
        #expect(w.consume(press: 1, target: target, at: 0, eligible: true, holding: true) == false)
        w.launched(press: 1, at: 1)
        #expect(w.consume(press: 1, target: target, at: 2, eligible: true, holding: true) == false)
        #expect(w.consume(press: 1, target: target, at: 2.1, eligible: false, holding: true) == false)
        #expect(w.consume(press: 1, target: target, at: 2.2, eligible: true, holding: true) == false)
        #expect(w.consume(press: 1, target: target, at: 2.4, eligible: true, holding: true) == true)
        #expect(w.consume(press: 1, target: target, at: 2.8, eligible: true, holding: true) == false)
    }
    @Test func rejectsReleaseTimeoutAndReusedPID() {
        for n in 0...3 {
            var w = WakePause()
            w.launched(press: 1, at: 1)
            #expect(w.consume(press: 1, target: target, at: 2, eligible: true, holding: true) == false)
            let other = Instance(42, Date(timeIntervalSince1970: 104))
            #expect(w.consume(press: n == 0 ? 2 : 1, target: n == 1 ? other : target,
                               at: n == 2 ? 11 : 2.4, eligible: true, holding: n != 3) == false)
            #expect(w.consume(press: 1, target: target, at: 3, eligible: true, holding: true) == false)
        }
    }
}

@Test func delayedPauseDoesNotInheritOpenAudio() {
    var c = Control()
    let app = Instance(66,Date(timeIntervalSince1970: 7))
    _ = c.down(); _ = c.observe(app)
    let start = c.ready(1,app,listening:true,stream:true,route:true,isolated:true)
    #expect(start == [.openGate(1)])
    let paused = c.awaitWakePause(app)
    #expect(paused == [.closeGate, .cancelAudio])
    #expect(c.phase == .waiting && c.held)
    let unready = c.ready(1,app,listening:false,stream:true,route:true,isolated:true)
    #expect(unready.isEmpty)
    _ = c.up()
    let stale = c.ready(1,app,listening:true,stream:true,route:true,isolated:true)
    #expect(stale.isEmpty)
}

extension WakePauseTests {
    @Test func stableComposerStartsOnceAndAllowsOneLaterUsagePause() {
        var w = WakePause()
        #expect(w.startVoice(press: 1, target: target, at: 0, idle: true, stop: false) == false)
        w.launched(press: 1, at: 1)
        for time in [1.05, 1.27, 2.0, 2.1] {
            #expect(w.startVoice(press: 1, target: target, at: time, idle: true, stop: false) == false)
        }
        #expect(w.startVoice(press: 1, target: target, at: 2.35, idle: true, stop: false) == true)
        for time in [2.6, 2.9] {
            #expect(w.startVoice(press: 1, target: target, at: time, idle: true, stop: false) == false)
        }
        #expect(w.consume(press: 1, target: target, at: 3, eligible: true, holding: true) == false)
        #expect(w.consume(press: 1, target: target, at: 3.2, eligible: true, holding: true) == true)
        #expect(w.consume(press: 1, target: target, at: 3.4, eligible: true, holding: true) == false)
    }

    @Test func composerNeedsFreshConsecutiveEvidenceAndHonorsStop() {
        var w = WakePause()
        w.launched(press: 1, at: 1)
        for (time, idle, stop) in [(2.0, true, false), (2.8, true, false), (2.9, false, false),
                                   (3.1, true, false), (3.4, true, true), (3.7, true, false), (4.0, true, false)] {
            #expect(w.startVoice(press: 1, target: target, at: time, idle: idle, stop: stop) == false)
        }
    }

    @Test func composerCannotCrossHoldsInstancesOrLaunchDeadline() {
        let replacement = Instance(target.pid, target.launch.addingTimeInterval(1))
        for (press, app, time) in [(2, target, 2.3), (1, replacement, 2.3), (1, target, 11.0)] {
            var w = WakePause()
            w.launched(press: 1, at: 1)
            #expect(w.startVoice(press: 1, target: target, at: time - 0.3, idle: true, stop: false) == false)
            #expect(w.startVoice(press: press, target: app, at: time, idle: true, stop: false) == false)
        }
    }

    @Test func onlyTheExactIdleLauncherAllowsStartingVoice() {
        typealias Panel = CaptionProbe.Panel
        let buttons = ["Stop Skydive", "Speak to Skydive"]
        let labels = ["Control computer"]
        let idle = Panel(buttons: buttons, labels: labels, launcher: true)
        #expect(CaptionProbe.permitsVoiceStart([idle]))
        #expect(!CaptionProbe.permitsVoiceStart([]))
        #expect(!CaptionProbe.permitsVoiceStart([idle, idle]))
        for panel in [
            Panel(buttons: buttons, labels: labels),
            Panel(buttons: buttons, labels: labels, modal: true, launcher: true),
            Panel(buttons: buttons, disabled: ["Retry"], labels: labels, launcher: true),
            Panel(buttons: keys, labels: labels, launcher: true),
            Panel(buttons: buttons + ["Speak to Skydive"], labels: labels, launcher: true),
            Panel(buttons: ["Speak to Skydive"], labels: labels, launcher: true),
            Panel(buttons: buttons, launcher: true),
            Panel(buttons: buttons, labels: labels + labels, launcher: true),
            Panel(buttons: buttons, labels: labels + ["Usage"], launcher: true)
        ] {
            #expect(!CaptionProbe.permitsVoiceStart([panel]))
        }
    }
}

extension WakePauseTests {
    @Test func transientUnrecognizedWindowMustBeFollowedByTwoCleanReads() {
        var w = WakePause()
        w.launched(press: 3, at: 0)
        var composer = CaptionSnapshot(readable: true)
        composer.voiceStartAvailable = true
        var uncertain = composer
        uncertain.blocked = true
        uncertain.prompt = CaptionProbe.reminder
        for (time, snapshot, expected) in [(1.5, composer, false), (1.7, uncertain, false),
             (2.5, composer, false), (2.6, composer, false), (2.71, composer, true), (3.0, composer, false)] {
            #expect(w.startVoice(press: 3, target: target, at: time, snapshot: snapshot,
                                 inputActive: false, heldStream: true) == expected)
        }
    }

    @Test func aPauseFailureOrActiveMicCannotReenterInitialVoice() {
        var composer = CaptionSnapshot(readable: true)
        composer.voiceStartAvailable = true
        for (message, active) in [(CaptionProbe.resumeReminder, false),
                                  (CaptionProbe.voiceFailureReminder, false), ("", true)] {
            var w = WakePause()
            w.launched(press: 1, at: 1)
            let event = CaptionSnapshot(blocked: true, prompt: message, readable: true)
            #expect(w.startVoice(press: 1, target: target, at: 1.8, snapshot: event,
                                 inputActive: active, heldStream: true) == false)
            for t in [2.0, 2.3] {
                #expect(w.startVoice(press: 1, target: target, at: t, snapshot: composer,
                                     inputActive: false, heldStream: true) == false)
            }
        }
    }
}
