import AppKit
import AudioToolbox
import AVFoundation
import os

// Monotonic and advances across sleep, so a stalled control thread cannot leave
// forwarding enabled. All times used by the relay are in nanoseconds.
private func relayTime() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }

/// The callbacks never wait on each other. A contended render returns silence.
/// Only stereo samples received after the current gate opened enter this FIFO.
struct RelayGate {
    static let timeout: UInt64 = 180_000_000
    private var fifo: [SIMD2<Float>]
    private var first = 0
    private var count = 0
    private var lastInput: UInt64?
    private var lastOutput: UInt64?
    private var lease: UInt64?
    private var openedAt: UInt64 = 0
    private(set) var signalAt: UInt64?
    private(set) var tripped = false

    init(capacity: Int) {
        precondition(capacity > 0)
        fifo = .init(repeating: .zero, count: capacity)
    }

    static func fresh(_ stamp: UInt64?, at now: UInt64) -> Bool {
        guard let stamp, stamp <= now else { return false }
        return now - stamp < timeout
    }

    func healthy(at now: UInt64) -> Bool {
        !tripped && Self.fresh(lastInput, at: now) && Self.fresh(lastOutput, at: now)
            && (lease == nil || Self.fresh(lease, at: now))
    }

    func open(at now: UInt64) -> Bool { lease != nil && healthy(at: now) }

    mutating func close(fault: Bool = false) {
        lease = nil
        signalAt = nil
        tripped = fault
        while count > 0 {
            fifo[first] = .zero
            first = (first + 1) % fifo.count
            count -= 1
        }
    }

    mutating func arm(at now: UInt64) {
        guard healthy(at: now) else { close(fault: true); return }
        if lease == nil { openedAt = now }
        lease = now
    }

    mutating func check(valid: Bool, at now: UInt64) {
        guard lease != nil else { return }
        if valid && healthy(at: now) { lease = now }
        else { close(fault: true) }
    }

    mutating func receive(_ data: UnsafePointer<Float>, frames: Int, at now: UInt64, started: UInt64? = nil, stride: Int = 16) {
        if lease != nil && !healthy(at: now) { close(fault: true) }
        lastInput = now
        // Before the first cue, reject the virtual driver's free-running digital
        // zeros. No voice threshold: a single finite non-zero mic sample counts.
        if lease == nil {
            for i in 0..<frames {
                let x = data[i * stride], y = data[i * stride + 1]
                if x.isFinite, y.isFinite, x != 0 || y != 0 {
                    signalAt = started ?? now
                    break
                }
            }
            return
        }
        // A block acquired before opening must not cross the gate while the
        // input unit is still rendering it, even if the gate reopened meanwhile.
        guard lease != nil, (started ?? now) >= openedAt else { return }
        // One interleaved frame. No mixing or automatic downmix.
        for i in 0..<frames {
            let pair = SIMD2(data[i * stride], data[i * stride + 1])
            guard pair.x.isFinite, pair.y.isFinite else { close(fault: true); return }
            if count == fifo.count {
                first = (first + 1) % fifo.count
                count -= 1
            }
            fifo[(first + count) % fifo.count] = pair
            count += 1
        }
    }

    // The render callback clears all destination buffers before calling this.
    mutating func render(_ out: UnsafeMutablePointer<Float>, frames: Int, at now: UInt64, stride: Int = 2) {
        if lease != nil && !healthy(at: now) { close(fault: true) }
        lastOutput = now
        guard lease != nil else { return }
        for i in 0..<min(frames, count) {
            out[i * stride] = fifo[first].x
            out[i * stride + 1] = fifo[first].y
            fifo[first] = .zero
            first = (first + 1) % fifo.count
            count -= 1
        }
    }
}

struct RelayRoute {
    let source: AudioDeviceID
    let sink: AudioDeviceID
    static let bridge = "com.kingwell.XiaomiRemoteBridgeMac"

