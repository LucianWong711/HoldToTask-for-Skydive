import Foundation
import CoreAudio
import CryptoKit
import Darwin

/// Explicit user opt-in only. Examines HAL properties, never opens an audio stream.
/// Only the two known virtual devices may have their nominal sample rates set.
enum AudioSetup {
    private struct Stop: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    private enum Field: String, Codable, CaseIterable {
        // Selecting output can change where alerts are played. Always check alerts next.
        case rate2, rate16, output, alerts, input
        var label: String {
            switch self {
            case .rate2: return "BlackHole 2ch → 48 kHz"
            case .rate16: return "BlackHole 16ch → 48 kHz"
            case .output: return "Mac output → built-in speakers"
            case .alerts: return "Alerts → built-in speakers"
            case .input: return "Mac input → BlackHole 16ch"
            }
        }
        var selector: AudioObjectPropertySelector {
            switch self {
            case .rate2, .rate16: return kAudioDevicePropertyNominalSampleRate
            case .output: return kAudioHardwarePropertyDefaultOutputDevice
            case .alerts: return kAudioHardwarePropertyDefaultSystemOutputDevice
            case .input: return kAudioHardwarePropertyDefaultInputDevice
            }
        }
        var isRate: Bool { self == .rate2 || self == .rate16 }
    }

    // Persistent references are UID fingerprints, never transient HAL IDs, raw UIDs or names.
    private enum Value: Codable, Equatable {
        case device(Data)
        case rate(Double)
        static func uid(_ value: String) -> Self { .device(Data(SHA256.hash(data: Data(value.utf8)))) }
    }
    private struct Change: Equatable, Codable {
        let field: Field
        let old: Value
        let new: Value
        var reversed: Change { Change(field: field, old: new, new: old) }
    }
    private protocol Driver {
        func read(_ field: Field) throws -> Value
        func target(_ field: Field) throws -> Value
        func check(_ change: Change) throws
        func write(_ field: Field, _ value: Value) throws
    }
    private static let changed = Stop("Audio settings changed. Refresh and review them first.")
    private static let unavailable = Stop("Reconnect the original audio device and check Sound settings.")
    private static let failed = Stop("Audio change could not be verified. Close audio apps and check Sound settings.")
    private static let missing = Stop("Check the audio backup. Existing settings were left alone.")
    private static let occupied = Stop("Keep the existing audio backup. Restore or review the previous settings first.")

    private struct Live: Driver {
        private let system = AudioObjectID(kAudioObjectSystemObject)
        private let output = kAudioObjectPropertyScopeOutput
        private let input = kAudioObjectPropertyScopeInput

