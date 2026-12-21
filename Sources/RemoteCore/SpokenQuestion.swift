import Foundation

/// A short, complete question from an already verified Skydive panel.
/// All slots use positive vocabulary. Never quote arbitrary names, numbers,
/// paths, message contents or user-provided instructions through the speaker.
public enum SpokenQuestion {
    public static func read(_ text: String) -> String? {
        guard text.utf8.count <= 144, text.hasSuffix("？") || text.hasSuffix("?") else { return nil }
        // Vision may insert spaces between Chinese characters or around PDF.
        // Compare a compact copy but return exactly what the caller supplied.
        let compact = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
        let range = NSRange(compact.startIndex..., in: compact)
        return question?.firstMatch(in: compact, range: range) == nil ? nil : text
    }

    private static let question: NSRegularExpression? = {
        let ask = #"[你您]?(?:更|最)?(?:想要?|希望|需要|喜欢|偏好|要|打算|计划)?(?:让我|我(?:帮[你您])?)?"#
        let choose = #"(?:使用|用|选择|选|换成|改成|设为|设置为|选用)?"#
        let format = #"(?i:PDF|Word|Excel|TXT|CSV|Markdown|PPT|PPTX|DOCX|XLSX|PNG|JPEG|JPG)(?:文件|格式|文档|表格)?"#
        let export = #"(?:把|将)?(?:这份|这个)?(?:文档|表格|文件|图片|结果|报告)?(?:保存|导出|转换)(?:成|为)?"#
        let sortKey = #"(?:按|按照)?(?:日期|时间|名称|名字|文件名|大小|价格|出发时间|到达时间|修改时间|创建时间)"#
        let when = #"(?:今天|明天|后天|周末|下周|周[一二三四五六日]|星期[一二三四五六日天])?(?:上午|下午|早上|晚上|中午|傍晚)"#
        let action = #"(?:现在|先)?(?:继续(?:操作|处理|查找|搜索|整理|编辑|计算|下一步)?|再试一次|开始|暂停|停止|确认(?:一下)?|返回上一步|查看结果|预览|调整格式|保留原格式|打开计算器)"#

        // Both sides must belong to the same category. Repeat a verb only
        // where it can naturally occur on either side of the conjunction.
        func pair(_ option: String) -> String {
            "(?:\(option))[,，]?还是(?:\(option))"
        }
        let choices = [
            choose + pair(#"(?:浅|深)?[红橙黄绿蓝紫黑白灰粉棕金银]色"#),
            #"(?:把|将)?(?:图表|图片|标题|文字|表格)?(?:放在|放到|移到)"#
                + pair(#"第[一二三四五六七八九十]页|左边|右边|上方|下方|左侧|右侧|中间"#),
            choose + pair(#"中文|英文|英语|简体中文|繁体中文|中英双语|日语|日文"#),
            choose + pair(#"横向|纵向|横版|竖版|左对齐|右对齐|居中|两端对齐"#),
            choose + pair(#"表格|清单|列表|文字|图片|图表|柱状图|折线图|饼图|详细版|简洁版|摘要|全文"#),
            "(?:\(export)|\(choose))" + pair(format),
            pair(sortKey) + #"(?:排序|排列|整理|分组)"#,
            choose + pair(#"升序|降序|从小到大|从大到小|从高到低|从低到高"#) + #"(?:排序|排列)?"#,
            pair(#"(?:喝(?:一?杯)?|来一?杯)?(?:咖啡|茶|绿茶|红茶|奶茶|牛奶|果汁|水|可乐|拿铁|美式)"#),
            pair(#"(?:吃)?(?:苹果|香蕉|橙子|米饭|面条|面包|披萨)"#),
            pair(#"猫|狗|小猫|小狗"#), pair(#"春天|夏天|秋天|冬天"#),
            pair(#"(?:坐|乘坐)?(?:高铁|飞机|火车|地铁|公交|出租车)|直飞|转机|中转|单程|往返"#),
            pair("(?:\(when)|今天|明天|后天|周末|下周|周[一二三四五六日])") + #"(?:出发|到达|返回|开始|结束|安排)?"#,
            choose + pair(#"第[一二三]个(?:方案|选项)?|方案[一二三AB]|选项[一二三AB]|[AB]"#)
        ]
        let questions = [
            ask + "(?:" + choices.joined(separator: "|") + ")",
            ask + choose + #"(?:哪种|哪一种|什么|哪个)(?:颜色|格式|文件格式|语言|字体|风格|样式|布局|方式|方案|选项|版本|交通方式)"#,
            ask + export + #"(?:哪种|什么)(?:文件)?格式"#,
            ask + #"(?:按|按照)(?:什么|哪个)(?:顺序|方式|字段|条件)?(?:排序|排列|整理|分组)"#,
            ask + #"(?:先)?(?:选择|选|看|用|打开|处理|查看)(?:哪个|哪一个|哪种|哪一种|哪份|哪一份)(?:文件|文档|表格|选项|方案|版本|应用|图片|结果)?"#,
            ask + #"(?:从)?(?:哪里|哪儿|哪个城市|哪座城市|哪个机场)(?:出发|开始|上车)"#,
            ask + #"(?:去|到|飞往|前往)(?:哪里|哪儿|哪个城市|哪座城市|哪个机场)"#,
            ask + #"(?:将|把)?(?:这份|这个)?(?:文件|文档|表格|图片|结果)?(?:保存|导出|放)(?:到|在)(?:哪里|哪儿|哪个文件夹)"#,
            ask + #"(?:查|查询|看|查看)(?:哪里|哪儿|哪个城市|哪座城市|今天|明天|哪天)的(?:天气|天气预报|航班|机票|酒店)"#,
            ask + #"(?:在)?(?:什么时候|几点|哪天|哪一天|几号|哪一周|星期几|周几)(?:出发|到达|返回|出门|开始|结束|开会|去|回来)"#,
            #"(?:出发|到达|返回|开始|结束)(?:时间|日期|地点|城市)是(?:哪天|哪一天|什么时候|几点|哪里|哪儿|哪个城市)"#,
            #"(?:接下来|下一步)?[你您]?(?:想要?|希望|需要|要)我(?:帮[你您])?(?:做什么|怎么做|怎么处理|如何处理|继续做什么)"#,
            #"(?:还)?(?:需要|要)我(?:帮[你您])?(?:做点什么|做些什么|帮忙吗)"#,
            #"[你您]?(?:是否|要不要|需不需要|可不可以)(?:需要|可以|希望|要)?(?:我(?:帮[你您])?)?"# + action,
            ask + #"(?:还|可以|能|还要|确认)?"# + action + "吗",
            #"(?:这样|这样做|这样安排|这个方案|这个格式|这个结果)(?:可以|合适|对)吗"#
        ]
        let body = questions.joined(separator: "|")
        return try? NSRegularExpression(pattern: #"\A(?:请问[,，]?)?(?:\#(body))呢?[?？]\z"#)
    }()
}