    private static func device(_ channels: Int) -> AudioDeviceID? {
        let name = "BlackHole\(channels)ch_UID" as CFString
        let id = withExtendedLifetime(name) {
            HAL.translate(kAudioHardwarePropertyTranslateUIDToDevice, Unmanaged.passUnretained(name))
        }
        guard let id, HAL.string(id, kAudioDevicePropertyDeviceUID) == name as String,
              HAL.word(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeVirtual,
              HAL.word(id, kAudioDevicePropertyDeviceIsAlive) == 1 else { return nil }
        return id
    }

    init?(source: AudioDeviceID, sink: AudioDeviceID, defaultInput: AudioDeviceID?,
          defaultOutput: AudioDeviceID?, systemOutput: AudioDeviceID?) {
        guard source != sink, source != 0, sink != 0,
              let defaultInput, defaultInput != 0, defaultInput != source,
              let defaultOutput, let systemOutput,
              ![0, source, sink].contains(defaultOutput),
              ![0, source, sink].contains(systemOutput) else { return nil }
        self.source = source
        self.sink = sink
    }

    static func current() -> RelayRoute? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let source = device(2), let sink = device(16) else { return nil }
        return RelayRoute(source: source, sink: sink,
                          defaultInput: HAL.word(system, kAudioHardwarePropertyDefaultInputDevice),
                          defaultOutput: HAL.word(system, kAudioHardwarePropertyDefaultOutputDevice),
                          systemOutput: HAL.word(system, kAudioHardwarePropertyDefaultSystemOutputDevice))
    }

    func permitsWriter(_ pid: pid_t, bundle: String?, outputs: [AudioDeviceID]?,
                       expectedPID: pid_t) -> Bool {
        pid > 0 && pid == expectedPID && bundle == Self.bridge && outputs == [source]
    }

    // Some HAL versions list both duplex devices for both scopes of our
    // process. Only our own, direction-checked AUHAL units qualify. No other
    // PID gets this exception, even if its bundle identifier is identical.
    func ownsSink(_ pid: pid_t, outputs: [AudioDeviceID], directionsVerified: Bool) -> Bool {
        directionsVerified && pid == getpid() && outputs.contains(sink)
    }

    /// Only the bridge may feed the first bus and only this process may feed the second.
    /// Validate the HAL client, not an app window title or system default.
    func writer(directionsVerified: Bool) -> pid_t? {
        guard #available(macOS 14.2, *) else { return nil }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bridge)
        guard apps.count == 1, !apps[0].isTerminated,
              let clients = HAL.ids(AudioObjectID(kAudioObjectSystemObject),
                                    kAudioHardwarePropertyProcessObjectList, kAudioObjectPropertyScopeGlobal)
        else { return nil }
        var bridgePID: pid_t?
        var hasSink = false
        for client in clients {
            guard let running = HAL.word(client, kAudioProcessPropertyIsRunningOutput) else { return nil }
            if running == 0 { continue }
            guard running == 1, let outputs = HAL.ids(client, kAudioProcessPropertyDevices,
                                                      kAudioObjectPropertyScopeOutput) else { return nil }
            guard outputs.contains(source) || outputs.contains(sink) else { continue }
            guard let raw = HAL.word(client, kAudioProcessPropertyPID) else { return nil }
            let pid = pid_t(bitPattern: raw)
            if outputs.contains(sink) {
                // The same app can play prompts to a separate physical speaker.
                guard ownsSink(pid, outputs: outputs, directionsVerified: directionsVerified) else { return nil }
                hasSink = true
            } else {
                guard bridgePID == nil, permitsWriter(pid, bundle: HAL.string(client, kAudioProcessPropertyBundleID),
                                                     outputs: outputs, expectedPID: apps[0].processIdentifier)
                else { return nil }
                bridgePID = pid
            }
        }
        return hasSink ? bridgePID : nil
    }
}

/// One explicit AUHAL instance per direction. No DefaultOutput unit, default
/// microphone, aggregate device, hardware format changes or sample-rate conversion.
private final class RelayEndpoint {
    let unit: AudioUnit
    let id: AudioDeviceID
    let input: Bool
    private var bus: UInt32 { input ? 1 : 0 }
    private var deviceScope: UInt32 { input ? kAudioUnitScope_Input : kAudioUnitScope_Output }

