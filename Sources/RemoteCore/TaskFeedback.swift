import Foundation

/// Only a validated question may be routed to speech. A completion is a
/// local, ephemeral comparison token; the response itself never leaves here.
public enum CaptionMeaning: Equatable, Sendable {
    case question(String)
    case completed(Int)
    case progress
    case attention
    case uncertain
    // Verified absence of a caption. Failure to read one is .uncertain.
    case empty

    public static func response(_ text: String) -> CaptionMeaning {
        guard !text.isEmpty, text.utf8.count <= 192,
              !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { return .uncertain }
        let s = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
        if s.contains("?") || s.contains("？") || s.contains("请确认") || s.contains("请选择")
            || s.contains("请问") || s.contains("需要你") || s.contains("需要您") { return .attention }
        if s.hasPrefix("正在") || s.hasPrefix("我正在") || s.hasPrefix("我会") || s.hasPrefix("我先")
            || s.hasPrefix("让我") || s.hasSuffix("…") || s.hasSuffix("...") { return .progress }
        if s == "完成" || s == "完成。" { return .uncertain }
        if matches(receipt, s) || matches(saved, s) || matches(calculation, s) {
            let stable = s.lowercased().replacingOccurrences(of: "×", with: "x")
                .replacingOccurrences(of: "＝", with: "=")
                .replacingOccurrences(of: "✕", with: "x")
                .trimmingCharacters(in: CharacterSet(charactersIn: "。！!."))
            return .completed(stable.hashValue)
        }
        return .uncertain
    }

