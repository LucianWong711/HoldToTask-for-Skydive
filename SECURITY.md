# 隐私与安全

**松开语音键会停止 HoldToTask 转发声音，Skydive 仍可能继续工作和使用额度。** 看到意外操作时，先使用 Skydive 的停止控件，再退出 Skydive 并核对结果。小房子键会请求退出，下降双音表示检测到进程结束。退出无法撤回已经执行的操作。参阅 [OpenAI 的 Skydive 使用说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)。

## 声音去了哪里

1. 小米遥控器桥接（Open Voice Bridge）接收遥控器的蓝牙音频，送入 BlackHole 2ch。**语音联调和登录待命期间，HoldToTask 持续读取该虚拟输入**，麦克风指示灯可能亮起。
2. [控制器](Sources/HoldToTask/Menu.swift)检查按住状态、桥接音频流、虚拟设备和 Skydive 的聆听状态。通过检查后，[音频转发器](Sources/RemoteCore/AudioRelay.swift)把声音送到 BlackHole 16ch。松手后关闭转发并清空待发缓冲。关闭联调还会停止读取虚拟输入。
3. Skydive 通过默认输入接收语音。HoldToTask 在内存中处理音频，不录制音频文件、不将语音转为文字，也没有自行上传音频、截图或遥测数据的网络客户端。**这些说明仅覆盖 HoldToTask**。ChatGPT 和 Skydive 有自己的联网、语音处理与电脑控制能力。请检查账号设置、授予的权限及适用的[隐私政策](https://openai.com/policies/privacy-policy/)。

**两路虚拟设备都可能被其他应用读取。** 其他应用直接选择 2ch 便可能收到桥接原始音频。跟随默认输入的会议、录音应用或网页也可能收到 16ch 上的指令。使用前关闭无关的麦克风会话，避免把系统输出设为任一虚拟设备。结束使用时按需恢复原来的默认输入。

## 权限和自动操作

macOS 的授权范围可能大于代码实际使用范围。只给自己核对过的应用副本授权。桥接器和 HoldToTask 是两个独立进程，分别在[系统设置的隐私与安全性](https://support.apple.com/zh-cn/guide/mac-help/mchl211c911f/mac)中管理。

| HoldToTask 权限 | 实际用途和限制 |
| --- | --- |
| 输入监控 | [事件监听器](Sources/RemoteCore/BridgeKeys.swift)会收到当前会话的按下和松开事件。匹配桥接发来的无修饰键 F13、F14、F15，并在按住语音键时过滤符合特征的 F5 连发。不会记录输入文本。按键标记和进程标识不能证明是谁在操作遥控器。 |
| 辅助功能 | 寻找并操作 [ChatGPT 侧栏的 Skydive 按钮](Sources/HoldToTask/Sidebar.swift)，必要时会先打开 ChatGPT。控制器可以操作已核验窗口顶栏的显示、隐藏侧边栏按钮。只尝试收回本次自动展开的侧栏。读取 [Skydive 控件及部分静态文字](Sources/RemoteCore/CaptionProbe.swift)，判断聆听、暂停、错误和提问状态。关闭朗读后，语音控制仍需检查这些状态。 |
| 麦克风 | 允许从 BlackHole 2ch 读取声音。此权限由 macOS 按应用授予，设备选择由程序执行。 |
| [录屏与系统录音](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)，可选 | 仅独立字幕识别需要录屏访问。没有录屏权限仍可使用基于辅助功能的提问朗读。 |

**启动操作。** 0.2.5 可能将 ChatGPT 调到前台，并把指针移到核验过的「打开 Skydive」按钮。控制器再次检查本轮按住状态、指针位置、前台窗口和辅助功能命中结果，通过后才发送系统鼠标点击。每次长按最多点击一次启动按钮，指针不会自动移回。检查失败会取消点击。窗口仍有可能在检查与点击之间变化，导致误触。请只保留一个 ChatGPT 主窗口，关闭弹窗，唤醒期间不要操作鼠标或触控板。

**后台与锁屏。** 程序不会自动终止后台 Skydive。锁屏会暂停监听和送音。已启用登录待命的用户解锁后可自动恢复待命，须重新按住才能送音。

**离屏朗读。** 控制器会查询屏幕上的窗口列表，按进程、层级和位置匹配目标。开启「识别独立字幕中的回答和提问…」后，在语音联调中、未按住语音键且转发已关闭时，遇到匹配提示才尝试[抓取单个 Skydive 透明窗口](Sources/HoldToTask/OverlayReader.swift)。该窗口可与主屏同大。抓取排除子窗口、光标和音频，无法隔离时不改抓桌面。图片交给本机 Vision 识别，图片和文字不写入文件。当前已读回复保留在内存中，供本轮重读使用。重读窗口最长 10 分钟，再次按住、退出会话或关闭朗读会清掉可重读的文字。用于避免旧字幕重复触发的临时指纹可以跨轮保留。

**外放范围。** 开启后会朗读普通回答和提问，可能包含私人信息。[本地过滤](Sources/RemoteCore/SpokenReply.swift)会跳过带有常见敏感标记的内容，例如密码、验证码和支付授权。识别和过滤可能出错。请避免在公共场所开启，处理重要操作时留在屏幕前。控制器不会根据字幕执行操作或批准请求。

[语音合成与提示音](Sources/HoldToTask/Speaker.swift)使用内建扬声器，附近的人也能听到。在菜单中关闭「朗读 Skydive 回答和提问」会同时关闭独立字幕识别。登录待命会请求开启基于辅助功能的朗读，独立字幕取决于单独设置。

**启动原生语音。** 继续按住语音键时，若刚打开的 Skydive 停留在明确识别的英文文字输入框，控制器会尝试一次「Speak to Skydive」。这一步可以开始消耗语音额度。松开只停止转发，按小房子才能请求退出。

**恢复语音。** 「唤醒时恢复套餐内语音」默认关闭。开启后，只在本次按住唤醒的短时间内，重复核对到[特定英文周或五小时余量提示](Sources/RemoteCore/WakePause.swift)时尝试按一次 Skydive 麦克风按钮。规则匹配 1% 至 50% 的剩余额度，这个范围是程序的识别条件。恢复语音会继续使用额度，实际用量请在账号中查看。程序不会代点通用 Continue、购买、系统授权或任务确认按钮。

## 哪些内容会留在电脑上

- **桥接日志。** [流状态检查](Sources/RemoteCore/StreamWitness.swift)从 `~/Library/Logs/XiaomiRemoteBridgeMac/runtime.log` 的文件末尾开始，只在内存里检查新增行的开始、停止和异常标记。该日志由桥接器维护，可能含有设备信息。HoldToTask 不复制或转发日志。
- **调试输出。** 显式使用 `--field-trace` 会向标准输出打印时间、权限、按键和转发状态、提醒类别等诊断信息，不打印语音或回复原文。终端历史、输出重定向、系统诊断及第三方应用可能另有记录。
- **设置与登录项。** 本机偏好保存恢复语音、独立字幕、免确认待命等开关。[登录脚本](scripts/login-standby.sh)可安装 `~/小米遥控器/启动遥控器.command` 和 `~/Library/LaunchAgents/local.holdtotask.standby.plist`。运行 `bash scripts/login-standby.sh disable` 可取消后续登录待命。已经运行的程序仍须分别退出。
- **按键备份。** [按键配置助手](scripts/configure-bridge.swift)默认只预览。`--apply` 需要改动时，把原按键映射、三个开关、原本缺失的键和目标配置备份到 `~/Library/Application Support/HoldToTask/bridge-0.4.0-rc003.plist`。备份可能包含个人快捷键。`--restore` 会核对当前配置，成功恢复后移除该备份。

如需立即停用，在菜单栏分别选择「退出 Skydive」与「关闭 HoldToTask」，再退出小米遥控器桥接。仅关闭 HoldToTask 仍可能留下正在运行的 Skydive 和仍在发快捷键的桥接器。后续可撤销不再需要的系统权限。

## 报告问题

- **怀疑存在安全漏洞**时，若本仓库的 Security → Advisories 页面有 **Report a vulnerability**，请按 [GitHub 私密报告说明](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately)提交。若没有该入口，可在公开 Issue 中只请求维护者提供私下联系渠道。请勿公开利用步骤、敏感数据或未修复漏洞的细节。
- **普通使用问题**可以在 Issue 中写明版本、所选功能、最少复现步骤、期望与实际表现。用计算器算式或颜色选择题复现即可。请先移除姓名、用户目录、设备标识、账号和会话信息。不要上传原始日志、设置备份、密钥、录音、完整屏幕截图或对话记录。
