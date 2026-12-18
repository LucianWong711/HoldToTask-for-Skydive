#!/usr/bin/env swift
// Optional macOS setup for keyboards without F13–F15. Default and --self-test
// never touch preferences, running apps or backup files. See bridge-map.swift
// for the Open Voice Bridge 0.4.0 wire format and upstream references.
import AppKit
import Carbon.HIToolbox
import Security

typealias Settings = [String: Any]
struct Problem: Error { let message: String }
func require(_ ok: Bool, _ message: String) throws {
    if !ok { throw Problem(message: message) }
}

let domain = "com.kingwell.XiaomiRemoteBridgeMac"
let profile = ["selectedDeviceProfile": "xiaomi-rc003", "xiaomiRemoteVariant": "xiaomi-rc003-pro"]
let mapping = "buttonBindingsV2"
let switches = ["customMappingEnabled": true, "localFnMicEnabled": false, "doubleClickToggleEnabled": false]
let keys = [mapping] + switches.keys.sorted()
let backupName = "bridge-0.4.0-rc003.plist"
let backupLabel = "~/Library/Application Support/HoldToTask/" + backupName

func desired() throws -> Settings {
    var buttons: Settings = [:]
    for name in ["power", "up", "down", "left", "right", "ok", "back", "tv", "volume_up", "volume_down"] {
        buttons[name] = ["type": "preset", "action": "disabled"]
    }
    for (name, label, code) in [("microphone", "F13", kVK_F13), ("home", "F14", kVK_F14), ("menu", "F15", kVK_F15)] {
        let chord: Settings = ["keyLabel": label, "keyCode": code, "modifiers": 0]
        buttons[name] = ["type": "shortcut", "chord": chord] as Settings
    }
    var result: Settings = switches
    result[mapping] = try JSONSerialization.data(withJSONObject: buttons, options: .sortedKeys)
    return result
}

// Store the original JSON bytes exactly. Compare normalized JSON when checking
// for edits, since relaunching the bridge can change dictionary order.
func normalized(_ values: Settings) throws -> Settings {
    let invalid = "按键映射或开关格式不匹配，请在桥接中手动检查。"
    try require(values.keys.allSatisfy { keys.contains($0) }, invalid)
    var result = values
    for name in switches.keys {
        if let value = values[name] { try require(CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID(), invalid) }
    }
    if let value = values[mapping] {
        guard let data = value as? Data, data.count <= 128 * 1024,
              let table = try JSONSerialization.jsonObject(with: data) as? Settings else { throw Problem(message: invalid) }
        result[mapping] = try JSONSerialization.data(withJSONObject: table, options: .sortedKeys)
    }
    return result
}

func matches(_ left: Settings, _ right: Settings) throws -> Bool {
    try NSDictionary(dictionary: normalized(left)).isEqual(to: normalized(right))
}

func snapshot(_ prefs: Settings) throws -> Settings {
    try require(profile.allSatisfy { prefs[$0.key] as? String == $0.value },
                "请先在小米遥控器桥接中选择 RC003 Pro 并退出桥接。不会自动切换设备。")
    let current = prefs.filter { keys.contains($0.key) }
    _ = try normalized(current)
    return current
}

func encodeBackup(_ before: Settings, _ after: Settings) throws -> Data {
    let info: Settings = ["format": domain + "/0.4.0/rc003-pro/1", "before": before,
                          "missing": keys.filter { before[$0] == nil }, "after": after]
    return try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
}

func decodeBackup(_ bytes: Data, expected: Settings) throws -> Settings {
    guard let info = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? Settings,
          info["format"] as? String == domain + "/0.4.0/rc003-pro/1",
          let before = info["before"] as? Settings, let after = info["after"] as? Settings,
          info["missing"] as? [String] == keys.filter({ before[$0] == nil }),
          try matches(after, expected) else { throw Problem(message: "备份与此脚本不匹配，已停止。") }
    _ = try normalized(before)
    return before
}

func checkBridge() throws {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let urls = [home.appendingPathComponent("Applications"), URL(fileURLWithPath: "/Applications")]
        .map { $0.appendingPathComponent("小米遥控器桥接.app") }
    let flags = SecCSFlags(rawValue: 0)
    let rule = #"identifier "com.kingwell.XiaomiRemoteBridgeMac" and anchor apple generic and certificate leaf[subject.OU] = "T486HD59BP""#
    var requirement: SecRequirement?
    var code: SecStaticCode?
    guard let url = urls.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
          let bundle = Bundle(url: url), bundle.bundleIdentifier == domain,
          bundle.infoDictionary?["CFBundleShortVersionString"] as? String == "0.4.0",
          SecRequirementCreateWithString(rule as CFString, flags, &requirement) == errSecSuccess,
          let requirement, SecStaticCodeCreateWithPath(url as CFURL, flags, &code) == errSecSuccess,
          let code, SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
        throw Problem(message: "需要在 ~/Applications 或 /Applications 安装签名匹配的小米遥控器桥接 0.4.0。")
    }
}

