import AppKit
import ApplicationServices

/// A single observation, never persisted. Listening is an AX indication only.
/// The caller must verify the audio route and stream independently.
public struct CaptionSnapshot: Equatable, Sendable {
    public var listening: Bool
    public var blocked: Bool
    public var prompt: String?
    public var readable: Bool
    // A managed launcher has separate controls for voice and task status.
    public var nativeLauncher = false
    public var overlayID: CGWindowID?
    public var includedPause = false
    public var voiceStartAvailable = false
    public var receipt: CaptionMeaning?
    public private(set) var receiptWords: String?

    public func verifiedOverlayFrame(_ frame: CaptionFrame) -> CaptionFrame {
        guard nativeLauncher, listening, !blocked, overlayID != nil, overlayOnly else { return .uncertain }
        if let receipt, receipt != frame.meaning {
            // The AX receipt and the overlay may belong to different frames.
            if case .question = frame.meaning { return frame }
            return frame.meaning == .attention ? CaptionFrame(.attention) : .uncertain
        }
        return frame
    }

    mutating func setReceipt(_ frame: CaptionFrame) {
        receipt = frame.meaning
        receiptWords = frame.words
    }
    // With a verified overlay, cross-check any AX receipt against that layer.
    public var overlayOnly = false

    public func verifiedOverlayResponse(_ response: CaptionMeaning) -> CaptionMeaning {
        verifiedOverlayFrame(CaptionFrame(response)).meaning
    }

    public init(listening: Bool = false, blocked: Bool = false, prompt: String? = nil, readable: Bool = false) {
        self.listening = listening
        self.blocked = blocked
        self.prompt = prompt
        self.readable = readable
    }
}

public enum CaptionProbe {
    private static let bundleID = "com.openai.sky.dive"
    public static let reminder = "需要你查看屏幕"
    public static let voiceFailureReminder = "语音没有启动。请按小房子退出，再长按语音键重试。"
    public static let resumeReminder = "语音已暂停。请在电脑上确认是否继续。"

    /// Call off the input/audio threads. Never requests permission or performs an AX action.
    public static func read(pid: pid_t) -> CaptionSnapshot {
        guard pid > 0, let app = NSRunningApplication(processIdentifier: pid),
              app.bundleIdentifier == bundleID, !app.isTerminated, !app.isHidden,
              AXIsProcessTrusted() else { return CaptionSnapshot() }
        let reader = Reader(pid: pid)
        guard let panels = try? reader.panels(),
              let current = NSRunningApplication(processIdentifier: pid), current == app,
              current.bundleIdentifier == bundleID, !current.isTerminated, !current.isHidden,
              reader.onTime else { return CaptionSnapshot() }
        var result = evaluate(panels)
        if reader.hasSurfaces {
            guard result.nativeLauncher && !result.blocked && result.listening else { return blocked }
            if let overlay = reader.overlayID {
                result.overlayID = overlay
                result.overlayOnly = result.prompt == nil
            }
        }
        result.voiceStartAvailable = reader.initialMic(panels) != nil
        result.includedPause = reader.includedMic(panels) != nil
        return result
    }

    /// The empty native composer is different from an allowance pause, an
    /// unmute action or a task confirmation. Do not read the editor contents.
    static func permitsVoiceStart(_ panels: [Panel]) -> Bool {
        guard panels.count == 1, let panel = panels.first, panel.launcher, !panel.modal,
              panel.disabled.isEmpty, panel.buttons.count == 2,
              Set(panel.buttons) == ["Stop Skydive", "Speak to Skydive"],
              panel.labels == ["Control computer"] else { return false }
        return true
    }

