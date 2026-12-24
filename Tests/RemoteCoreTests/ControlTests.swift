import Foundation
import Testing
@testable import RemoteCore

private let one = Instance(200, Date(timeIntervalSince1970: 1))
private let two = Instance(200, Date(timeIntervalSince1970: 2))
private func good(_ c: inout Control, _ n: Int = 1) -> [Effect] {
    c.ready(n, one, listening: true, stream: true, route: true, isolated: true)
}

@Test func silentUntilRealExit() {
    var c = Control()
    #expect(c.observe(nil).isEmpty)
    #expect(!c.quit().contains(.exitSound))
    #expect(c.observe(one).isEmpty)
    #expect(c.observe(one).isEmpty) // hidden or minimized
    let effects = c.quit()
    #expect(effects.contains(.requestQuit(one)))
    #expect(!effects.contains(.exitSound))
    #expect(c.quit().isEmpty)
    #expect(!c.quitFailed(one).contains(.exitSound))
    #expect(c.observe(nil).last == .exitSound)
    #expect(c.observe(nil).isEmpty)
}

@Test func dockQuitWithoutRemote() {
    var c = Control()
    _ = c.observe(one)
    #expect(c.observe(nil) == [.closeGate, .cancelAudio, .exitSound])
    #expect(c.quit().isEmpty) // a repeated home key must not cut off the chime
    #expect(c.observe(nil).isEmpty)
}

@Test func rapidReplacementAndStalePID() {
    var c = Control()
    _ = c.observe(one)
    _ = c.quit()
    #expect(!c.observe(two).contains(.exitSound))
    #expect(c.quitFailed(one).isEmpty)
    #expect(c.app == two)
}

@Test func requireAllReadinessEvidence() {
    for i in 0..<16 {
        var c = Control()
        #expect(c.down().contains(.launch))
        #expect(c.down().isEmpty)
        #expect(good(&c).isEmpty)
        _ = c.observe(one)
        let r = c.ready(1, one, listening: i & 1 > 0, stream: i & 2 > 0,
                        route: i & 4 > 0, isolated: i & 8 > 0)
        #expect(r == (i == 15 ? [.openGate(1)] : []))
        #expect(c.phase == (i == 15 ? .talking : .waiting))
    }
}

@Test func tenSessionsNoAutoQuit() {
    var c = Control()
    for n in 1...10 {
        _ = c.observe(one)
        #expect(!c.down().contains(.launch))
        #expect(good(&c, n) == [.openGate(n)])
        #expect(good(&c, n).isEmpty)
        #expect(c.waitExpired(n).isEmpty)
        #expect(c.up() == [.closeGate])
        #expect(c.app == one)
        #expect(c.quit().last == .requestQuit(one))
        #expect(c.observe(nil).last == .exitSound)
    }
}

@Test func releaseAndStaleSignals() {
    var c = Control()
    _ = c.down(); _ = c.up(); _ = c.observe(one)
    #expect(good(&c).isEmpty)
    _ = c.down()
    #expect(good(&c).isEmpty)
    #expect(good(&c, 2) == [.openGate(2)])
    #expect(c.up() == [.closeGate])
    _ = c.down()
    #expect(good(&c, 2).isEmpty)
    _ = c.waitExpired(3)
    #expect(good(&c, 3).isEmpty)
}

@Test func cancelWhileStartingOrSpeaking() {
    var c = Control()
    _ = c.down(); _ = c.quit()
    #expect(c.observe(one).last == .requestQuit(one))
    #expect(good(&c).isEmpty)
    _ = c.observe(nil)
    #expect(c.down().isEmpty)
    _ = c.up()
    #expect(c.down().contains(.launch))
    _ = c.observe(two)
    #expect(c.ready(2, two, listening:true, stream:true, route:true, isolated:true) == [.openGate(2)])
    #expect(c.interrupt() == [.closeGate, .cancelAudio])
    #expect(c.ready(2, two, listening:true, stream:true, route:true, isolated:true).isEmpty)
}

@Test func failedWakeDoesNotClaimAnExit() {
    var c = Control()
    _ = c.down(); _ = c.quit()
    #expect(!c.launchFailed().contains(.exitSound))
    #expect(c.observe(one).isEmpty)
}

@Test func missingProcessDoesNotConsumeNextHoldOrItsDeadline() {
    var c = Control()
    #expect(c.down().contains(.launch))
    let old = c.press
    _ = c.waitExpired(old) // the 12 s hold limit precedes the 15 s click timeout
    _ = c.up()
    #expect(c.down().contains(.launch))
    #expect(c.down().isEmpty)
    #expect(c.waitExpired(old).isEmpty)
    #expect(c.launchExpired(old).isEmpty)
    #expect(c.phase == .waiting)
    #expect(c.observe(one).isEmpty)
    #expect(good(&c, old).isEmpty)
    #expect(good(&c, old + 1) == [.openGate(old + 1)])
    #expect(c.launchExpired(old + 1).isEmpty)
    #expect(c.phase == .talking)
}

@Test func onlyLatestReleasedClickOwnsHomeUntilItsDeadline() {
    for expired in [false, true] {
        var c = Control()
        _ = c.down(); _ = c.up()
        _ = c.down(); _ = c.up()
        _ = c.quit()
        #expect(c.launchExpired(1).isEmpty)
        #expect(c.down().isEmpty) // Home still applies to the second click
        _ = c.up()
        if expired { #expect(c.launchExpired(2).isEmpty) }
        let effects = c.observe(one)
        #expect(effects.contains(.requestQuit(one)) == !expired)
    }
}

@Test func launchTimeoutStillCancelsItsOwnHold() {
    var c = Control()
    _ = c.down()
    #expect(c.launchExpired(1).contains(.closeGate))
    #expect(c.phase == .cancelled)
    #expect(c.launchExpired(1).isEmpty)
    _ = c.up()
    #expect(c.quit().isEmpty)
}

@Test func transientMissingListIsNotExit() {
    var w = ExitWatch()
    #expect(w.inspect([one], terminated:false, now:0) == one)
    #expect(w.inspect([], terminated:false, now:3) == one)
    #expect(w.inspect([], terminated:true, now:4) == one)
    #expect(w.inspect([two], terminated:true, now:4.1) == two)
    #expect(w.inspect([], terminated:true, now:7) == two)
    #expect(w.inspect([], terminated:true, now:7.31) == nil)
}

@Test func repeatOnlyCurrentStableQuestion() {
    var q = PromptQueue()
    #expect(q.update("A", now:0, muted:false) == nil)
    #expect(q.update("A", now:1, muted:true) == nil)
    #expect(q.update("A", now:2, muted:false) == "A")
    #expect(q.update("A", now:3, muted:false) == nil)
    #expect(q.update("A", now:4, muted:false, replay:true) == "A")
    #expect(q.update(nil, now:5, muted:false, replay:true) == nil)
}
