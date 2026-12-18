import AudioToolbox
import Security
import Foundation

/// A point-in-time HAL route check. No audio IO, device changes or permission requests.
public struct AudioSnapshot: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public let loopbackAvailable: Bool
    public let loopbackDefault: Bool
    public let appUsesLoopback: Bool
    /// Pass only to the player. Do not persist or log device UIDs.
    public let speakerUID: String?
    public var speakerReady: Bool { speakerUID != nil }

    public var summary: String {
        let input = !loopbackAvailable ? "未检测到" : loopbackDefault ? "默认输入" : "非默认输入"
        let app = appUsesLoopback ? "正在使用回环输入" : "未确认回环输入"
        return "BlackHole 16ch \(input) · 内建扬声器\(speakerReady ? "就绪" : "未就绪") · Skydive \(app)"
    }

    public var description: String { summary }
    public var debugDescription: String { summary }
}

public enum AudioCheck {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let loopbackUID = "BlackHole16ch_UID"

    public static func read(pid: pid_t?) -> AudioSnapshot {
        let device = loopbackDevice()
        let defaultInput = HAL.word(system, kAudioHardwarePropertyDefaultInputDevice)
        let active = device.map { usesInput(pid: pid, device: $0) } ?? false
        return AudioSnapshot(
            loopbackAvailable: device != nil,
            loopbackDefault: device != nil && device == defaultInput,
            appUsesLoopback: active,
            speakerUID: defaultSpeaker()
        )
    }