    init?(device: AudioDeviceID, input: Bool) {
        var desc = AudioComponentDescription(componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        var instance: AudioUnit?
        guard let component = AudioComponentFindNext(nil, &desc),
              AudioComponentInstanceNew(component, &instance) == noErr, let instance else { return nil }
        unit = instance
        self.input = input
        id = device
        guard set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, UInt32(input ? 1 : 0)),
              set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, UInt32(input ? 0 : 1)),
              set(kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, device),
              bound else { return nil }
    }

    deinit {
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
    }

    private func set<T>(_ key: AudioUnitPropertyID, _ scope: UInt32, _ element: UInt32, _ value: T) -> Bool {
        withUnsafeBytes(of: value) { bytes in
            AudioUnitSetProperty(unit, key, scope, element, bytes.baseAddress, UInt32(bytes.count)) == noErr
        }
    }

    var bound: Bool {
        var actual: UInt32 = 0
        var size: UInt32 = 4
        return AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global,
                                    0, &actual, &size) == noErr && size == 4 && actual == id
    }

    var directionsVerified: Bool {
        func enabled(_ scope: UInt32, _ bus: UInt32, _ expected: UInt32) -> Bool {
            var flag: UInt32 = 0, size: UInt32 = 4
            return AudioUnitGetProperty(unit, kAudioOutputUnitProperty_EnableIO, scope, bus,
                                        &flag, &size) == noErr && size == 4 && flag == expected
        }
        return enabled(kAudioUnitScope_Input, 1, input ? 1 : 0)
            && enabled(kAudioUnitScope_Output, 0, input ? 0 : 1)
    }

    var rate: Double? {
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue: format))
        guard AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, deviceScope, bus,
                                   &format, &size) == noErr,
              format.mChannelsPerFrame == (input ? 2 : 16), [44100.0, 48000.0].contains(format.mSampleRate)
        else { return nil }
        return format.mSampleRate
    }

    func configure(rate: Double, callback: AURenderCallback, context: UnsafeMutableRawPointer) -> Bool {
        let channels: UInt32 = input ? 2 : 16
        let format = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: channels * 4,
            mFramesPerPacket: 1, mBytesPerFrame: channels * 4, mChannelsPerFrame: channels,
            mBitsPerChannel: 32, mReserved: 0)
        let clientScope = input ? kAudioUnitScope_Output : kAudioUnitScope_Input
        let key = input ? kAudioOutputUnitProperty_SetInputCallback : kAudioUnitProperty_SetRenderCallback
        let scope = input ? kAudioUnitScope_Global : kAudioUnitScope_Input
        return set(kAudioUnitProperty_StreamFormat, clientScope, bus, format)
            && set(key, scope, 0, AURenderCallbackStruct(inputProc: callback, inputProcRefCon: context))
            && AudioUnitInitialize(unit) == noErr && bound
    }
}

private final class RelayIO {
    static let maxFrames = 4096
    let route: RelayRoute
    let source, sink: RelayEndpoint
    let rate: Double
    let gate = OSAllocatedUnfairLock(uncheckedState: RelayGate(capacity: maxFrames))
    private let scratch = UnsafeMutablePointer<Float>.allocate(capacity: maxFrames * 2)
    private var inputStarted = false
    private var outputStarted = false
    private var observing: [AudioUnit] = []

    init?(route: RelayRoute) {
        guard let source = RelayEndpoint(device: route.source, input: true),
              let sink = RelayEndpoint(device: route.sink, input: false),
              let rate = source.rate, rate == sink.rate else {
            scratch.deallocate()
            return nil
        }
        self.route = route
        self.source = source
        self.sink = sink
        self.rate = rate
    }

    deinit {
        stop()
        scratch.deallocate()
    }

    func start() -> Bool {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard source.configure(rate: rate, callback: relayReceive, context: context),
              sink.configure(rate: rate, callback: relayRender, context: context),
              source.bound, sink.bound else { return false }
        for unit in [source.unit, sink.unit] {
            guard AudioUnitAddPropertyListener(unit, kAudioOutputUnitProperty_CurrentDevice,
                                               relayDeviceChanged, context) == noErr else { return false }
            observing.append(unit)
        }
        inputStarted = AudioOutputUnitStart(source.unit) == noErr
        guard inputStarted, source.bound, sink.bound else { stop(); return false }
        outputStarted = AudioOutputUnitStart(sink.unit) == noErr
        guard outputStarted, sink.bound else { stop(); return false }
        return true
    }

    func stop() {
        gate.withLockUnchecked { $0.close(fault: true) }
        for unit in observing {
            AudioUnitRemovePropertyListenerWithUserData(unit, kAudioOutputUnitProperty_CurrentDevice,
                                                       relayDeviceChanged, Unmanaged.passUnretained(self).toOpaque())
        }
        observing.removeAll()
        if outputStarted { AudioOutputUnitStop(sink.unit); outputStarted = false }
        if inputStarted { AudioOutputUnitStop(source.unit); inputStarted = false }
    }

