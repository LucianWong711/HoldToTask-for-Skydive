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