    private static func matches(_ pattern: NSRegularExpression?, _ s: String) -> Bool {
        pattern?.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    // Entire, affirmative receipts only. No "contains 完成" or idle timers.
    private static let receipt = try? NSRegularExpression(pattern:
        #"\A(?:(?:本次|这次)?(?:操作|任务|计算|处理|整理|修改|保存|导出|设置|工作)?(?:已完成|已经完成|完成了?|执行完毕|处理好了)|搞定了?|(?i:done|taskcompleted|taskcomplete|finished|successfullycompleted|alldone))[。！!.]?\z"#)
    // Complete, bounded reports. An intermediate action (e.g. opened an app)
    // or a sentence that continues into a question is deliberately excluded.
    private static let saved: NSRegularExpression? = {
        let object = #"(?:文件|文档|表格|报告|图片|清单|列表|结果)"#
        let action = #"(?:保存|导出|整理|排序|修改|更新|处理)"#
        let destination = #"(?:(?:到|至)(?:了)?(?:桌面|下载文件夹|文稿文件夹)|为(?i:PDF|Word|Excel|CSV|PNG|JPG|TXT)(?:格式)?)"#
        return try? NSRegularExpression(pattern:
            #"\A(?:(?:我)?已(?:经)?(?:为[你您])?(?:成功)?(?:将|把)?\#(object)\#(action)(?:好|完毕|完成|成功|\#(destination))|(?:\#(object))?已(?:经)?(?:成功)?\#(action)(?:好|完毕|完成|成功|\#(destination))?|(?:我)?已(?:经)?(?:为[你您])?完成(?:了)?(?:本次|这次)?(?:任务|操作|工作|计算|\#(object)\#(action))|(?:我)?已(?:经)?(?:为[你您])?(?:算好|算完|弄好|处理好|整理好))了?[。！!.]?\z"#)
    }()

    private static let calculation: NSRegularExpression? = {
        let number = #"[+−-]?(?:[0-9]{1,12}(?:\.[0-9]{1,8})?|[0-9]{1,3}(?:,[0-9]{3}){1,3})"#
        let operation = #"(?:\#(number)(?:[xX×✕*+−÷/-]|乘以?|加上?|减去?|除以)\#(number))"#
        return try? NSRegularExpression(pattern:
            #"\A(?:(?:我)?(?:已(?:经)?)?(?:用|使用|在)?计算器(?:里|中)?(?:算得|计算得出|已计算|算出|显示|计算完成|算好了|算完了)?[，,。:：]?)?(?:\#(operation)(?:=|＝|等于|的结果是|是)|(?:(?:计算|运算)(?:完成[，,。])?)?(?:结果|答案)(?:为|是|等于|[:：])|(?:已)?算出(?:了)?[:：]?)\#(number)[。！!.]?\z"#)
    }()
}

/// One release may yield one cue, bound to a particular process and press.
/// A question, interruption, timeout or new press disarms that receipt.
public struct TaskFeedback {
    private var source: Instance?
    private var press: Int?
    private var released: TimeInterval?
    private var candidate: Int?
    private var since: TimeInterval = 0
    private var lastVisible: Int?
    private var carried: Int?
    private var emptySince: TimeInterval?
    private var previousQuestion: Int?
    public init() {}

    public mutating func reset() { self = TaskFeedback() }

    public mutating func began(_ target: Instance, press: Int) {
        if source != target { reset() }
        source = target
        self.press = press
        released = nil
        emptySince = nil
        carried = lastVisible
        candidate = nil
    }

    public mutating func released(_ target: Instance, press: Int, at time: TimeInterval) {
        guard source == target, self.press == press, released == nil else { return }
        released = time
    }

    public mutating func invalidate() {
        press = nil
        released = nil
        candidate = nil
    }

    /// A displayed question can linger briefly while the next reply starts.
    /// A different question or an actual blocker must never be ignored.
    public func isTrailingQuestion(_ response: CaptionMeaning, target: Instance,
                                   press n: Int, at time: TimeInterval) -> Bool {
        guard source == target, press == n, let released, (0..<1.8).contains(time - released),
              case let .question(text) = response else { return false }
        return previousQuestion == text.hashValue
    }

    public mutating func observe(_ response: CaptionMeaning?, target: Instance, press n: Int,
                                 at time: TimeInterval) -> Bool {
        guard source == target else { return false }
        if let press, press != n { return false }
        guard case let .completed(token) = response else {
            candidate = nil
            switch response {
            case .question, .attention:
                if case let .question(text) = response {
                    previousQuestion = text.hashValue
                } else { previousQuestion = nil }
                invalidate()
                lastVisible = nil
                emptySince = nil
            case .empty, nil:
                if let start = emptySince, time >= start, time - start <= 2.5 {
                    if time - start >= 0.65 {
                        lastVisible = nil
                        carried = nil
                        previousQuestion = nil
                    }
                } else { emptySince = time }
            case .progress:
                previousQuestion = nil
                emptySince = nil
                lastVisible = nil
                carried = nil
            default: emptySince = nil
            }
            return false
        }
        emptySince = nil
        previousQuestion = nil
        lastVisible = token
        guard press == n, let released, time >= released, time - released < 600,
              token != carried else { return false }
        if candidate != token || time < since || time - since > 2.5 {
            candidate = token
            since = time
            return false
        }
        guard time - since >= 0.28 else { return false }
        invalidate()
        return true
    }
}

/// The subtitle bubble can animate for several frames. Count only consecutive
/// undecodable frames. A quiet layer is not a request for user intervention.
public struct CaptionTiming {
    private var unknownSince: TimeInterval?
    private var lastSample: TimeInterval?
    private var finished = false
    public init() {}

    public mutating func completed() { finished = true }

    public mutating func needsReminder(for value: CaptionMeaning, at now: TimeInterval) -> Bool {
        defer { lastSample = now }
        guard value == .uncertain else {
            unknownSince = nil
            if value == .attention { return true }
            return false
        }
        guard !finished else { return false }
        guard let start = unknownSince, let lastSample, now >= lastSample, now - lastSample <= 2.5 else {
            unknownSince = now
            return false
        }
        return now - start >= 3.2
    }
}