    public static func initialMicrophone(pid: pid_t) -> AXUIElement? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == bundleID,
              !app.isTerminated, !app.isHidden, AXIsProcessTrusted() else { return nil }
        let reader = Reader(pid: pid)
        guard let panels = try? reader.panels(), reader.onTime, !app.isTerminated,
              !app.isHidden else { return nil }
        return reader.initialMic(panels)
    }

    /// Re-read the whole launcher immediately before a physical wake gesture
    /// can resume a verified included-usage pause. Never return Continue.
    public static func includedWakeMicrophone(pid: pid_t) -> AXUIElement? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == bundleID,
              !app.isTerminated, !app.isHidden, AXIsProcessTrusted() else { return nil }
        let reader = Reader(pid: pid)
        guard let panels = try? reader.panels(), reader.onTime else { return nil }
        return reader.includedMic(panels)
    }

    // SwiftUI can replace the microphone button while collapsing the launcher.
    // Retry one missing tree off the main thread, never a readable negative.
    // A failed retry returns no evidence, never the previous successful read.
    public static func readForHold(pid: pid_t) -> (snapshot: CaptionSnapshot, retried: Bool) {
        retryMissing(read: { read(pid: pid) }, pause: { Thread.sleep(forTimeInterval: 0.03) })
    }

    static func retryMissing(read: () -> CaptionSnapshot, pause: () -> Void)
        -> (snapshot: CaptionSnapshot, retried: Bool) {
        let first = read()
        guard !first.readable && !first.blocked && first.prompt == nil else { return (first, false) }
        pause()
        return (read(), true)
    }

    // Keep controls and text in the same panel. No joining a label from one
    // window with a button from another. Unknown surfaces are never spoken.
    struct Panel {
        var buttons: [String] = []
        var disabled: [String] = []
        var labels: [String] = []
        var modal = false
        var launcher = false
    }

    private static let active: Set<String> = [
        "listening", "stop listening", "正在聆听", "正在听取", "停止聆听", "停止听取"
    ]
    private static let voice: Set<String> = [
        "mute microphone", "end voice connection", "静音麦克风", "将麦克风静音", "结束语音连接"
    ]
    private static let idle: Set<String> = [
        "speak to skydive", "starting voice", "cancel voice connection", "microphone muted",
        "unmute microphone", "start voice", "start listening", "voice paused", "connecting",
        "not listening", "reconnecting", "paused", "muted", "stopping voice", "switch to voice",
        "与 skydive 交谈", "正在启动语音", "取消语音连接", "麦克风已静音", "取消麦克风静音",
        "开始语音", "开始聆听", "语音已暂停", "正在连接", "正在重新连接", "未在聆听", "已静音", "已暂停"
    ]
    private static let obstacles = [
        "microphone access is off", "allow microphone access", "allow screen recording",
        "allow accessibility", "finish signing in", "voice unavailable", "skydive is unavailable",
        "couldn't start voice", "couldn't connect", "out of usage", "usage limit", "usage paused",
        "connection lost", "disconnected", "retry", "continue without voice", "continue setup",
        "couldn't verify", "session ended", "usage has reached", "usage has run out",
        "麦克风访问", "麦克风权限", "屏幕录制", "允许辅助功能", "登录", "语音不可用", "无法启动语音",
        "连接失败", "已断开", "无法连接", "用量已", "用量上限", "用量不足", "额度不足", "重试"
    ]

    private static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased().replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "…", with: "...")
    }

    private static let compact = Set(["expand voice input", "展开语音输入"])
    private static let controls = active.union(voice).union(idle).union(compact).union(["stop and hide composer"])

    private static func contradictsListening(_ text: String) -> Bool {
        idle.contains(text) || (text.hasSuffix("...") && idle.contains(String(text.dropLast(3))))
    }

    private static var blocked: CaptionSnapshot {
        CaptionSnapshot(blocked: true, prompt: reminder, readable: true)
    }

    static func evaluate(_ panels: [Panel]) -> CaptionSnapshot {
        var result = CaptionSnapshot()
        for panel in panels {
            let enabled = Set(panel.buttons.map(key))
            let buttons = enabled.union(panel.disabled.map(key))
            let labels = Set(panel.labels.map(key))
            let all = buttons.union(labels)
            // A launch error has no action authority. Only announce fixed wording.
            if panels.count == 1, panel.launcher, !panel.modal,
               !enabled.isDisjoint(with: ["retry", "重试"]),
               !labels.isDisjoint(with: ["couldn't start voice", "无法启动语音"]) {
                return CaptionSnapshot(blocked: true, prompt: voiceFailureReminder, readable: true)
            }
            if panel.launcher && !panel.modal && !enabled.isDisjoint(with: ["continue", "继续", "繼續"])
                && !enabled.isDisjoint(with: ["speak to skydive", "与 skydive 交谈"])
                && !enabled.isDisjoint(with: ["stop skydive", "停止 skydive"]) {
                return CaptionSnapshot(blocked: true, prompt: resumeReminder, readable: true)
            }
            if panel.modal || all.contains(where: { line in obstacles.contains { line.contains($0) } }) {
                return blocked
            }
            if panel.launcher && !buttons.isDisjoint(with: ["continue","继续","繼續"]) {
                return blocked
            }
            if panel.launcher && all.contains(where: contradictsListening) {
                return CaptionSnapshot(readable: true)
            }
            guard !buttons.isDisjoint(with: controls) else { continue }
            // More than one apparent launcher is ambiguous, e.g. during a transition.
            guard !result.readable else { return blocked }
            let native = panel.launcher
                && !enabled.isDisjoint(with: ["stop skydive","停止 skydive"])
                && (!enabled.isDisjoint(with: ["mute microphone","静音麦克风","将麦克风静音"])
                    || !enabled.isDisjoint(with: compact))
            let live = native || !enabled.isDisjoint(with: active)
                || (!enabled.isDisjoint(with: voice) && !labels.isDisjoint(with: active))
            result = CaptionSnapshot(
                listening: live && !all.contains(where: contradictsListening)
                    && Set(panel.disabled.map(key)).isDisjoint(with: active.union(voice)),
                prompt: speech(for: panel.labels), readable: true
            )
            result.nativeLauncher = native && result.listening
            if panels.count == 1, result.nativeLauncher, result.prompt == nil, let word = onlyReceipt(panel.labels) {
                result.setReceipt(word)
            }
        }
        return result
    }

    // AX never combines a result with unrelated text, inputs or a second window.
    private static func onlyReceipt(_ labels: [String]) -> CaptionFrame? {
        let values = Set(labels).subtracting(["", "Control computer", "控制电脑", "控制计算机",
            "Listening", "正在聆听", "Usage"])
        guard values.count == 1, let text = values.first, text.utf8.count <= 192 else { return nil }
        let response = CaptionMeaning.response(text)
        guard case .completed = response else { return nil }
        return CaptionFrame(response, words: text)
    }

    static func speech(for labels: [String]) -> String? {
        let requests = Set(labels.filter { text in
            let line = key(text)
            return ["?", "？", "是否", "请确认", "请检查", "请点击", "请点按", "请允许", "请输入",
                    "需要你", "需要您", "确认后", "倒计时", "即将", "验证码", "付款", "支付", "下单",
                    "请选择", "请授权", "请核对", "请签", "请批准", "请提供", "请登录", "请决定",
                    "请返回", "请查看", "请先", "please ", "confirm ", "about to ", "review before",
                    "action required"].contains { line.contains($0) }
        })
        guard !requests.isEmpty else { return nil }
        guard requests.count == 1, let text = requests.first,
              let safe = SpokenQuestion.read(text) else { return reminder }
        return safe
    }
}