        private func devices() throws -> [AudioObjectID] {
            guard let list = HAL.ids(system,kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal),
                  list.count == Set(list).count else { throw unavailable }
            return list
        }
        private func identity(_ id: AudioObjectID) throws -> Value {
            guard id != 0, let name = HAL.string(id,kAudioDevicePropertyDeviceUID), !name.isEmpty,
                  HAL.word(id,kAudioDevicePropertyDeviceIsAlive) == 1 else { throw unavailable }
            let uid = name as CFString
            let translated = withExtendedLifetime(uid) {
                HAL.translate(kAudioHardwarePropertyTranslateUIDToDevice,Unmanaged.passUnretained(uid))
            }
            guard translated == id else { throw unavailable }
            return .uid(name)
        }
        private func resolve(_ value: Value, _ field: Field) throws -> AudioObjectID {
            guard case .device(let digest) = value, digest.count == 32 else { throw missing }
            let matches = try devices().filter { id in
                guard let name = HAL.string(id,kAudioDevicePropertyDeviceUID) else { return false }
                return Value.uid(name) == value
            }
            let scope = field == .input ? input : output
            let capability = field == .alerts ? kAudioDevicePropertyDeviceCanBeDefaultSystemDevice
                                             : kAudioDevicePropertyDeviceCanBeDefaultDevice
            guard matches.count == 1, let id = matches.first, try identity(id) == value,
                  HAL.word(id,capability,scope) == 1,
                  HAL.ids(id,kAudioDevicePropertyStreams,scope)?.isEmpty == false else { throw unavailable }
            return id
        }
        private func loopback(_ field: Field) throws -> AudioObjectID {
            let n = field == .rate2 ? 2 : 16
            let name = "BlackHole\(n)ch_UID"
            let matches = try devices().filter { HAL.string($0,kAudioDevicePropertyDeviceUID) == name }
            guard matches.count == 1, let id = matches.first, try identity(id) == .uid(name),
                  HAL.word(id,kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeVirtual,
                  HAL.ids(id,kAudioDevicePropertyStreams,input)?.isEmpty == false,
                  HAL.ids(id,kAudioDevicePropertyStreams,output)?.isEmpty == false else {
                throw Stop("Install or check BlackHole \(n)ch.")
            }
            return id
        }
        private func speakers() throws -> AudioObjectID {
            let matches = try devices().filter {
                HAL.word($0,kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeBuiltIn &&
                HAL.word($0,kAudioDevicePropertyDataSource,output) == 0x6973706B &&
                HAL.word($0,kAudioDevicePropertyDeviceIsAlive) == 1
            }
            guard matches.count == 1, let id = matches.first else {
                throw Stop("Select built-in speakers in Sound settings.")
            }
            return id
        }
        private func address(_ f: Field) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector:f.selector, mScope:kAudioObjectPropertyScopeGlobal,
                                       mElement:kAudioObjectPropertyElementMain)
        }
        func target(_ field: Field) throws -> Value {
            if field.isRate { _ = try loopback(field); return .rate(48000) }
            let id = try field == .input ? loopback(field) : speakers()
            let value = try identity(id)
            guard try resolve(value, field) == id else { throw unavailable }
            return value
        }
        func read(_ field: Field) throws -> Value {
            if field.isRate {
                let id = try loopback(field)
                var hz: Double = 0
                var bytes = UInt32(MemoryLayout<Double>.size)
                var a = address(field)
                guard AudioObjectGetPropertyData(id,&a,0,nil,&bytes,&hz) == noErr, bytes == 8,
                      hz.isFinite, hz > 0 else { throw failed }
                return .rate(hz)
            }
            guard let id = HAL.word(system,field.selector) else { throw unavailable }
            return try identity(id)
        }
        func check(_ c: Change) throws {
            let f = c.field
            var a = address(f)
            let id = try f.isRate ? loopback(f) : system
            var ok = DarwinBoolean(false)
            guard AudioObjectIsPropertySettable(id,&a,&ok) == noErr, ok.boolValue else { throw failed }
            if f.isRate {
                guard case .rate(let old) = c.old, case .rate(let new) = c.new,
                      [old,new].allSatisfy({ $0.isFinite && $0 >= 8000 && $0 <= 768000 }),
                      HAL.word(id,kAudioDevicePropertyDeviceIsRunningSomewhere) == 0 else {
                    throw Stop("Quit apps using BlackHole before changing its sample rate.")
                }
            } else {
                _ = try resolve(c.old,f)
                _ = try resolve(c.new,f)
            }
        }
        func write(_ f: Field, _ value: Value) throws {
            var a = address(f)
            let status: OSStatus
            if f.isRate, case .rate(var hz) = value {
                let id = try loopback(f)
                status = AudioObjectSetPropertyData(id,&a,0,nil,UInt32(MemoryLayout<Double>.size),&hz)
            } else {
                guard !f.isRate else { throw missing }
                var id = try resolve(value,f)
                status = AudioObjectSetPropertyData(system,&a,0,nil,UInt32(MemoryLayout<AudioObjectID>.size),&id)
            }
            guard status == noErr else { throw failed }
            for _ in 0..<25 {
                Thread.sleep(forTimeInterval:0.04)
                if (try? read(f)) == value { return }
            }
            throw failed
        }
    }

