import Testing
@testable import RemoteCore

struct StartupTests {
    @Test func onlyInstalledOptInSkipsDialog() {
        for installed in [true, false] {
            for optedIn in [true, false] {
                let direct = installed && optedIn
                #expect(Startup.select(arguments: [], installed: installed, optedIn: optedIn)
                        == (direct ? .standby : .idle))
                #expect(Startup.select(arguments: ["--voice-test", "--read-questions"],
                                       installed: installed, optedIn: optedIn)
                        == (direct ? .standby : .confirm))
                #expect(Startup.select(arguments: ["--login", "--read-questions"],
                                       installed: installed, optedIn: optedIn)
                        == (direct ? .standby : .idle))
            }
        }
    }
    @Test func diagnosticsNeverArm() {
        #expect(Startup.select(arguments: ["--prepare-access","--voice-test"],
                               installed: true, optedIn: true) == .prepareAccess)
        #expect(Startup.select(arguments: ["--menu-check","--voice-test"],
                               installed: true, optedIn: true) == .menuCheck)
    }
    @Test func waitsForDevicesAndVerifiesRelay() {
        #expect(Startup.step(expired: false, permitted: false, busy: false, active: false, healthy: false) == .wait)
        #expect(Startup.step(expired: false, permitted: true, busy: false, active: false, healthy: false) == .start)
        #expect(Startup.step(expired: false, permitted: true, busy: false, active: true, healthy: false) == .retry)
        #expect(Startup.step(expired: false, permitted: true, busy: false, active: true, healthy: true) == .ready)
        #expect(Startup.step(expired: false, permitted: true, busy: true, active: true, healthy: false) == .end)
        #expect(Startup.step(expired: true, permitted: true, busy: false, active: false, healthy: false) == .end)
        #expect(Startup.step(expired: false, permitted: false, busy: false, active: true, healthy: true) == .end)
    }
    @Test func systemReturnRequiresPriorLiveSessionAndDesktop() {
        var value = StandbyReturn()
        for (opt, eligible, ready) in [(false,true,true), (true,false,true), (true,true,false)] {
            value.pause(optedIn: opt, eligible: eligible, ready: ready)
            #expect(!value.pending)
        }
        value.pause(optedIn: true, eligible: true, ready: true)
        value.pause(optedIn: true, eligible: true, ready: false)
        #expect(value.takeIfReady(optedIn: true, atDesktop: false, idle: true) == false)
        #expect(value.takeIfReady(optedIn: true, atDesktop: true, idle: true) == true)
        #expect(value.takeIfReady(optedIn: true, atDesktop: true, idle: true) == false)
    }

    @Test func cancelledOrBusySessionNeverRestartsOnWake() {
        var value = StandbyReturn()
        value.pause(optedIn: true, eligible: true, ready: true)
        value.cancel()
        #expect(value.takeIfReady(optedIn: true, atDesktop: true, idle: true) == false)
        for (opt,idle) in [(false,true),(true,false)] {
            value.pause(optedIn: true, eligible: true, ready: true)
            #expect(value.takeIfReady(optedIn: opt, atDesktop: true, idle: idle) == false)
            #expect(!value.pending)
        }
    }
}