    func receive(_ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>,
                 _ time: UnsafePointer<AudioTimeStamp>, _ n: UInt32) {
        guard n > 0, n <= Self.maxFrames else { fault(); return }
        let started = relayTime()
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers:
            AudioBuffer(mNumberChannels: 2, mDataByteSize: n * 8, mData: scratch))
        guard AudioUnitRender(source.unit, flags, time, 1, n, &list) == noErr,
              list.mNumberBuffers == 1, list.mBuffers.mData == UnsafeMutableRawPointer(scratch),
              list.mBuffers.mNumberChannels == 2, list.mBuffers.mDataByteSize == n * 8
        else { fault(); return }
        if flags.pointee.contains(.unitRenderAction_OutputIsSilence) {
            memset(scratch, 0, Int(n) * 8)
        }
        _ = gate.withLockIfAvailableUnchecked {
            $0.receive(scratch, frames: Int(n), at: relayTime(), started: started, stride: 2)
        }
    }

    func fault() {
        _ = gate.withLockIfAvailableUnchecked { $0.close(fault: true) }
    }
}

private let relayDeviceChanged: AudioUnitPropertyListenerProc = { context, _, _, _, _ in
    // Route invalidation does not wait for the main run loop watchdog.
    let io = Unmanaged<RelayIO>.fromOpaque(context).takeUnretainedValue()
    io.gate.withLockUnchecked { $0.close(fault: true) }
}

private let relayReceive: AURenderCallback = { context, flags, time, _, frames, _ in
    Unmanaged<RelayIO>.fromOpaque(context).takeUnretainedValue().receive(flags, time, frames)
    return noErr
}

private let relayRender: AURenderCallback = { context, _, _, _, frames, list in
    let io = Unmanaged<RelayIO>.fromOpaque(context).takeUnretainedValue()
    guard let list else { io.fault(); return noErr }
    for buffer in UnsafeMutableAudioBufferListPointer(list) {
        if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
    }
    guard list.pointee.mNumberBuffers == 1, frames > 0, frames <= RelayIO.maxFrames,
          list.pointee.mBuffers.mNumberChannels == 16, list.pointee.mBuffers.mDataByteSize == frames * 64,
          let out = list.pointee.mBuffers.mData?.assumingMemoryBound(to: Float.self)
    else { io.fault(); return noErr }
    _ = io.gate.withLockIfAvailableUnchecked { $0.render(out, frames: Int(frames), at: relayTime(), stride: 16) }
    return noErr
}

/// Opt-in only. Call on the main thread. The controller must verify the current
/// ATVV session, Skydive input and hold separately before opening the gate.
public final class AudioRelay {
    /// No device opening, playback or permission prompt.
    public static var routeAvailable: Bool { RelayRoute.current() != nil }
    private var io: RelayIO?
    private var timer: Timer?
    private var writer: pid_t?
    private var checked: UInt64?

    public init() {}
    deinit { stop() }

    @discardableResult
    public func start() -> Bool {
        precondition(Thread.isMainThread)
        guard io == nil else { return true }
        guard #available(macOS 14.2, *), AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let route = RelayRoute.current(), let session = RelayIO(route: route), session.start()
        else { return false }
        io = session
        let watch = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.inspect() }
        timer = watch
        RunLoop.main.add(watch, forMode: .common)
        return true
    }

    public var healthy: Bool {
        guard let io, RelayGate.fresh(checked, at: relayTime()) else { return false }
        return io.gate.withLockUnchecked { $0.healthy(at: relayTime()) }
    }

    /// HAL output ownership only. Virtual devices clock silence even when no one speaks.
    public var sourceActive: Bool { writer != nil && healthy }

    public var isRunning: Bool { io != nil }

    public var signalTime: UInt64? {
        io?.gate.withLockUnchecked { $0.signalAt } ?? nil
    }

    public var isOpen: Bool {
        io?.gate.withLockUnchecked { $0.open(at: relayTime()) } ?? false
    }

    public func setOpen(_ open: Bool) {
        precondition(Thread.isMainThread)
        if !open {
            io?.gate.withLockUnchecked { $0.close() }
            return
        }
        let expected = writer
        inspect()
        guard let io, sourceActive, writer == expected else { return }
        io.gate.withLockUnchecked { $0.arm(at: relayTime()) }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        io?.stop()
        io = nil
        checked = nil
        writer = nil
    }

    private func inspect() {
        guard let io else { return }
        guard let current = RelayRoute.current(), current.source == io.route.source,
              current.sink == io.route.sink, io.source.bound, io.sink.bound,
              io.source.rate == io.rate, io.sink.rate == io.rate,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { stop(); return }
        let active = current.writer(directionsVerified: io.source.directionsVerified && io.sink.directionsVerified)
        let stable = active != nil && active == writer
        writer = active
        checked = relayTime()
        io.gate.withLockUnchecked { $0.check(valid: stable, at: relayTime()) }
    }
}