    private static func difference(_ driver: Driver, _ f: Field) throws -> Change? {
        let goal = try driver.target(f)
        let prior = try driver.read(f)
        return prior == goal ? nil : Change(field:f,old:prior,new:goal)
    }
    static func inspect() -> [String] {
        let driver = Live()
        var actions = [String]()
        for f in Field.allCases {
            do {
                if let c = try difference(driver,f) {
                    actions.append(f.label)
                    try driver.check(c)
                }
            } catch {
                if !actions.contains(error.localizedDescription) { actions.append(error.localizedDescription) }
            }
        }
        return actions
    }

    private static func plan(_ driver: Driver) throws -> [Change] {
        try Field.allCases.compactMap { try difference(driver,$0) }
    }
    private static func restorePlan(_ driver: Driver, _ backup: [Change]) throws -> [Change] {
        let fields = backup.map(\.field)
        guard !fields.isEmpty, fields == Field.allCases.filter({fields.contains($0)}) else {throw missing}
        return try backup.compactMap { c in
            guard c.new != c.old, try driver.target(c.field) == c.new else { throw missing }
            let now = try driver.read(c.field)
            if now == c.old { return nil }
            guard now == c.new else { throw changed }
            return c.reversed
        }
    }
    private static func run(_ driver: Driver, _ changes: [Change], save: () throws -> Void,
                            clear: () throws -> Void) throws {
        // macOS may make alerts follow the default output. Keep an in-memory
        // guard for that route even if it was already correct and not backed up.
        var steps = changes
        let output = steps.first(where: { $0.field == .output })
        if let i = steps.firstIndex(where: { $0.field == .output }),
           !steps.contains(where: { $0.field == .alerts }) {
            let alerts = try driver.read(.alerts)
            steps.insert(Change(field: .alerts, old: alerts, new: alerts), at: i + 1)
        }
        let alerts = steps.first(where: { $0.field == .alerts })
        for c in steps {
            guard try driver.read(c.field) == c.old else { throw changed }
            try driver.check(c)
        }
        try save()
        var attempted = Set<Field>()
        do {
            for c in steps {
                let now = try driver.read(c.field)
                let coupled = c.field == .alerts && attempted.contains(.output) && output?.new == now
                guard now == c.old || coupled else { throw changed }
                if now == c.new { continue }
                try driver.check(c)
                if c.field == .output, let alerts {
                    guard try driver.read(.alerts) == alerts.old else { throw changed }
                    attempted.insert(.alerts)
                }
                attempted.insert(c.field)
                try driver.write(c.field,c.new)
            }
            for c in steps {
                guard try driver.read(c.field) == c.new else { throw changed }
            }
        } catch {
            // If another app has selected a third route, leave it alone.
            for c in steps where attempted.contains(c.field) {
                guard let now = try? driver.read(c.field), now != c.old else { continue }
                let followsOutput = c.field == .alerts && attempted.contains(.output)
                    && (output?.old == now || output?.new == now)
                guard now == c.new || followsOutput else { continue }
                if c.field == .output, let alerts {
                    guard let current = try? driver.read(.alerts),
                          [alerts.old, alerts.new, c.new].contains(current) else { continue }
                }
                do {
                    try driver.check(c.reversed)
                    try driver.write(c.field,c.old)
                } catch { continue }
            }
            guard steps.allSatisfy({ (try? driver.read($0.field)) == $0.old }) else {
                throw Stop("Audio changed during setup. The backup was kept. Review Sound settings before restoring.")
            }
            try clear()
            throw error
        }
    }

