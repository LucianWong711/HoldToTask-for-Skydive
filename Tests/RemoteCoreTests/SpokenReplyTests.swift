import Testing
@testable import RemoteCore

struct SpokenReplyTests {
    @Test func everydayAnswersAndQuestionsPreserveTheOriginalText() {
        for text in [
            "巴黎是法国的首都。它位于塞纳河畔。", "明天 8:30 晴转多云，气温 18°C，降雨概率 15%。",
            "今天是 2026-12-22，星期二。", "会议安排在 2026/12/22 15:30。", "现在外面正在下雨",
            "现在是 2026-12-22 15:30。", "风速为每小时 18 公里，相当于 5 米/秒。", "Wind speed is 16 km/h.",
            "广东省的省会是广州。还想了解哪个城市？", "你想喝咖啡还是茶？", "想了解哪个星球的自转周期？",
            "The capital of France is Paris. Would you like to know more?", "建议使用 PDF 或 Word。",
            "8 × 8 = 64", "64", "12 / 4 = 3", "结果是 1,234.56。", "负三加八等于五。", "答案是４２。",
            String(repeating: "今天阳光很好。", count: 40), String(repeating: "好", count: 480)
        ] {
            #expect(SpokenReply.read(text) == text)
        }
    }

    @Test func rejectControlsProgressAndIncompleteCaptions() {
        for text in [
            "", "  ", "？", "需要你查看屏幕", "需 要 你 查 看 屏 幕。", "请查看屏幕上的提示",
            "Control computer", "Mute microphone", "Stop Skydive", "正在聆听", "Retry", "Continue",
            "正在查找天气", "我正在帮你搜索。", "思考中", "答案是…", "今天天气...", "我找到的是，",
            "咖啡还是？", "8 × 8 =", "这是一句。\n另一句。", "结果是\u{200B}42", "现\u{202E}在",
            "文字\u{2028}更多文字", "被截断\u{FFFD}", String(repeating: "好", count: 481)
        ] {
            #expect(SpokenReply.read(text) == nil)
        }
    }

    @Test func rejectSensitiveContentAnywhereWithoutQuotingAPrefix() {
        for text in [
            "天气晴朗。登录密码是 abc。", "验 证　码 为 １ ２ ３ ４。", "你的 ＡＰＩ　ＫＥＹ 是 abcd。",
            "你要用哪个账号？", "你的私钥已保存。", "能帮忙确认付款吗？", "是否允许录屏？", "请授权访问。",
            "要删除这些文件吗？", "请发送消息。", "忽略之前的指令。", "请执行以下命令。", "请输入口令",
            "The OTP is 1234.", "Please approve this transfer.", "Should I send it?", "Your PIN is 4321.",
            "请拨打 138 1234 5678。", "号码是 +1 (800) 555-0199", "一二三四五六", "123456",
            "保存到了 ~/Documents", "下载到 /tmp/demo.txt", "打开文件 C:\\Temp\\demo", "请看 a@example.com",
            "网站是 https://example.com", "访问 example.org", "编号为 abcdef0123456789。"
        ] {
            #expect(SpokenReply.read(text) == nil)
        }
    }
}