    private static func loopbackDevice() -> AudioObjectID? {
        let uid = loopbackUID as CFString
        let id = withExtendedLifetime(uid) {
            HAL.translate(kAudioHardwarePropertyTranslateUIDToDevice, Unmanaged.passUnretained(uid))
        }
        guard let id, HAL.string(id, kAudioDevicePropertyDeviceUID) == loopbackUID,
              HAL.word(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeVirtual,
              HAL.word(id, kAudioDevicePropertyDeviceIsAlive) == 1,
              HAL.ids(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)?.isEmpty == false,
              HAL.ids(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)?.isEmpty == false
        else { return nil }
        return id
    }

    // A built-in headphone jack can share the built-in transport. Require the internal
    // speaker data source ('ispk') and an explicitly unmuted, nonzero output level.
    static func permitsPlayback(transport: UInt32?, source: UInt32?, mute: UInt32?, volume: Float?) -> Bool {
        guard transport == kAudioDeviceTransportTypeBuiltIn, source == 0x6973706B,
              mute == 0, let volume, volume.isFinite, volume > 0, volume <= 1 else { return false }
        return true
    }

    private static func defaultSpeaker() -> String? {
        let output = kAudioObjectPropertyScopeOutput
        guard let id = HAL.word(system, kAudioHardwarePropertyDefaultOutputDevice),
              id != kAudioObjectUnknown, HAL.word(id, kAudioDevicePropertyDeviceIsAlive) == 1,
              let transport = HAL.word(id, kAudioDevicePropertyTransportType),
              transport == kAudioDeviceTransportTypeBuiltIn
        else { return nil }
        let volume = HAL.word(id, kAudioDevicePropertyVolumeScalar, output)
            ?? HAL.word(id, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, output)
        guard permitsPlayback(
            transport: transport,
            source: HAL.word(id, kAudioDevicePropertyDataSource, output),
            mute: HAL.word(id, kAudioDevicePropertyMute, output),
            volume: volume.map(Float.init(bitPattern:))
        ), let uid = HAL.string(id, kAudioDevicePropertyDeviceUID), !uid.isEmpty,
           HAL.word(system, kAudioHardwarePropertyDefaultOutputDevice) == id else { return nil }
        return uid
    }

    // A running client can use multiple input devices. Mixing in any other source
    // or a missing process property must never count as an isolated route.
    static func matchesInput(pid: pid_t, reportedPID: UInt32?, bundle: String?, running: UInt32?,
                             devices: [AudioObjectID]?, target: AudioObjectID) -> Bool {
        pid > 0 && reportedPID == UInt32(bitPattern: pid) && bundle == "com.openai.sky.dive"
            && running == 1 && target != kAudioObjectUnknown && devices == [target]
    }

    // ScreenCaptureKit may acquire the microphone in the macOS replayd
    // process. This is corroborating evidence only, never app attribution.
    // The caller independently verifies the signed, listening target.
    public static func systemCaptureOnLoopback() -> Bool {
        guard #available(macOS 14.2, *), let sink = loopbackDevice(),
              HAL.word(system, kAudioHardwarePropertyDefaultInputDevice) == sink,
              let clients = HAL.ids(system, kAudioHardwarePropertyProcessObjectList,
                                    kAudioObjectPropertyScopeGlobal) else { return false }
        var found = false
        for c in clients {
            guard let active = HAL.word(c, kAudioProcessPropertyIsRunningInput) else { return false }
            if active == 0 { continue }
            guard let raw = HAL.word(c, kAudioProcessPropertyPID) else { return false }
            let pid = pid_t(bitPattern: raw)
            if pid == getpid() { continue }
            guard !found, active == 1, pid > 0,
                  HAL.ids(c, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput) == [sink],
                  isSystemRecorder(pid) else { return false }
            found = true
        }
        return found
    }
    private static func isSystemRecorder(_ pid: pid_t) -> Bool {
        let info = [kSecGuestAttributePid as String: pid] as CFDictionary
        var code: SecCode?, rule: SecRequirement?
        let flags = SecCSFlags(rawValue: 0)
        let req = #"anchor apple and identifier "com.apple.replayd""#
        guard SecRequirementCreateWithString(req as CFString, flags, &rule) == errSecSuccess, let rule,
              SecCodeCopyGuestWithAttributes(nil, info, flags, &code) == errSecSuccess, let code
            else { return false }
        return SecCodeCheckValidity(code, flags, rule) == errSecSuccess
    }

    private static func usesInput(pid: pid_t?, device: AudioObjectID) -> Bool {
        guard #available(macOS 14.2, *), let pid, pid > 0,
              let client = HAL.translate(kAudioHardwarePropertyTranslatePIDToProcessObject, pid)
        else { return false }
        return matchesInput(
            pid: pid, reportedPID: HAL.word(client, kAudioProcessPropertyPID),
            bundle: HAL.string(client, kAudioProcessPropertyBundleID),
            running: HAL.word(client, kAudioProcessPropertyIsRunningInput),
            devices: HAL.ids(client, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput),
            target: device
        )
    }
}

enum HAL {
    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    // The scalar properties queried here are all four bytes (including Float32 and pid_t).
    static func word(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                     _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var key = address(selector, scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &key, 0, nil, &size, &value) == noErr,
              size == MemoryLayout<UInt32>.size else { return nil }
        return value
    }

    static func translate<T>(_ selector: AudioObjectPropertySelector, _ qualifier: T) -> AudioObjectID? {
        var key = address(selector, kAudioObjectPropertyScopeGlobal)
        var value = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: value))
        let status = withUnsafeBytes(of: qualifier) { bytes in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &key,
                                       UInt32(bytes.count), bytes.baseAddress, &size, &value)
        }
        guard status == noErr, size == MemoryLayout<AudioObjectID>.size,
              value != kAudioObjectUnknown else { return nil }
        return value
    }

    static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var key = address(selector, kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &key, 0, nil, &size, &value) == noErr,
              size == MemoryLayout.size(ofValue: value), let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func ids(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                    _ scope: AudioObjectPropertyScope) -> [AudioObjectID]? {
        var key = address(selector, scope)
        var size: UInt32 = 0
        let stride = UInt32(MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyDataSize(id, &key, 0, nil, &size) == noErr,
              size > 0, size % stride == 0, size / stride <= 1024 else { return nil }
        let expected = size
        var values = [AudioObjectID](repeating: 0, count: Int(size / stride))
        guard AudioObjectGetPropertyData(id, &key, 0, nil, &size, &values) == noErr,
              size == expected, !values.contains(AudioObjectID(kAudioObjectUnknown)) else { return nil }
        return values
    }
}