    private static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/HoldToTask",isDirectory:true)
    private static let file = directory.appendingPathComponent("audio-v1.plist")
    static var hasBackup: Bool {
        var st = stat()
        return lstat(file.path,&st) == 0 || errno != ENOENT
    }
    private static func locked(_ body: () throws -> String) throws -> String {
        guard getuid() != 0 && getuid() == geteuid() else {throw missing}
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,
                                                attributes:[.posixPermissions:0o700])
        let fd = open(directory.path,O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw missing }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd,&st) == 0, st.st_uid == getuid(), st.st_mode & 0o077 == 0,
              flock(fd,LOCK_EX | LOCK_NB) == 0 else { throw missing }
        return try body()
    }
    private static func load() throws -> Data {
        var st = stat()
        guard lstat(file.path,&st) == 0, st.st_uid == getuid(), st.st_mode & S_IFMT == S_IFREG,
              st.st_mode & 0o077 == 0, st.st_nlink == 1, st.st_size > 0, st.st_size <= 16384 else { throw missing }
        return try Data(contentsOf:file)
    }
    private static func remove(_ expected: Data) throws {
        guard try load() == expected else { throw missing }
        try FileManager.default.removeItem(at:file)
    }
    static func apply() throws -> String {
        let driver = Live()
        if try plan(driver).isEmpty { return "Audio already configured." }
        return try locked {
            let changes = try plan(driver)
            guard !changes.isEmpty else { return "Audio already configured." }
            guard !hasBackup else {throw occupied}
            let backup = try PropertyListEncoder().encode(changes)
            try run(driver, changes, save:{
                try backup.write(to:file,options:.withoutOverwriting)
                try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
                guard try load() == backup else {throw missing}
            }, clear:{try remove(backup)})
            return "Audio configured. Check the bridge output and speaker volume."
        }
    }
    static func restore() throws -> String {
        guard hasBackup else { throw missing }
        return try locked {
            let bytes = try load()
            let saved = try PropertyListDecoder().decode([Change].self,from:bytes)
            let driver = Live()
            try run(driver,try restorePlan(driver,saved),save:{},clear:{})
            try remove(bytes)
            return "Previous audio settings restored."
        }
    }

    static func selfTest() throws {
        final class Model: Driver {
            var values: [Field: Value] = [.rate2:.rate(44100),.rate16:.rate(48000),
                .output:.uid("out"),.alerts:.uid("beep"),.input:.uid("in")]
            var fail: Field?
            var writes = [Field]()
            func target(_ f: Field) throws -> Value { f.isRate ? .rate(48000) : .uid(f == .input ? "16" : "speaker") }
            func read(_ f: Field) throws -> Value { guard let value = values[f] else {throw AudioSetup.failed}; return value }
            func check(_ c: Change) throws {}
            func write(_ f: Field,_ v: Value) throws {
                writes.append(f)
                if f == fail { throw AudioSetup.failed }
                values[f] = v
                if f == .output { values[.alerts] = v }
            }
        }
        let d = Model(), original = d.values, changes = try plan(d)
        let serialized = try PropertyListEncoder().encode(changes)
        guard try PropertyListDecoder().decode([Change].self,from:serialized) == changes,
              changes.map(\.field) == [.rate2,.output,.alerts,.input] else {throw failed}
        var saved = false
        try run(d,changes,save:{saved=true},clear:{saved=false})
        guard saved, try plan(d).isEmpty, d.writes == [.rate2,.output,.input] else { throw failed }
        d.values[.input] = .uid("changed")
        guard (try? restorePlan(d,changes)) == nil else { throw failed }
        d.values[.input] = try d.target(.input)
        try run(d,try restorePlan(d,changes),save:{},clear:{})
        guard d.values == original else {throw failed}
        d.fail = .input
        guard (try? run(d,changes,save:{saved=true},clear:{saved=false})) == nil,
              !saved, d.values == original else {throw failed}
        // Restore output while alerts were independently set by the user.
        let isolated = Model()
        let outputChange = changes.filter { $0.field == .output }
        try run(isolated,outputChange,save:{},clear:{})
        guard isolated.values[.alerts] == original[.alerts] else { throw failed }
        isolated.values[.alerts] = .uid("other")
        try run(isolated,try restorePlan(isolated,outputChange),save:{},clear:{})
        guard isolated.values[.alerts] == .uid("other"), isolated.values[.output] == original[.output] else {
            throw failed
        }
        // Backup failure leaves the device untouched. Reject corrupt duplicate entries.
        let untouched = Model()
        guard (try? run(untouched,changes,save:{throw AudioSetup.failed},clear:{})) == nil,
              untouched.writes.isEmpty, (try? restorePlan(untouched,changes + changes)) == nil else {
            throw failed
        }
        d.values.removeValue(forKey:.rate16)
        guard (try? plan(d)) == nil else {throw failed}
    }
}
