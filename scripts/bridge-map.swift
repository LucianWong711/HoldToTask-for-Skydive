#!/usr/bin/env swift
// Run with `swift scripts/bridge-map.swift` on macOS. No input files, preferences,
// devices, event taps, or network. All serialization below takes place in memory.
// Wire format reference: Open Voice Bridge v0.4.0, AppSettings, RemoteButtons
// and ShortcutRecorderView in Sources/XiaomiRemoteBridgeMac.
import Foundation
import Carbon.HIToolbox

guard CommandLine.arguments.count == 1 else {
    FileHandle.standardError.write(Data("Usage: swift scripts/bridge-map.swift\n".utf8))
    exit(64)
}

// This fixture intentionally omits any machine-specific device IDs or audio routes.
let fixture = Data(#"""
{
  "selectedDeviceProfile": "xiaomi-rc003",
  "xiaomiRemoteVariant": "xiaomi-rc003-pro",
  "customMappingEnabled": true,
  "localFnMicEnabled": false,
  "doubleClickToggleEnabled": false,
  "launchAtLoginEnabled": false
}
"""#.utf8)

let disabled = ["power", "up", "down", "left", "right", "ok", "back", "tv",
                "volume_up", "volume_down"]
let shortcuts = [("microphone", "F13", kVK_F13), ("home", "F14", kVK_F14),
                 ("menu", "F15", kVK_F15)]

var bindings: [String: Any] = [:]
for name in disabled {
    bindings[name] = ["type": "preset", "action": "disabled"]
}
for (name, label, code) in shortcuts {
    // The Codable OptionSet for modifiers is a single unsigned integer.
    let chord: [String: Any] = ["keyLabel": label, "keyCode": code, "modifiers": 0]
    bindings[name] = ["type": "shortcut", "chord": chord] as [String: Any]
}

// Upstream stores JSON bytes inside a plist Data field. Round-trip that format
// before displaying a human-readable preview that cannot be imported as-is.
var sample = try JSONSerialization.jsonObject(with: fixture) as! [String: Any]
sample["buttonBindingsV2"] = try JSONSerialization.data(withJSONObject: bindings)
let plist = try PropertyListSerialization.data(fromPropertyList: sample, format: .binary, options: 0)
let checked = try PropertyListSerialization.propertyList(from: plist, format: nil) as! [String: Any]
let bytes = checked["buttonBindingsV2"] as! Data
let decoded = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
precondition(decoded.count == 13 && NSDictionary(dictionary: decoded).isEqual(to: bindings))

let preview: [String: Any] = [
    "reference": "https://github.com/nijez/open-voice-bridge/tree/v0.4.0/Sources/XiaomiRemoteBridgeMac",
    "bundleID": "com.kingwell.XiaomiRemoteBridgeMac",
    "preferences": checked.filter { $0.key != "buttonBindingsV2" },
    "buttonBindingsV2_decoded": decoded,
    "notes": [
        "离线示例。未读取或更改本机设置，不能直接导入。按键表展示的是 JSON 解码值，实际偏好字段为 Data。",
        "仅适用于 Open Voice Bridge 0.4.0 与 RC003。请在桥接界面逐项核对，启用自定义映射，关闭本机 Fn 收音、语音键双击切换和登录启动。",
        "录制不带修饰键的 F13 语音、F14 主页退出、F15 菜单重播。其余十键禁用。键盘缺少相应键时，可使用带 F13–F15 的扩展键盘。",
        "先用空白窗口检查映射、系统快捷键冲突及按键拦截。控制器未监听或权限失效时，按键可能触发系统行为。音频路由需另行核验。"
    ]
]
let output = try JSONSerialization.data(withJSONObject: preview,
                                        options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
print(String(decoding: output, as: UTF8.self))