private extension CaptionProbe {
    /// A fresh per-read budget. The timeout belongs to this AX reference alone.
    /// A partial tree may omit a blocker, so never return a partial result.
    final class Reader {
        enum Failure: Error { case unavailable }
        let pid: pid_t
        let deadline = DispatchTime.now().uptimeNanoseconds + 180_000_000
        var onTime: Bool { DispatchTime.now().uptimeNanoseconds < deadline }
        var remainingNodes = 56
        var overlayID: CGWindowID?
        var hasSurfaces = false
        var micButtons: [AXUIElement] = []
        var usageNotice = false
        var onlyLauncher = true
        func initialMic(_ panels: [Panel]) -> AXUIElement? {
            guard onlyLauncher, !hasSurfaces, overlayID == nil, !usageNotice,
                  micButtons.count == 1, CaptionProbe.permitsVoiceStart(panels) else { return nil }
            return micButtons.first
        }

        func includedMic(_ panels: [Panel]) -> AXUIElement? {
            guard usageNotice, onlyLauncher, overlayID == nil, panels.count == 1, let panel = panels.first,
                  panel.launcher, !panel.modal, panel.disabled.isEmpty, micButtons.count == 1,
                  WakePause.permits(buttons: panel.buttons, labels: panel.labels) else { return nil }
            return micButtons.first
        }

