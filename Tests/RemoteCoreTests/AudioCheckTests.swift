import CoreAudio
import Testing
@testable import RemoteCore

struct AudioCheckTests {
    private func speaker(transport: UInt32? = kAudioDeviceTransportTypeBuiltIn,
                         source: UInt32? = 0x6973706B, mute: UInt32? = 0,
                         volume: Float? = 0.5) -> Bool {
        AudioCheck.permitsPlayback(transport: transport, source: source, mute: mute, volume: volume)
    }

    @Test func onlyKnownAudibleInternalSpeakerIsPermitted() {
        #expect(speaker())
        #expect(speaker(volume: 1))
        #expect(!speaker(transport: nil))
        #expect(!speaker(transport: kAudioDeviceTransportTypeVirtual))
        #expect(!speaker(transport: kAudioDeviceTransportTypeUSB))
        #expect(!speaker(source: nil))
        #expect(!speaker(source: kAudioStreamTerminalTypeHeadphones))
        #expect(!speaker(mute: 1))
        #expect(!speaker(mute: nil))
        for level: Float? in [nil, 0, -0.1, 1.1, .nan, .infinity] {
            #expect(!speaker(volume: level))
        }
    }

    private func route(pid: Int32 = 32, reported: UInt32? = 32, bundle: String? = "com.openai.sky.dive",
                       running: UInt32? = 1, devices: [UInt32]? = [7], target: UInt32 = 7) -> Bool {
        AudioCheck.matchesInput(pid: pid, reportedPID: reported, bundle: bundle,
                                running: running, devices: devices, target: target)
    }

    @Test func inputMustBeActiveAndBelongToTheExactClient() {
        #expect(route())
        #expect(!route(pid: 0, reported: 0))
        #expect(!route(reported: nil))
        #expect(!route(reported: 33))
        #expect(!route(bundle: nil))
        #expect(!route(bundle: "com.openai.codex"))
        #expect(!route(running: nil))
        #expect(!route(running: 0))
        #expect(!route(devices: [0], target: 0))
        #expect(!route(devices: nil))
        #expect(!route(devices: []))
        #expect(!route(devices: [9]))
        #expect(!route(devices: [7, 9]))
    }

    @Test func diagnosticsDoNotIncludeIdentifiersOrConflateDefaultWithActiveInput() {
        let inactive = AudioSnapshot(loopbackAvailable: true, loopbackDefault: true,
                                     appUsesLoopback: false, speakerUID: "private-device")
        #expect(inactive.speakerReady)
        #expect(inactive.summary.contains("未确认"))
        #expect(!String(describing: inactive).contains("private-device"))
        #expect(!String(reflecting: inactive).contains("private-device"))
        let active = AudioSnapshot(loopbackAvailable: true, loopbackDefault: false,
                                   appUsesLoopback: true, speakerUID: nil)
        #expect(!active.speakerReady)
        #expect(active.summary.contains("非默认输入"))
        #expect(active.summary.contains("正在使用"))
    }
}
