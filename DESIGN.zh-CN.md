# HoldToTask 的工作原理

HoldToTask 是一个 macOS 菜单栏应用。它把「遥控器正在送音」「Skydive 正在聆听」「Skydive 已退出」分开判断。**松开语音键只停止转发，Skydive 仍可继续执行任务和消耗额度。** 需要结束会话时按主页键。

[安装和配置](docs/INSTALL.zh-CN.md) · [日常使用](docs/USAGE.zh-CN.md) · [实测结果](VERIFICATION.zh-CN.md) · [复测清单](FIELD-TEST.zh-CN.md)

## 两路音频各做什么

```text
RC003 麦克风 → Open Voice Bridge → BlackHole 2ch
                                       ↓
                             HoldToTask 核验并转发
                                       ↓
Skydive 原生语音识别           ← BlackHole 16ch
```

[音频转发模块](Sources/RemoteCore/AudioRelay.swift)要求两路采样率相同，实测均为 48 kHz。桥接独占 2ch 的写入，控制器只在满足条件时把本轮音频写到 16ch 的前两个声道。语音识别由 Skydive 完成。控制器不保存录音，不生成文字指令，也不用剪贴板。

启用联调或登录待命后，控制器会持续读取 2ch 虚拟输入。即使未向 16ch 转发，其他读取 2ch 的应用也可能直接听到遥控器。使用 16ch 作为系统默认输入会影响其他跟随系统设置的应用。试用时请关闭会议、录音和录屏软件。

## 一轮语音如何开始和结束

| 动作 | 控制器的处理 |
| --- | --- |
| 按住语音键 F13 | 停止上一段朗读，关闭转发，给本次按住分配序号。检查桥接语音流和新采样，再决定是否唤醒 Skydive。 |
| 已有会话 | 复用正在运行的实例，重新核验本轮按住、输入来源和聆听状态。 |
| 持续按住 | 条件满足时转发。沉默本身不触发退出。发现断流或无法确认聆听时关闭转发。 |
| 松开 | 关闭转发，丢弃迟到的状态结果。已发出的启动请求仍可能完成。 |
| 主页键 F14 | 停止转发和播报，取消待处理的唤醒或请求已核验的 Skydive 实例正常退出。 |
| 菜单键 F15 | 请求重读当前仍有效的提问，不会提交答案或批准操作。 |

[按键处理](Sources/RemoteCore/BridgeKeys.swift)筛选来自桥接程序、带预期标记且无修饰键的事件，忽略重复按下。按住语音键时还会拦截符合实测特征的原生 F5 连发。事件标记可减少误触，无法验证操作者身份。

[唤醒逻辑](Sources/RemoteCore/VoiceWake.swift)同时检查按住至少 250 毫秒、[桥接日志中新增的语音流状态](Sources/RemoteCore/StreamWitness.swift)、桥接写入进程和流开始后的有效采样。满足条件后，若 Skydive 尚未运行，控制器查找已验证的 [ChatGPT 侧栏入口](Sources/HoldToTask/Sidebar.swift)。单次按住等待收音最多约 12 秒，超时后仍需检查 Skydive 是否已打开。

## 如何判断 Skydive 正在聆听

[控制器](Sources/HoldToTask/Menu.swift)将按键序号与[目标进程](Sources/HoldToTask/Target.swift)的签名、位置、进程号和启动时间关联。它复核启动栏控件、阻断提示、当前音频流、内建扬声器及[输入路由](Sources/RemoteCore/AudioCheck.swift)。原生提示音可能先于实际收音。首次开口前请等提示音结束并确认已进入聆听。

有时 macOS 通过系统进程 `replayd` 采集默认输入。控制器会额外检查系统签名、其他输入客户端、16ch 路由和近期的原生麦克风状态。单看这个系统进程无法确定最终接收者。

**恢复套餐内语音默认关闭。** 启用后，[暂停识别](Sources/RemoteCore/WakePause.swift)仅在本次按住发起唤醒后的前 10 秒内生效。它要求仍在按住、同一实例、转发关闭，且英文控件和提示明确显示周额度或 5 小时额度剩余 1% 至 50%。条件稳定后，最多尝试一次原生麦克风操作。程序不会点击通用 Continue、Retry、购买或任务确认按钮。恢复后仍须重新核验聆听和输入。

## 离屏朗读能读到什么

开启朗读后，先从[辅助功能控件](Sources/RemoteCore/CaptionProbe.swift)判断是否需要回应。对符合[提问规则](Sources/RemoteCore/SpokenQuestion.swift)的简短中文问题，程序可以朗读原文。支持的场景包括颜色、饮品、导出格式、排序方式和部分时间地点追问。遇到无法核实的内容，程序可能只提醒查看屏幕或保持安静。

[独立字幕识别](Sources/HoldToTask/OverlayReader.swift)默认关闭。用户主动开启并授予录屏权限后，松手时可检查主屏上属于同一 Skydive 实例的唯一匹配透明窗口。窗口可能与屏幕同大。程序筛选该窗口的独立图层，排除子窗口、光标和音频，无法隔离时停止，不回退到桌面截图。[本机文字识别](Sources/RemoteCore/OverlayChoice.swift)要求字幕为一至三行，行距、位置和识别置信度符合条件。低置信度的候选需要不同缩放下的识别结果相符。图片和文字只在内存中处理。

提问稳定后才自动朗读，重读前须仍然有效。播报无法延长 Skydive 的确认时间。重要操作请在屏幕前核对。

## 任务完成音

[完成提示逻辑](Sources/RemoteCore/TaskFeedback.swift)只对实际送过音并松开的按键生效。收到同一 Skydive 进程的明确回复后，控制器要求至少两次稳定观察，且在本轮最多播一次[上行双音](assets/complete.wav)。未消失的旧结果不能为下一轮触发提示。接到提问、需要确认的提示或会话中断时取消本轮完成音。

可识别的回复包括“任务已完成”、部分保存或导出回执和完整算式。只看到单独数字、经过一段时间或没有光标活动都不能推断成功。控制器不会检查其他应用的结果，也无法保证 Skydive 的回复准确。

## 退出音与登录待命

[退出检测](Sources/RemoteCore/Control.swift)要求已观察的进程确认终止，并在运行列表中消失至少 0.30 秒后复查。通过检查且内建扬声器可用时播放一次[下降双音](assets/exit.wav)。隐藏窗口、停止任务或松手都不会触发退出音。异常终止也可能发声，任务结果仍需另外确认。

[登录启动脚本](scripts/login-standby.sh)可选。启用后，在当前用户登录时启动桥接和控制器，按[启动条件](Sources/RemoteCore/Startup.swift)检查权限和设备，不主动打开 Skydive。锁屏、休眠或失去按键监听会暂停控制。解锁后应查看菜单状态，必要时手动重新开启。
