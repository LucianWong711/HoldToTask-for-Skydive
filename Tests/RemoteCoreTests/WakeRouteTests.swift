import Testing
import Foundation
@testable import RemoteCore

struct WakeRouteTests {
    let app = Instance(123, Date(timeIntervalSince1970: 10))
    @Test func twoObservationsAndOnlyOneReopen() {
        var state = BackgroundWake()
        state.begin(app, press: 1)
        #expect(state.needsCheck(target: app, press: 1, at: 1) == true)
        #expect(state.observe(target: app, press: 1, at: 1, windowless: true) == false)
        #expect(state.needsCheck(target: app, press: 1, at: 1.29) == false)
        #expect(state.observe(target: app, press: 1, at: 1.4, windowless: true) == true)
        #expect(state.needsCheck(target: app, press: 1, at: 2) == false)
        #expect(state.observe(target: app, press: 1, at: 3, windowless: true) == false)
    }
    @Test func liveAmbiguousStaleOrReplacedSessionIsNeverReopened() {
        let replaced = Instance(app.pid, app.launch.addingTimeInterval(2))
        for (id, press, time, idle) in [(replaced,1,1.5,true),(app,2,1.5,true),
            (app,1,1.5,false),(app,1,3.5,true),(app,1,0.9,true)] {
            var state = BackgroundWake()
            state.begin(app, press: 1)
            #expect(state.observe(target: app, press: 1, at: 1, windowless: true) == false)
            #expect(state.observe(target: id, press: press, at: time, windowless: idle) == false)
            #expect(state.needsCheck(target: app, press: 1, at: 1.7) == false)
        }
    }
    @Test func releaseOrColdStartCannotReopen() {
        var state = BackgroundWake()
        state.begin(nil, press: 1)
        #expect(state.needsCheck(target: app, press: 1, at: 1) == false)
        state.begin(app, press: 2)
        #expect(state.observe(target: app, press: 2, at: 1, windowless: true) == false)
        state.reset()
        #expect(state.observe(target: app, press: 2, at: 1.6, windowless: true) == false)
    }

    let window = CGRect(x: -1024, y: 0, width: 960, height: 730)
    let frame = CGRect(x: -994, y: 86, width: 36, height: 36)
    @Test func rejectInvalidOrClippedGeometry() {
        for bad in [CGRect.zero, window, frame.offsetBy(dx: -50, dy: 0),
                    CGRect(x: CGFloat.nan, y: 91, width: 36, height: 36)] {
            #expect(WakePoint(frame: bad, window: window, pid: 2, windowID: 3) == nil)
        }
        #expect(WakePoint(frame: frame, window: window, pid: 2, windowID: 0) == nil)
        #expect(WakePoint(frame: frame, window: window, pid: 0, windowID: 3) == nil)
    }
    @Test func movingAwayOrLosingThePointerCancelsTheClick() throws {
        let button = try #require(WakePoint(frame: frame, window: window, pid: 2, windowID: 3))
        #expect(button.pointerMatches(button.center))
        #expect(button.pointerMatches(CGPoint(x: -975.5, y: 103)))
        #expect(!button.pointerMatches(CGPoint(x: -973, y: 104)))
        #expect(!button.pointerMatches(CGPoint(x: CGFloat.nan, y: 104)))
        #expect(!button.pointerMatches(nil))
    }
    @Test func requiresStableWindowHitAndGesture() throws {
        let p = try #require(WakePoint(frame: frame, window: window, pid: 2, windowID: 3))
        #expect(p.center == CGPoint(x: -976, y: 104))
        for other in [nil, WakePoint(frame: frame.offsetBy(dx: 1, dy: 0), window: window, pid: 2, windowID: 3),
                      WakePoint(frame: frame, window: window, pid: 2, windowID: 4),
                      WakePoint(frame: frame, window: window, pid: 3, windowID: 3)] {
            #expect(!p.permits(other, hit: true, foreground: true, idle: true, permitted: true))
        }
        for mask in 0..<16 {
            #expect(p.permits(p, hit: mask & 1 > 0, foreground: mask & 2 > 0,
                              idle: mask & 4 > 0, permitted: mask & 8 > 0) == (mask == 15))
        }
    }
}

extension WakeRouteTests {
    @Test func lockDropsUndeliveredLaunchWithoutForgettingHome() {
        var c = Control()
        #expect(c.down().contains(.launch))
        _ = c.interrupt()
        _ = c.up()
        #expect(c.clearSuspendedLaunch() == true)
        #expect(c.down().contains(.launch))
        _ = c.quit()
        _ = c.up()
        #expect(c.clearSuspendedLaunch() == false)
        #expect(c.observe(app).contains(.requestQuit(app)))
    }
}