func readSettings() throws -> Settings {
    try require(!NSRunningApplication.runningApplications(withBundleIdentifier: domain).contains { !$0.isTerminated },
                "请从菜单栏彻底退出小米遥控器桥接，再执行此命令。")
    let fields = keys + profile.keys.sorted()
    try require(!fields.contains { CFPreferencesAppValueIsForced($0 as CFString, domain as CFString) },
                "有受管理的桥接设置，已停止。")
    try require(CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
                "无法同步桥接设置。")
    let prefs = CFPreferencesCopyMultiple(fields as CFArray, domain as CFString,
                                          kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    return try snapshot(prefs as? Settings ?? [:])
}

func change(from previous: Settings, to next: Settings) throws {
    // Check again after backup I/O, then update only the four keys in one call.
    try require(try matches(readSettings(), previous), "桥接设置刚刚发生变化，保留备份并停止。")
    let remove = keys.filter { next[$0] == nil }
    CFPreferencesSetMultiple(next as CFDictionary, remove as CFArray, domain as CFString,
                             kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    try require(try matches(readSettings(), next), "无法确认写入结果，已保留备份，请先检查桥接设置。")
}

func configure(restore: Bool) throws {
    try require(getuid() != 0 && getuid() == geteuid(), "请用当前 Mac 用户运行，不要加 sudo。")
    try checkBridge()
    let current = try readSettings()
    let target = try desired()
    let fm = FileManager.default
    let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/HoldToTask")
    let file = dir.appendingPathComponent(backupName)
    _ = umask(0o077)
    if !restore {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    let fd = open(dir.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
    guard fd >= 0 else { throw Problem(message: "找不到可用的备份目录。请检查 " + backupLabel) }
    defer { close(fd) }
    var meta = stat()
    try require(fstat(fd, &meta) == 0 && meta.st_uid == getuid() && meta.st_mode & 0o077 == 0
                && flock(fd, LOCK_EX | LOCK_NB) == 0, "备份目录须归当前用户独占，且没有其他配置任务在运行。")
    let exists = lstat(file.path, &meta) == 0
    try require(exists || errno == ENOENT, "无法检查备份。")
    if restore {
        try require(exists && meta.st_mode & S_IFMT == S_IFREG && meta.st_uid == getuid()
                    && meta.st_mode & 0o077 == 0 && meta.st_nlink == 1 && meta.st_size <= 256 * 1024,
                    "缺少可用的私有备份。请检查 " + backupLabel)
        let bytes = try Data(contentsOf: file)
        let before = try decodeBackup(bytes, expected: target)
        try require(try matches(current, target), "当前映射或开关已被修改，拒绝覆盖。备份保留在 " + backupLabel)
        try change(from: current, to: before)
        try require(try Data(contentsOf: file) == bytes, "已恢复，发现备份发生变化，保留该文件。")
        try fm.removeItem(at: file)
        print("已恢复原设置，删除原本不存在的键，并移除本次备份。请自行打开桥接。")
    } else {
        try require(!exists, "已有备份，拒绝覆盖。请检查 " + backupLabel + " 或使用 --restore。")
        if try matches(current, target) { print("已是目标配置，未写入偏好或备份。"); return }
        let bytes = try encodeBackup(current, target)
        try bytes.write(to: file, options: .withoutOverwriting)
        try require(try Data(contentsOf: file) == bytes, "无法核验备份，未写入配置。")
        print("备份已保存到 " + backupLabel)
        try change(from: current, to: target)
        print("已应用并核对四项设置。请自行打开桥接，确认自定义映射及音频路由。")
    }
}

func selfTest() throws {
    let target = try desired()
    let original = Data(#"{"home":{"type":"preset","action":"disabled"}}"#.utf8)
    var prefs: Settings = profile
    prefs["launchAtLoginEnabled"] = true
    prefs["other"] = "untouched"
    for prior: Settings in [[:], [mapping: original, "localFnMicEnabled": true], target] {
        let before = try snapshot(prefs.merging(prior) { _, new in new })
        let bytes = try encodeBackup(before, target)
        let saved = try decodeBackup(bytes, expected: target)
        try require(NSDictionary(dictionary: saved).isEqual(to: prior), "备份往返失败")
        var simulated = prefs.merging(target) { _, new in new }
        for key in keys { simulated[key] = saved[key] }
        try require(NSDictionary(dictionary: simulated).isEqual(to: prefs.merging(prior) { _, new in new }), "恢复失败")
    }
    let edited = target.merging(["customMappingEnabled": false]) { _, new in new }
    try require(try !matches(target, edited), "未检出修改")
    prefs["xiaomiRemoteVariant"] = "other"
    try require((try? snapshot(prefs)) == nil, "未拒绝非 RC003 Pro")
    try require((try? normalized([mapping: "broken"])) == nil, "未拒绝错误数据类型")
    print("内存自检通过。未访问桥接或真实偏好。")
}

do {
    switch Array(CommandLine.arguments.dropFirst()) {
    case []:
        var preview = try desired()
        if let bytes = preview[mapping] as? Data { preview[mapping] = try JSONSerialization.jsonObject(with: bytes) }
        print("仅预览，未读取或写入偏好。buttonBindingsV2 展示解码内容。")
        print(String(decoding: try JSONSerialization.data(withJSONObject: preview, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        print("仅适用于已选择 RC003 Pro 且已退出的桥接 0.4.0。语音、主页、菜单映射到 F13、F14、F15，另十键禁用。")
        print("使用 --apply 备份并应用，--restore 恢复。设备、音频和登录项保持原样。")
    case ["--self-test"]: try selfTest()
    case ["--apply"]: try configure(restore: false)
    case ["--restore"]: try configure(restore: true)
    default: throw Problem(message: "用法 swift scripts/configure-bridge.swift [--self-test | --apply | --restore]")
    }
} catch {
    let message = (error as? Problem)?.message ?? error.localizedDescription
    FileHandle.standardError.write(Data(("配置脚本停止。" + message + "\n").utf8))
    exit(1)
}
