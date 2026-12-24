// Compiled with the library portion of scripts/configure-bridge.swift and AudioCheck.swift.
// External format checked against Open Voice Bridge 0.4.0, AppSettings.swift,
// RemoteButtons.swift and SettingsView.swift, in Sources/XiaomiRemoteBridgeMac.
// https://github.com/nijez/open-voice-bridge/tree/v0.4.0/Sources/XiaomiRemoteBridgeMac
import AppKit
import Carbon.HIToolbox
import CoreAudio
import Foundation

enum BridgeSetup {
    private static let output = "selectedAudioDeviceUID"
    private static let uid = "BlackHole2ch_UID"
    private static let managedKeys = keys + [output]
    private static let file = "bridge-0.4.0-rc003-setup.plist"
    private static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/HoldToTask")
    }
    private static func ensure(_ condition: Bool, _ message: String) throws {
        guard condition else { throw NSError(domain: "HoldToTask.BridgeSetup", code: 1,
            userInfo: [NSLocalizedDescriptionKey: message]) }
    }

    private static var audioAvailable: Bool {
        let name = uid as CFString
        let id = withExtendedLifetime(name) {
            HAL.translate(kAudioHardwarePropertyTranslateUIDToDevice, Unmanaged.passUnretained(name))
        }
        guard let id, id != 0, HAL.string(id, kAudioDevicePropertyDeviceUID) == uid,
              HAL.word(id, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeVirtual,
              HAL.word(id, kAudioDevicePropertyDeviceIsAlive) == 1,
              HAL.ids(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)?.isEmpty == false
        else { return false }
        return true
    }

    private static func filtered(_ prefs: Settings) throws -> Settings {
        try ensure(profile.allSatisfy { prefs[$0.key] as? String == $0.value },
                   "Select RC003 Pro in Open Voice Bridge first. 请先在桥接器中选择 RC003 Pro。")
        var result = try snapshot(prefs)
        if let value = prefs[output] {
            try ensure((value as? String).map { $0.utf8.count <= 4096 } == true,
                       "Unexpected bridge audio preference. 请手动核对桥接器语音输出。")
            result[output] = value
        }
        return result
    }

    private struct BindingRecord: Decodable {
        struct Chord: Decodable {
            let keyLabel: String
            let keyCode: UInt16
            let modifiers: UInt8
        }
        let type: String
        let chord: Chord?
        let action: String?
    }

    // The bridge decodes the entire table before using any of its shortcuts.
    private static func hasKeys(_ prefs: Settings) -> Bool {
        guard let bytes = prefs[mapping] as? Data, bytes.count <= 128 * 1024,
              let table = try? JSONDecoder().decode([String: BindingRecord].self, from: bytes) else { return false }
        let presets = Set(["disabled","escape","returnKey","arrowUp","arrowDown","arrowLeft","arrowRight",
                           "deleteBackward","showDesktop","contextMenu","appSwitcher","mouseRightClick",
                           "volumeUp","volumeDown","volumeMute","playPause"])
        for item in table.values {
            switch item.type {
            case "preset": guard let a = item.action, presets.contains(a) else { return false }
            case "hardwareFn": continue
            case "shortcut": guard item.chord != nil else { return false }
            default: return false
            }
        }
        for (button, code) in [("microphone", kVK_F13), ("home", kVK_F14), ("menu", kVK_F15)] {
            guard let binding = table[button], binding.type == "shortcut",
                  let chord = binding.chord, chord.keyCode == UInt16(code), chord.modifiers == 0 else { return false }
        }
        return true
    }

    private static func ready(_ values: Settings) -> Bool {
        (values[output] as? String) == uid && switches.allSatisfy { values[$0.key] as? Bool == $0.value }
            && hasKeys(values)
    }
    private static func target(_ values: Settings) throws -> Settings {
        var result = try desired()
        if hasKeys(values) { result[mapping] = values[mapping] }
        result[output] = uid
        return result
    }

    private static func read(stopped: Bool) throws -> Settings {
        if stopped {
            try ensure(!NSRunningApplication.runningApplications(withBundleIdentifier: domain).contains { !$0.isTerminated },
                       "Quit Open Voice Bridge first. 请先彻底退出桥接器。")
        }
        let fields = managedKeys + profile.keys.sorted()
        try ensure(!fields.contains { CFPreferencesAppValueIsForced($0 as CFString, domain as CFString) },
                   "Managed bridge preferences. 桥接设置受管理。")
        if stopped {
            try ensure(CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
                       "Could not sync bridge preferences. 无法同步桥接设置。")
        }
        let prefs = CFPreferencesCopyMultiple(fields as CFArray, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return try filtered(prefs as? Settings ?? [:])
    }

    static var profileReady: Bool {
        (try? checkBridge()) != nil && (try? read(stopped: false)) != nil
    }

    static var isReady: Bool {
        guard (try? checkBridge()) != nil, let values = try? read(stopped: false) else { return false }
        return ready(values) && audioAvailable
    }

    static var hasBackup: Bool {
        var st = stat()
        return lstat(directory.appendingPathComponent(file).path, &st) == 0
    }

    // Update only fields whose values changed, including on restore. Unrelated
    // preferences and later edits to unmodified bridge fields remain untouched.
    private struct Plan {
        let original: Settings
        let applied: Settings
        let changed: [String]
        init(_ before: Settings) throws {
            original = before
            let after = try target(before)
            applied = after
            changed = try managedKeys.filter { try !same($0, before, after) }
        }
        func bytes() throws -> Data {
            let document: Settings = ["schema": domain + "/0.4.0/rc003-pro/setup-1", "original": original,
                                      "fields": changed, "expected": applied]
            return try PropertyListSerialization.data(fromPropertyList: document, format: .binary, options: 0)
        }
        static func decode(_ data: Data) throws -> Plan {
            let error = "Invalid bridge backup. 桥接备份不匹配。"
            let doc = try PropertyListSerialization.propertyList(from: data, format: nil) as? Settings
            guard let doc, doc["schema"] as? String == domain + "/0.4.0/rc003-pro/setup-1",
                  let before = doc["original"] as? Settings, let after = doc["expected"] as? Settings else {
                throw NSError(domain: "HoldToTask.BridgeSetup", code: 2, userInfo: [NSLocalizedDescriptionKey:error])
            }
            try ensure(before.keys.allSatisfy(managedKeys.contains), error)
            let checked = try filtered(before.merging(profile) { _, value in value })
            let plan = try Plan(checked)
            try ensure(!plan.changed.isEmpty && doc["fields"] as? [String] == plan.changed &&
                       NSDictionary(dictionary: plan.applied).isEqual(to: after), error)
            return plan
        }
        func pending(_ current: Settings, restoring: Bool) throws -> [String] {
            if !restoring {
                try ensure(try managedKeys.allSatisfy { try same($0, current, original) },
                           "Bridge settings changed. 桥接设置刚刚发生变化，已停止。")
                return changed
            }
            return try changed.filter { field in
                if try same(field, current, original) { return false }
                try ensure(try same(field, current, applied),
                           "A setting was edited. Backup retained. 设置已被修改，已保留备份。")
                return true
            }
        }
        func commit(restoring: Bool) throws {
            let updates = try pending(read(stopped: true), restoring: restoring)
            let destination = restoring ? original : applied
            if !updates.isEmpty {
                let set = destination.filter { updates.contains($0.key) }
                let removed = updates.filter { destination[$0] == nil }
                CFPreferencesSetMultiple(set as CFDictionary, removed as CFArray, domain as CFString,
                                         kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            }
            let result = try read(stopped: true)
            let check = restoring ? changed : managedKeys
            try ensure(try check.allSatisfy { try same($0, result, destination) },
                       "Could not verify settings. Backup retained. 无法核验配置，已保留备份。")
        }
    }
    private static func same(_ field: String, _ left: Settings, _ right: Settings) throws -> Bool {
        if field == output { return (left[field] as? String) == (right[field] as? String) }
        return try matches(left.filter { $0.key == field }, right.filter { $0.key == field })
    }

    private static func withDirectory(create: Bool, _ body: (Int32) throws -> String) throws -> String {
        let error = "Check the private backup folder. 请检查备份目录和权限。"
        try ensure(getuid() != 0 && getuid() == geteuid(), "Run as your Mac account. 请使用本人账号，勿使用 sudo。")
        if create {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions:0o700])
        }
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        try ensure(fd >= 0, error)
        defer { close(fd) }
        var st = stat()
        try ensure(fstat(fd, &st) == 0 && st.st_uid == getuid() && st.st_mode & 0o077 == 0
                   && flock(fd, LOCK_EX | LOCK_NB) == 0, error)
        return try body(fd)
    }
    private static func backup(_ folder: Int32) throws -> Data {
        let message = "Check the private bridge backup. 请检查桥接备份。"
        let fd = openat(folder, file, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        try ensure(fd >= 0, message)
        defer { close(fd) }
        var meta = stat()
        try ensure(fstat(fd, &meta) == 0 && meta.st_mode & S_IFMT == S_IFREG && meta.st_uid == getuid()
                   && meta.st_mode & 0o077 == 0 && meta.st_nlink == 1 && meta.st_size > 0 && meta.st_size <= 512*1024, message)
        let bytes = try FileHandle(fileDescriptor:fd, closeOnDealloc:false).read(upToCount:Int(meta.st_size)+1)
        try ensure(bytes?.count == Int(meta.st_size), message)
        return bytes ?? Data()
    }
    static func apply() throws -> String {
        try checkBridge()
        try ensure(audioAvailable, "Install BlackHole 2ch first. 请先安装 BlackHole 2ch。")
        if ready(try read(stopped:false)) { return "Bridge already configured. 桥接器已配置。" }
        return try withDirectory(create:true) { folder in
            let plan = try Plan(read(stopped:true))
            if plan.changed.isEmpty { return "Bridge already configured. 桥接器已配置。" }
            var meta = stat()
            try ensure(fstatat(folder,backupName,&meta,AT_SYMLINK_NOFOLLOW) != 0 && errno == ENOENT,
                       "Previous mapping backup exists. 请先核对旧版按键备份。")
            let bytes = try plan.bytes()
            let fd = openat(folder,file,O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,0o600)
            try ensure(fd >= 0, "Backup exists or is not writable. 请先检查已有备份。")
            defer { close(fd) }
            try FileHandle(fileDescriptor:fd,closeOnDealloc:false).write(contentsOf:bytes)
            try ensure(fsync(fd) == 0, "Cannot save backup. 备份未写入。")
            try ensure(try backup(folder) == bytes, "Backup check failed. 无法核验备份。")
            try plan.commit(restoring:false)
            return "Bridge settings applied. 桥接配置已应用。"
        }
    }
    static func restore() throws -> String {
        try checkBridge()
        return try withDirectory(create:false) { folder in
            let bytes = try backup(folder)
            let plan = try Plan.decode(bytes)
            try plan.commit(restoring:true)
            try ensure(try backup(folder) == bytes, "Backup changed. 备份发生变化，已保留。")
            try ensure(unlinkat(folder,file,0) == 0, "Restored. Backup retained. 已还原，备份未移除。")
            return "Bridge settings restored. 桥接配置已还原。"
        }
    }

    // In-memory fixtures only. No live preferences, hardware or filesystem access.
    static func selfTest() throws {
        let message = "Bridge setup fixture failed"
        let wanted = try target([:])
        let other: Settings = ["unknown":true]
        let prefs = other.merging(profile) { _,new in new }
        let empty = try filtered(prefs)
        try ensure(empty.isEmpty && ready(wanted), message)
        let fresh = try Plan(empty)
        let decoded = try Plan.decode(fresh.bytes())
        try ensure(decoded.original.isEmpty && decoded.changed.count == 5, message)
        try ensure(try decoded.pending(wanted,restoring:true).count == 5, message)
        try ensure(try decoded.pending(empty,restoring:true).isEmpty, message)
        try ensure(try Plan(wanted).changed.isEmpty, message)
        var customized = wanted
        let json = try JSONSerialization.jsonObject(with: wanted[mapping] as! Data) as! Settings
        var table = json
        table["up"] = ["type":"preset","action":"arrowUp"]
        customized[mapping] = try JSONSerialization.data(withJSONObject:table)
        try ensure(ready(customized), message)
        customized[output] = "prior"
        let outputOnly = try Plan(customized)
        try ensure(outputOnly.changed == [output], message)
        let restore = try Plan.decode(outputOnly.bytes())
        try ensure(try restore.pending(wanted,restoring:true) == [output], message)
        let later = wanted.merging([output:"edited"]) { _,new in new }
        try ensure((try? restore.pending(later,restoring:true)) == nil, message)
        try ensure((try? restore.pending(later,restoring:false)) == nil, message)
        try ensure((try? filtered(prefs.merging([output:99]) { _,new in new })) == nil, message)
        try ensure((try? filtered(prefs.merging(["xiaomiRemoteVariant":"other"]) { _,new in new })) == nil, message)
        try ensure((try? Plan.decode(Data())) == nil, message)
        table["home"] = ["type":"preset","action":"showDesktop"]
        customized[mapping] = try JSONSerialization.data(withJSONObject:table)
        try ensure(!ready(customized), message)
        try ensure(try Plan(customized).changed.contains(mapping), message)
    }
}
