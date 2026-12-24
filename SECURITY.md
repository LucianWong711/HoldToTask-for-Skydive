# Privacy and security

[Installation](docs/INSTALL.en.md) · [Usage and troubleshooting](docs/USAGE.en.md) · [Report a problem](#report-a-problem) · [简体中文](#zh-cn)

**Releasing Voice stops HoldToTask from forwarding audio. Skydive can keep working and using your allowance.** If Skydive takes an unexpected action, use its stop control first, then quit Skydive and check the result. Pressing Home requests a quit. Two falling notes mean HoldToTask detected that the process ended. Quitting cannot undo actions already taken. See [OpenAI’s guide to using Skydive on a Mac](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac).

## Installing 0.3.0

- **Community build for Apple silicon.** The installer and controller use local ad hoc signatures. These lack Apple Developer ID and notarization. If macOS blocks either app, [build from source](docs/INSTALL.en.md#source). Keep system protections enabled.
- **Downloads.** The DMG contains no third-party binaries. When you approve **Get missing tools**, the [installer](Installer/Dependencies.swift) can contact GitHub and its release asset hosts for Open Voice Bridge 0.4.0 and existential.audio for BlackHole 0.7.1. Those servers receive ordinary download requests, including your IP address. Setup checks fixed file sizes and SHA-256 hashes and verifies the bridge signature. It installs the bridge in `~/Applications` and opens one missing driver package at a time for your approval in macOS Installer.
- **Changes.** Quit Skydive before using **Install & configure**. Review the plan first. Setup can stop the controller and bridge, replace a verified 0.2.x controller in `~/Applications`, change Mac audio defaults and adjust bridge settings. Replacing an incompatible button map disables ten other buttons. Pairing, selecting RC003 Pro and granting permissions are up to you. Grant control and recording access only to the relevant installed apps. The installer itself does not need them.
- **Backups.** Keep `~/Library/Application Support/HoldToTask/` private. `Installer-0.3.0/` can contain the previous app and its upgrade receipt. `audio-v1.plist` can include audio device identifiers and `bridge-0.4.0-rc003-setup.plist` can include personal shortcuts. Use the [separate restore controls](docs/INSTALL.en.md#restore) for available backups. Restoring the app leaves audio and button settings in place.

## Where your audio goes

1. Open Voice Bridge (小米遥控器桥接) receives Bluetooth audio from the remote and sends it to BlackHole 2ch. **HoldToTask continuously reads this virtual input while native voice control or standby at login is active.** The microphone indicator may light up.
2. The [controller](Sources/HoldToTask/Menu.swift) checks that you’re holding Voice, the bridge is streaming, the virtual devices are configured and Skydive is listening. Once those checks pass, the [audio relay](Sources/RemoteCore/AudioRelay.swift) sends sound to BlackHole 16ch. Releasing Voice stops forwarding and clears the pending audio buffer. Disabling voice control also stops reading the virtual input.
3. Skydive receives audio through the Mac’s default input. The HoldToTask controller processes audio in memory. It does not record audio files or transcribe speech, and has no network client of its own to upload audio, screenshots or telemetry. **This describes the controller.** ChatGPT and Skydive have their own network access, voice processing and computer control capabilities. Review your account settings, permissions and the applicable [privacy policy](https://openai.com/policies/privacy-policy/).

**Other apps can read both virtual devices.** An app that selects 2ch directly may receive the raw bridge audio. Meeting apps, recorders and websites that follow the default input may receive your commands on 16ch. Close unrelated microphone sessions first. Keep system output off both virtual devices. Restore your previous default input when you’re done if needed.

## Permissions and automation

macOS may grant broader access than the code uses. Grant permissions only to copies of the apps you’ve verified. The bridge and HoldToTask run separately. Manage each in [System Settings → Privacy & Security](https://support.apple.com/guide/mac-help/mchl211c911f/mac).

| HoldToTask permission | What it does and where the limits are |
| --- | --- |
| Input Monitoring | The [event listener](Sources/RemoteCore/BridgeKeys.swift) receives key presses and releases in the current session. It matches unmodified F13, F14 and F15 from the bridge and filters matching F5 repeats while you hold Voice. It does not log typed text. Event flags and process IDs cannot establish who is using the remote. |
| Accessibility | The controller can open ChatGPT, locate the [Skydive button in its sidebar](Sources/HoldToTask/Sidebar.swift) and activate it. It can use the sidebar controls in the toolbar of a verified window and only tries to close a sidebar it opened during this attempt. It reads [Skydive controls and some static text](Sources/RemoteCore/CaptionProbe.swift) to detect listening, pauses, errors and questions. Voice control still needs those checks when read-aloud is off. |
| Microphone | HoldToTask reads audio from BlackHole 2ch. macOS grants the permission per app. HoldToTask selects the device. |
| [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac), optional | Only overlay recognition needs screen recording access. HoldToTask can still read questions available through Accessibility without it. |

**Opening Skydive.** HoldToTask may bring ChatGPT to the front and move the pointer to the verified **Open Skydive** button. Before sending a system mouse click, the controller rechecks the current hold, pointer position, frontmost window and the Accessibility element under the pointer. It cancels the click if any check fails. It clicks the launcher at most once per hold and leaves the pointer in place. A window can still change between the check and the click, causing an unintended click. Keep just one ChatGPT main window open, dismiss dialogs and leave the mouse and trackpad alone during wake-up.

**Background sessions and screen lock.** HoldToTask does not automatically terminate a background Skydive process. Locking the Mac suspends button monitoring and audio forwarding. If standby at login is enabled, standby can resume after you unlock the Mac. You must hold Voice again to forward audio.

**Reading overlay replies.** The controller checks the list of onscreen windows and matches by process, layer and position. With **识别独立字幕中的回答和提问…** (Recognize overlay replies) enabled during voice control, it tries to [capture a single transparent Skydive window](Sources/HoldToTask/OverlayReader.swift) only when it detects a matching prompt, Voice is released and forwarding is off. This window can be as large as the primary display. Capture excludes child windows, the pointer and audio. If the controller cannot isolate the window, it skips capture without falling back to the desktop.

Apple’s Vision framework recognizes text locally. HoldToTask does not write the image or text to a file. It keeps the spoken reply in memory for replay during the current turn for up to ten minutes. Holding Voice again, quitting the session or turning off read-aloud clears the replay text. Temporary fingerprints can persist across turns to prevent old captions from triggering another reading.

**What others can hear.** Read-aloud covers ordinary answers and questions, which may contain private information. The [local filter](Sources/RemoteCore/SpokenReply.swift) skips content with common markers for sensitive information such as passwords, verification codes and payment authorizations. Recognition and filtering can make mistakes. Avoid enabling read-aloud in public and stay at the screen for consequential actions. The controller never acts on captions or approves requests based on them.

[Speech and chimes](Sources/HoldToTask/Speaker.swift) use the built-in speakers. People nearby can hear them. Turning off **朗读 Skydive 回答和提问** (Read replies aloud) in the menu also disables overlay recognition. Standby at login requests Accessibility-based read-aloud. Overlay recognition has its own setting.

**Starting native voice.** If you keep holding Voice and a newly opened Skydive window shows the recognized English text composer, the controller tries **Speak to Skydive** once. This can start using your voice allowance. Releasing Voice only stops forwarding. Press Home to request a quit.

**Resuming voice.** The **唤醒时恢复套餐内语音** (Resume included voice on wake) option is off by default. If enabled, the controller may press the Skydive microphone button once shortly after the current hold wakes Skydive. It must first detect a [specific English weekly or five-hour allowance message](Sources/RemoteCore/WakePause.swift) repeatedly. The controller matches 1% through 50% remaining. This range is a recognition rule in HoldToTask. Resuming voice continues to use your allowance. Check your account for actual usage. HoldToTask does not click generic Continue buttons or approve purchases, system permissions or task confirmations.

## What stays on your Mac

- **Bridge logs.** The [stream status check](Sources/RemoteCore/StreamWitness.swift) starts at the end of `~/Library/Logs/XiaomiRemoteBridgeMac/runtime.log` and checks new lines in memory for start, stop and error markers. The bridge maintains this log, which may contain device information. HoldToTask does not copy or forward it.
- **Diagnostics.** Explicitly enabling `--field-trace` prints timestamps, permissions, button and forwarding states, notification categories and similar diagnostics to standard output. It omits speech and verbatim replies. Terminal history, redirected output, system diagnostics and third-party apps may keep separate records.
- **Preferences and login items.** Local preferences store settings for voice recovery, overlay recognition and standby without confirmation. The [login script](scripts/login-standby.sh) can install `~/小米遥控器/启动遥控器.command` and `~/Library/LaunchAgents/local.holdtotask.standby.plist`. Run `bash scripts/login-standby.sh disable` to disable standby at future logins. You’ll still need to quit each running app separately.
- **Button backups.** The [button configuration helper](scripts/configure-bridge.swift) previews changes by default. If `--apply` needs to make changes, it backs up the original button mapping, three switches, previously absent keys and the target configuration to `~/Library/Application Support/HoldToTask/bridge-0.4.0-rc003.plist`. This backup may include personal shortcuts. The `--restore` option checks the current configuration and removes the backup after a successful restore.

To stop everything immediately, choose **退出 Skydive** (Quit Skydive) and **关闭 HoldToTask** (Quit HoldToTask) in the menu bar, then quit Open Voice Bridge. Quitting HoldToTask alone can leave Skydive running and the bridge sending shortcuts. Revoke any unneeded macOS permissions afterward.

## Report a problem

- **Suspected vulnerability.** If **Report a vulnerability** is available under **Security → Advisories** in this repository, follow [GitHub’s private reporting instructions](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately). If the option is missing, use a public issue only to ask the maintainer for a private contact channel. Keep exploit steps, sensitive data and details of unpatched vulnerabilities private.
- **General issue.** Include the version, enabled features, minimal steps to reproduce, expected behavior and actual result. Use a Calculator example or a simple color choice. Remove names, home directory paths, device identifiers, account details and session information. Never upload raw logs, settings backups, secrets, recordings, full screenshots or conversation history.

<a name="zh-cn"></a>

# 隐私与安全

**松开语音键会停止 HoldToTask 转发声音，Skydive 仍可能继续工作和使用额度。** 看到意外操作时，先使用 Skydive 的停止控件，再退出 Skydive 并核对结果。小房子键会请求退出，下降双音表示检测到进程结束。退出无法撤回已经执行的操作。参阅 [OpenAI 的 Skydive 使用说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)。

## 安装 0.3.0

- **Apple 芯片社区构建版。** 安装器和控制器仅使用本地临时签名，没有 Apple Developer ID 签名，也未经 Apple 公证。如果 macOS 阻止打开，请保留系统安全设置，改用[源码构建方式](docs/INSTALL.zh-CN.md#source)。
- **下载。** DMG 中没有第三方二进制文件。确认「获取缺少的组件」后，[安装器](Installer/Dependencies.swift)可访问 GitHub 及其发行文件服务器下载 Open Voice Bridge 0.4.0，访问 existential.audio 下载 BlackHole 0.7.1。服务器会收到包括 IP 地址在内的常规下载请求。安装器会核对文件大小、SHA-256 和桥接器签名，将桥接器安装到 `~/Applications`。缺少的驱动会逐个交给 macOS 安装器，由你亲自确认。
- **配置变更。** 请先退出 Skydive，选择「安装并配置」并核对计划。安装器可以关闭控制器和桥接器，替换 `~/Applications` 中已核验的 0.2.x 控制器，调整 Mac 默认音频和桥接设置。替换不匹配的按键映射时会禁用其他十个键。蓝牙配对、选择 RC003 Pro 和系统授权由你完成。控制和录制权限请仅授予需要它们的已安装应用，安装器本身无需这些权限。
- **备份。** 请勿分享 `~/Library/Application Support/HoldToTask/`。其中 `Installer-0.3.0/` 可包含旧版应用和升级记录，`audio-v1.plist` 可包含音频设备标识，`bridge-0.4.0-rc003-setup.plist` 可包含个人快捷键。已有备份时，可[分别还原](docs/INSTALL.zh-CN.md#restore)。单独恢复应用会保留音频和按键设置。

## 声音去了哪里

1. 小米遥控器桥接（Open Voice Bridge）接收遥控器的蓝牙音频，送入 BlackHole 2ch。**语音联调和登录待命期间，HoldToTask 持续读取该虚拟输入**，麦克风指示灯可能亮起。
2. [控制器](Sources/HoldToTask/Menu.swift)检查按住状态、桥接音频流、虚拟设备和 Skydive 的聆听状态。通过检查后，[音频转发器](Sources/RemoteCore/AudioRelay.swift)把声音送到 BlackHole 16ch。松手后关闭转发并清空待发缓冲。关闭联调还会停止读取虚拟输入。
3. Skydive 通过默认输入接收语音。HoldToTask 在内存中处理音频，不录制音频文件、不将语音转为文字，也没有自行上传音频、截图或遥测数据的网络客户端。**这些说明仅覆盖 HoldToTask 控制器**。ChatGPT 和 Skydive 有自己的联网、语音处理与电脑控制能力。请检查账号设置、授予的权限及适用的[隐私政策](https://openai.com/policies/privacy-policy/)。

**两路虚拟设备都可能被其他应用读取。** 其他应用直接选择 2ch 便可能收到桥接原始音频。跟随默认输入的会议、录音应用或网页也可能收到 16ch 上的指令。使用前关闭无关的麦克风会话，避免把系统输出设为任一虚拟设备。结束使用时按需恢复原来的默认输入。

## 权限和自动操作

macOS 的授权范围可能大于代码实际使用范围。只给自己核对过的应用副本授权。桥接器和 HoldToTask 是两个独立进程，分别在[系统设置的隐私与安全性](https://support.apple.com/zh-cn/guide/mac-help/mchl211c911f/mac)中管理。

| HoldToTask 权限 | 实际用途和限制 |
| --- | --- |
| 输入监控 | [事件监听器](Sources/RemoteCore/BridgeKeys.swift)会收到当前会话的按下和松开事件。匹配桥接发来的无修饰键 F13、F14、F15，并在按住语音键时过滤符合特征的 F5 连发。不会记录输入文本。按键标记和进程标识不能证明是谁在操作遥控器。 |
| 辅助功能 | 寻找并操作 [ChatGPT 侧栏的 Skydive 按钮](Sources/HoldToTask/Sidebar.swift)，必要时会先打开 ChatGPT。控制器可以操作已核验窗口顶栏的显示、隐藏侧边栏按钮。只尝试收回本次自动展开的侧栏。读取 [Skydive 控件及部分静态文字](Sources/RemoteCore/CaptionProbe.swift)，判断聆听、暂停、错误和提问状态。关闭朗读后，语音控制仍需检查这些状态。 |
| 麦克风 | 允许从 BlackHole 2ch 读取声音。此权限由 macOS 按应用授予，设备选择由程序执行。 |
| [录屏与系统录音](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)，可选 | 仅独立字幕识别需要录屏访问。没有录屏权限仍可使用基于辅助功能的提问朗读。 |

**启动操作。** HoldToTask 可能将 ChatGPT 调到前台，并把指针移到核验过的「打开 Skydive」按钮。控制器再次检查本轮按住状态、指针位置、前台窗口和辅助功能命中结果，通过后才发送系统鼠标点击。每次长按最多点击一次启动按钮，指针不会自动移回。检查失败会取消点击。窗口仍有可能在检查与点击之间变化，导致误触。请只保留一个 ChatGPT 主窗口，关闭弹窗，唤醒期间不要操作鼠标或触控板。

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