        init(pid: pid_t) { self.pid = pid }

        func prepare(_ element: AXUIElement) throws {
            var owner: pid_t = 0
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline, AXUIElementGetPid(element, &owner) == .success, owner == pid,
                  AXUIElementSetMessagingTimeout(element, min(0.045, Float(deadline - now) / 1e9)) == .success
            else { throw Failure.unavailable }
        }

        func attributes(_ element: AXUIElement, _ names: [String]) throws -> [Any] {
            try prepare(element)
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &raw) == .success,
                  let values = raw as? [Any], values.count == names.count else { throw Failure.unavailable }
            return values
        }

        func elements(_ element: AXUIElement, _ name: String, limit: Int) throws -> [AXUIElement] {
            try prepare(element)
            // The SwiftUI launcher has childless hosting groups. A ranged
            // copy at index zero can fail for these even when the whole-array
            // property is valid. Read this one bounded, process-owned tree.
            var raw: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(element, name as CFString, &raw)
            if status == .noValue || (status == .attributeUnsupported && name == kAXChildrenAttribute) {
                return []
            }
            guard status == .success, let items = raw as? [AXUIElement], items.count <= limit
            else { throw Failure.unavailable }
            return items
        }

        func panels() throws -> [Panel] {
            let app = AXUIElementCreateApplication(pid)
            var panels: [Panel] = []
            var surfaces: [LauncherSurfaces.Panel] = []
            for window in try elements(app, kAXWindowsAttribute, limit: 8) {
                let info = try attributes(window, [kAXRoleAttribute, kAXSubroleAttribute, kAXMinimizedAttribute,
                                                   kAXModalAttribute, kAXTitleAttribute])
                guard info[0] as? String == kAXWindowRole, info[2] as? Bool != true else { continue }
                let title = info[4] as? String ?? ""
                let systemPanel = info[1] as? String == "AXSystemDialog"
                if info[3] as? Bool == true { return [Panel(modal: true)] }
                if systemPanel && title == "Skydive composer backdrop" { continue }
                let launcher = systemPanel && title == "Skydive Launcher"
                if !launcher { onlyLauncher = false }
                if systemPanel, title.isEmpty, info[3] as? Bool == false,
                   let surface = try decoration(window) {
                    surfaces.append(surface)
                    continue
                }
                if !launcher && (info[3] as? Bool == true || ["AXDialog", "AXSystemDialog"].contains(info[1] as? String ?? "")) {
                    return [Panel(modal: true)]
                }
                guard launcher || ["", "Skydive", "Control computer", "控制电脑", "控制计算机"].contains(info[4] as? String ?? "")
                else { continue }
                var panel = Panel()
                panel.launcher = launcher
                var candidates: [AXUIElement] = []
                try descend(window, depth: 0, panel: &panel, candidates: &candidates)
                // Defer fetching any static text until the panel has a known
                // launcher control. This excludes unnamed notes/settings panels.
                let names = (panel.buttons + panel.disabled).map(key)
                if !panel.modal && (launcher || !controls.isDisjoint(with: names)) {
                    for node in candidates {
                        let values = try attributes(node, [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute])
                        if values[2] as? String == "Usage", let message = values[0] as? String,
                           message.hasPrefix("Paused"), message.contains("%") { usageNotice = true }
                        for text in values.compactMap({ $0 as? String }) where !text.isEmpty {
                            // Never speak a truncated question, even if its prefix looks harmless.
                            panel.labels.append(text.utf8.count > 512 ? reminder : text)
                        }
                    }
                }
                panels.append(panel)
            }
            if !surfaces.isEmpty {
                hasSurfaces = true
                guard panels.count == 1, panels[0].launcher, !panels[0].modal,
                      let layers = ownedLayers(),
                      case let .accepted(id) = LauncherSurfaces.match(
                        surfaces, layers: layers, display: CGDisplayBounds(CGMainDisplayID()))
                else { return [Panel(modal: true)] }
                overlayID = id
            }
            return panels
        }

