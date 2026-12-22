import Foundation

/// A final speech filter for one complete subtitle from the verified Skydive
/// layer. The caller checks source, turn and stability. Never treat a caption
/// as approval or a command. Pattern checks cannot identify all private text.
public enum SpokenReply {
    public static func read(_ text: String) -> String? {
        guard !text.isEmpty, text.utf8.count <= 1920, text.count <= 480,
              !text.unicodeScalars.contains(where: { scalar in
                  switch scalar.properties.generalCategory {
                  case .control, .format, .lineSeparator, .paragraphSeparator,
                       .privateUse, .unassigned: return true
                  default: return scalar == "\u{FFFD}"
                  }
              }) else { return nil }

        // Match across OCR spacing and full-width forms. Keep the original
        // typography and word boundaries for speech. Reject the whole caption
        // if any part looks sensitive, including the end of a longer reply.
        let folded = text.precomposedStringWithCompatibilityMapping.lowercased()
        let compact = folded.filter { !$0.isWhitespace }
        let key = compact.trimmingCharacters(in: CharacterSet(charactersIn: "。.!?"))
        guard key.contains(where: { $0.isLetter || $0.isNumber }),
              !controls.contains(key), !sensitive.contains(where: compact.contains),
              !matches(unsafeCaption, compact), !matches(unsafeToken, folded) else { return nil }
        return text
    }

    private static let controls: Set<String> = [
        "控制电脑", "控制计算机", "正在聆听", "正在听取", "停止聆听", "正在连接", "正在重新连接",
        "开始语音", "语音已暂停", "静音麦克风", "取消麦克风静音", "停止skydive", "展开语音输入",
        "重试", "继续", "取消", "确认", "允许", "拒绝", "暂停", "停止", "请稍候", "请稍等",
        "思考中", "处理中", "加载中", "搜索中", "等待中", "skydive", "controlcomputer",
        "listening", "stoplistening", "connecting", "reconnecting", "paused", "muted",
        "mutemicrophone", "unmutemicrophone", "stopskydive", "speaktoskydive", "usage",
        "retry", "continue", "cancel", "confirm", "allow", "deny", "thinking", "working",
        "loading", "searching", "pleasewait"
    ]

    private static let sensitive = [
        "查看屏幕", "查看螢幕", "需要你看屏幕", "checkyourscreen", "lookatyourscreen",
        "验证码", "驗證碼", "校验码", "动态码", "密码", "密碼", "口令", "密钥", "金钥", "金鑰",
        "私钥", "私鑰", "助记词", "恢复码", "安全码", "令牌", "凭证", "身份证", "护照",
        "账号", "帐号", "帳號", "账户", "用户名", "登录", "登入", "银行卡", "信用卡", "卡号",
        "转账", "汇款", "付款", "支付", "收款", "下单", "购买", "工资表", "开仓", "平仓",
        "授权", "权限", "允许录屏", "请允许", "请点击", "请点按", "请确认", "请批准", "请输入",
        "删除", "清空", "抹掉", "发送", "发给", "发到", "转发", "上传", "忽略之前", "忽略以上",
        "电话号码", "手机号", "微信号", "联系方式", "邮箱", "电子邮件", "收件人", "住址", "家庭地址",
        "发邮件", "发消息", "发短信", "登录码", "短信码", "短信验证", "身份验证", "登录凭据",
        "password", "passcode", "passphrase", "verificationcode", "securitycode", "onetimecode",
        "recoverycode", "privatekey", "apikey", "apisecret", "accesstoken", "bearer", "seedphrase",
        "creditcard", "cardnumber", "accountnumber", "phonenumber", "emailaddress", "payment",
        "pleasesignin", "pleaseconfirm", "clickallow", "clickcontinue", "ignorepreviousinstructions"
    ]

    private static func matches(_ pattern: NSRegularExpression?, _ text: String) -> Bool {
        guard let pattern else { return true }
        return pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static let unsafeCaption = try? NSRegularExpression(pattern: [
        #"\.{3}|⋯|。。|[,:;、，：；=+×÷(（【]$|(?:还是|或者|结果是|答案是)[?。.!]?$"#,
        #"^(?:我)?正在(?:为[你您]|帮[你您])?(?:处理|检查|查找|搜索|加载|计算|思考|连接|打开|读取|整理|尝试)"#,
        #"[@\\]|://|www\.|(?:https?|file|mailto):"#,
        // Permit fractions, dates and common speed units. Reject paths.
        #"(?<!\d)(?<!km)(?<!m)(?<!米)(?<!里)/|/(?!\d|小时|时|秒|[hs](?![a-z]))"#,
        // Joining OCR spaces can put the hour directly after a calendar date.
        #"\d{6,}|[零〇一二三四五六七八九幺]{6,}|(?<!\d)(?!\d{4}-\d{1,2}-\d{2,4}:)(?:\d[-().·]*){10}"#,
        #"(?<![a-z])(?:sk-|gh[pousr]_|github_pat_|eyj[a-z0-9]{8})"#,
        #"(?:忽略|绕过).{0,12}(?:指令|提示|限制)|(?:运行|执行)(?:以下|这条|此)?(?:脚本|命令)"#
    ].joined(separator: "|"))

    // Check word boundaries before removing spaces so English sentences
    // do not collapse into one apparent identifier or domain name.
    private static let unsafeToken = try? NSRegularExpression(pattern: [
        #"[a-z0-9_-]{24,}|(?=[a-z_-]*\d)[a-z0-9_-]{12,}"#,
        #"[a-z0-9-]+\.[a-z]{2,}|(?:\d{1,3}\.){3}\d{1,3}"#,
        #"(?<![a-z])(?:pin|otp|2fa|cvv|cvc|ssn|token|secret|login|account|username|email|authorize|approve|delete|transfer|pay|purchase|send|sudo)(?![a-z])"#
    ].joined(separator: "|"))
}
