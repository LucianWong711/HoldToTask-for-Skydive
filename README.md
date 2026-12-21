# HoldToTask for Skydive

**OpenAI 刚发布了 [Skydive](https://openai.com/index/meet-skydive/)。我给它配了一只小米遥控器。**

[English](README.en.md) · [安装与配置](docs/INSTALL.zh-CN.md) · [使用与排错](docs/USAGE.zh-CN.md) · [实测记录](VERIFICATION.zh-CN.md)

你退到会议室最后一排看投影，发现这页的标题太小。Mac 在讲台上。你没往回走。

按住小米蓝牙遥控器 2 Pro（RC003）的语音键，等 Skydive 接通。

> 🧑 **你**　“把这页标题放大两号。颜色用蓝色还是绿色，先问我。”
>
> 💻 **Mac 读出提问**　“你想用蓝色还是绿色？”
>
> 🧑 **你**　“用蓝色。改完告诉我一声。”

松开手，Skydive 继续干活。当 HoldToTask 识别到“任务已完成”这样的回复，Mac 就会响起**两声上扬的提示音**。

站在最后一排，你一眼就能看出字号合不合适。想再调调？按住说“再大一点”。满意了，按小房子，听到**两声降调**，就知道 Skydive 已经退出了。

**HoldToTask for Skydive 把遥控器变成了 Mac 的对讲机。**

你说的话直接交给 Skydive 原生语音处理。开启朗读后，Mac 会读出能识别的简短中文提问。没听清，趁问题还在，按三横线再听一遍。

## 离开键盘，听得见进展

| 功能 | 使用体验 |
| --- | --- |
| 🎙️ 按住说话 | 唤醒 Skydive，直接下达语音指令 |
| ✋ 松开继续执行 | 停止送音，保留会话上下文 |
| 🔔 [任务完成音](assets/complete.wav) | 识别到明确的完成回复后，播放上行双音 |
| 🔊 提问原文朗读 | 在几步之外也能听见支持的提问 |
| ☰ 一键重读 | 没听清，按一下再听 |
| 🏠 [一键退出](assets/exit.wav) | 退出 Skydive，播放下行双音 |
| 🎙️ 侧栏收起也能唤醒 | 直接长按语音键。HoldToTask 会在识别到「显示侧边栏」时自动展开，打开 Skydive 后尽量收回侧栏 |
| 🔄 自动恢复 | 按键监听中断后自动重连。唤醒入口出现得慢时，保持按住即可自动重试 |
| ⚡ 登录自动待命 | 打开电脑，遥控器随时可用 |

无需额外的语音转文字服务，无需 API Key。

### ⭐ 喜欢这个项目？

如果它让你少往键盘前跑了一趟，欢迎给 [HoldToTask](https://github.com/LucianWong711/HoldToTask-for-Skydive) 点个 **Star**。

有开发问题或改进建议，欢迎随时写信到 **[lucianwongfm@gmail.com](mailto:lucianwongfm@gmail.com)**。

我也很想知道，你最想用遥控器让 Mac 做什么。

---

以上演示稿场景是用法示例。在实机上，我们用计算器验证了完成音，用“咖啡还是茶”验证了中文原文朗读和重读。画在独立字幕层上的回复需要先[启用独立字幕识别](docs/USAGE.zh-CN.md)。完成音表示检测到回复，实际效果请亲自核对。

> [!IMPORTANT]
> **松手停止送音，小房子退出 Skydive。** 松手或听到完成音后，会话仍可能消耗额度。重要操作请留在屏幕前。用完没听到退出音时，请在程序坞确认 Skydive 是否仍在运行。[OpenAI 使用与用量说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## 拿起遥控器试一遍

1. 按住语音键，等原生提示音结束并确认开始聆听，说“用计算器算七乘八，告诉我结果”。松手，留意 **56** 和上行双音。
2. 再按住说“只问我一句，你想喝咖啡还是茶？等我回答”。松手听提问，按三横线重读。
3. 想回答就按住继续说。用完按小房子，听下行退出音。

## 先确认能用

1. 有一台可用 Skydive 的 Mac。先在 [ChatGPT Mac 客户端](https://chatgpt.com/download/)里手动打开 Skydive，验证原生语音可用。按 [OpenAI 的要求](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)，Skydive 需要 macOS 26 或更高版本，账号和地区也要符合条件。
2. 遥控器型号是 **RC003**。本项目测试组合为 Apple Silicon、macOS 27.2.1、Swift 6.4.2、[Open Voice Bridge 0.4.0](https://github.com/nijez/open-voice-bridge/releases/tag/v0.4.0) 和 [BlackHole 0.7.1](https://github.com/ExistentialAudio/BlackHole) 的 2ch、16ch 两个驱动。其他型号和版本尚未系统验证。
3. 可使用 Mac 内建扬声器，愿意将系统默认输入设成 BlackHole 16ch。会议、录音等应用可能跟随这个默认输入，使用前记住原来的设备。
4. 本仓库提供 **Swift 源码**。需要在本机编译和授权，第三方应用及驱动从各自上游获取。没有经过公证的通用安装包。

## 安装路线

**第一次使用请从[完整安装教程](docs/INSTALL.zh-CN.md)开始。** 下列命令只完成源码下载和构建，适合已经装好 Apple 命令行工具的人。

```bash
git clone https://github.com/LucianWong711/HoldToTask-for-Skydive.git "$HOME/HoldToTask" &&
cd "$HOME/HoldToTask" &&
bash scripts/build-app.sh
```

编译产物在 `dist/HoldToTask.app`。按教程将它放进个人的“应用程序”文件夹，配置蓝牙、快捷键、音频和权限。先测试三个按键，再启用菜单栏里的“原生语音联调…”。只有手动测试通过后，才建议开启登录待命。

| 设置 | 对应目标 |
| --- | --- |
| 桥接器的语音键、小房子、三横线 | 无修饰键 F13、F14、F15。Mac 键盘没有这些键时可用[按键配置助手](docs/USAGE.zh-CN.md#bridge-helper) |
| 桥接器的音频输出 | BlackHole **2ch** |
| Mac 的默认输入 | BlackHole **16ch** |
| 两个 BlackHole 的采样率 | 同为 48,000 Hz |
| Mac 默认输出和系统提示音 | 内建扬声器，取消静音 |

```mermaid
flowchart LR
    R["RC003 麦克风"] --> B["小米遥控器桥接"]
    B --> A["BlackHole 2ch"]
    A --> H["HoldToTask"]
    H -->|"按住且核验通过"| V["BlackHole 16ch"]
    V --> S["Skydive 原生语音"]
    B -. "F13 / F14 / F15" .-> H
    H -->|"完成音、朗读和退出音"| M["Mac 内建扬声器"]
```

[工作原理](DESIGN.zh-CN.md) · [贡献指南](CONTRIBUTING.md)

## 使用边界

- HoldToTask 在本机转发音频，不做语音转文字，不粘贴指令，也不需要提供 API 密钥。语音由 Skydive 处理。系统麦克风指示灯在待命时可能常亮。
- 一次实测中，遥控器在约 60 秒时停止传输，即使还按着键。长指令建议每段少于 50 秒，松手后再按住续说。
- **朗读可选**。辅助功能优先。独立字幕识别需额外授权，只针对已核验的 Skydive 窗口，支持部分中文选择题和简短追问。未知内容可能只提示看屏幕，也可能漏掉。重要操作请留在屏幕前。
- **恢复语音可选**。只对启动时核实的特定英文套餐余量暂停提示尝试恢复一次。不自动批准购买、权限请求或任务确认。恢复语音会继续使用额度。
- **登录待命可选**。启用后每次登录自动启动桥接器和控制器。登录本身不会请求打开 Skydive。锁屏、睡眠或音频异常后，请检查菜单栏并按需重新启用。

[日常用法、登录启动、常见故障与卸载](docs/USAGE.zh-CN.md) · [实机检查表](FIELD-TEST.zh-CN.md) · [隐私与安全报告](SECURITY.md)

## 许可与致谢

HoldToTask 是独立项目，与小米、OpenAI、Open Voice Bridge 和 BlackHole 的维护者均无隶属关系。本项目采用 [MIT 许可证](LICENSE)。外部应用、驱动、服务和商标仍适用各自条款，详见[第三方说明](THIRD_PARTY_NOTICES.md)。