        // Only allow a blank surface or a noninteractive, childless pointer image.
        // Never inspect its pixels, text, or accessibility description.
        func decoration(_ window: AXUIElement) throws -> LauncherSurfaces.Panel? {
            let info = try attributes(window, [kAXPositionAttribute, kAXSizeAttribute])
            guard CFGetTypeID(info[0] as CFTypeRef) == AXValueGetTypeID(),
                  CFGetTypeID(info[1] as CFTypeRef) == AXValueGetTypeID() else { return nil }
            var p = CGPoint.zero, s = CGSize.zero
            guard AXValueGetValue(info[0] as! AXValue, .cgPoint, &p),
                  AXValueGetValue(info[1] as! AXValue, .cgSize, &s) else { return nil }
            let bounds = CGRect(origin: p, size: s)
            let items = try elements(window, kAXChildrenAttribute, limit: 28)
            if items.isEmpty { return .init(bounds: bounds, shape: .empty) }
            guard items.count == 1, let image = items.first,
                  try attributes(image, [kAXRoleAttribute])[0] as? String == kAXImageRole,
                  try elements(image, kAXChildrenAttribute, limit: 28).isEmpty else { return nil }
            var actions: CFArray?
            let status = AXUIElementCopyActionNames(image, &actions)
            guard status == .success, let names = actions as? [String],
                  names.allSatisfy({ $0 == kAXShowMenuAction }) else { return nil }
            return .init(bounds: bounds, shape: .image)
        }

        func ownedLayers() -> [LauncherSurfaces.Layer]? {
            guard let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
                as? [[String: Any]] else { return nil }
            var layers: [LauncherSurfaces.Layer] = []
            for row in list where row[kCGWindowOwnerPID as String] as? pid_t == pid {
                guard let level = row[kCGWindowLayer as String] as? Int else { return nil }
                guard [102, 105, 106].contains(level) else { continue }
                guard let id = row[kCGWindowNumber as String] as? CGWindowID,
                      let box = row[kCGWindowBounds as String] as? [String: CGFloat],
                      let x = box["X"], let y = box["Y"], let w = box["Width"], let h = box["Height"]
                else { return nil }
                layers.append(.init(id: id, level: level, bounds: CGRect(x: x, y: y, width: w, height: h)))
            }
            return layers
        }

        func descend(_ parent: AXUIElement, depth: Int, panel: inout Panel,
                     candidates: inout [AXUIElement]) throws {
            guard depth < 8 else { throw Failure.unavailable }
            for node in try elements(parent, kAXChildrenAttribute, limit: 28) {
                guard remainingNodes > 0 else { throw Failure.unavailable }
                remainingNodes -= 1
                let info = try attributes(node, [kAXRoleAttribute, kAXIdentifierAttribute, kAXHiddenAttribute])
                guard let role = info[0] as? String else { throw Failure.unavailable }
                let id = (info[1] as? String ?? "").lowercased()
                if info[2] as? Bool == true || ["launchertext", "launcherhistory", "launcherinput", "transcript",
                                                "utterance", "userinput"].contains(where: id.contains) { continue }
                switch role {
                case kAXGroupRole, kAXToolbarRole:
                    try descend(node, depth: depth + 1, panel: &panel, candidates: &candidates)
                case kAXSheetRole:
                    panel.modal = true
                case kAXButtonRole:
                    let values = try attributes(node, [kAXEnabledAttribute, kAXTitleAttribute, kAXDescriptionAttribute])
                    let names = values.dropFirst().compactMap { $0 as? String }.filter { $0.utf8.count <= 160 }
                    if values.first as? Bool == true {
                        panel.buttons += names
                        if names.contains("Speak to Skydive") { micButtons.append(node) }
                        if names.isEmpty { onlyLauncher = false }
                    }
                    else { panel.disabled += names }
                case kAXStaticTextRole:
                    candidates.append(node)
                default:
                    break // In particular, never read editor values, web areas, lists or menus.
                }
            }
        }
    }
}
