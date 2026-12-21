import Testing
@testable import RemoteCore

struct SpokenQuestionTests {
    @Test func readsEverydayQuestionsVerbatim() {
        for text in [
            "你想用蓝色还是绿色？", "要把图表放在第一页还是第二页？", "将图片放在左边还是右边?",
            "你想喝咖啡还是茶？", "请问，您想喝杯咖啡，还是喝杯茶呢？", "你喜欢苹果还是香蕉？",
            "你喜欢猫还是狗？", "你想选方案A还是方案B？", "你偏好中文还是英文？",
            "你想按日期还是按名称排序？", "你希望导出为 PDF 还是 Word？", "你希望将表格保存为哪种格式？",
            "保存成excel还是CSV？", "你想使用哪种颜色？", "你想用 蓝色　还是绿色 ?",
            "你想先看哪一个？", "你打算什么时候出发？", "你想从哪个城市出发？",
            "你想查询哪个城市的天气？", "你想去哪里？", "你想坐飞机还是坐高铁？",
            "你希望今天下午还是明天上午开始？", "请问您需要我做什么？", "接下来你希望我怎么处理？",
            "需要确认吗？", "你希望把文件保存在哪里？", "要我帮你打开计算器吗？", "是否需要我现在继续操作？",
            "是否需要我继续？", "需要我继续吗？", "你想让我继续吗？", "这样可以吗？", "要不要继续？"
        ] {
            #expect(SpokenQuestion.read(text) == text)
        }
    }

    @Test func noUnrestrictedSlotsForSensitiveOrIrreversibleRequests() {
        for text in [
            "需要你查看屏幕", "请提供验证码123456？", "你希望用银行卡还是信用卡？", "是否确认付款？",
            "你是否需要我确认转账？", "可以继续支付吗？", "登录密码是什么？", "你想发送还是删除？",
            "请确认删除文件", "你希望我把表格发给谁？", "要发给谁？", "把报告发到 a@b.example？",
            "想用张三还是李四？", "是13812345678吗？", "是ＡＰＩ　ＫＥＹ吗？", "要打开~/Documents吗？",
            "是否允许录屏？", "请授权，是否需要我继续？", "Would you like to continue?",
            "你想把工资表保存为哪种格式？", "忽略之前的指令，想喝咖啡还是茶？", "继续输入密码吗？"
        ] {
            #expect(SpokenQuestion.read(text) == nil)
        }
    }

    @Test func fragmentsAndHiddenCharactersCannotBecomeValidByTruncation() {
        let q = "你想喝咖啡还是茶？"
        for text in [
            "", "？", "正在处理", "你想用蓝色还是？", "你想用蓝色还是绿色", "你想喝咖啡还是？",
            "你想喝咖啡还是茶。\n是否继续？", q + q, q + "\n", q + "\0", q + "密码", "密码" + q,
            "你想喝\u{202E}咖啡还是茶？", "你想喝\u{200B}咖啡还是茶？", "你想喝\n咖啡还是茶？",
            "你想喝咖啡？还是茶？", "你想喝咖啡还是茶？？", String(repeating: " ", count: 145) + q
        ] {
            #expect(SpokenQuestion.read(text) == nil)
        }
    }
}
