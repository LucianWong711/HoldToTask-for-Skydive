# HoldToTask for Skydive

**把小米蓝牙遥控器 2 Pro（RC003）变成 Mac 上 Skydive 的按住说话键。**

长按语音键，等 Skydive 接通后说出指令。松开，电脑继续执行。再按住可以追问。按小房子退出 Skydive，听到两声降调就知道它已经退出了。

*Push to talk to Skydive on macOS with a Xiaomi RC003 remote. Release to stop sending audio, hold again to follow up, and press Home to quit Skydive.*

[安装与配置](docs/INSTALL.zh-CN.md) · [使用与排错](docs/USAGE.zh-CN.md) · [实测记录](VERIFICATION.zh-CN.md) · [工作原理](DESIGN.zh-CN.md) · [贡献指南](CONTRIBUTING.md)

> [!IMPORTANT]
> **松手只停止传送遥控器的声音。** Skydive 可能仍在聆听、执行任务并消耗用量。用完按遥控器主页键退出。没听到退出音时，请在程序坞核实，必要时右键 Skydive 选“退出”。[OpenAI 的 Skydive 使用与用量说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## 从一个算式开始

| 手上的动作 | 电脑上的变化 |
| --- | --- |
| 长按语音键，等原生提示音和聆听状态就绪，说“用计算器算四十加二” | Skydive 打开并接收原生语音，计算器显示 **42** |
| 松手，再按住约半秒，说“在刚才结果上加五” | 保留上下文，计算器显示 **47** |
| 松手，等 Skydive 提问，短按三横线 | 如果启用了朗读，重读仍然有效的简单问题。不会替你确认 |
| 按小房子 | 只请求 Skydive 退出。确认进程已结束后，播放[退出音](assets/exit.wav) |

以上算例在一台实机上完成过。也测试过蓝色与绿色的选择题朗读。程序不判断任务有没有做完，退出音也不会证明执行成功。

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
    H -->|"退出音、可选朗读"| M["Mac 内建扬声器"]
```

## 使用边界

- HoldToTask 在本机转发音频，不做语音转文字，不粘贴指令，也不需要提供 API 密钥。语音由 Skydive 处理。系统麦克风指示灯在待命时可能常亮。
- 一次实测中，遥控器在约 60 秒时停止传输，即使还按着键。长指令建议每段少于 50 秒，松手后再按住续说。
- **朗读可选**。辅助功能优先。独立字幕识别需额外授权，只针对已核验的 Skydive 窗口，支持少量中文选择题。未知内容可能只提示看屏幕，也可能漏掉。重要操作请留在屏幕前。
- **恢复语音可选**。只对启动时核实的特定英文套餐余量暂停提示尝试恢复一次。不自动批准购买、权限请求或任务确认。恢复语音会继续使用额度。
- **登录待命可选**。启用后每次登录自动启动桥接器和控制器。登录本身不会请求打开 Skydive。锁屏、睡眠或音频异常后，请检查菜单栏并按需重新启用。

[日常用法、登录启动、常见故障与卸载](docs/USAGE.zh-CN.md) · [实机检查表](FIELD-TEST.zh-CN.md) · [隐私与安全报告](SECURITY.md)

## 许可与致谢

HoldToTask 是独立项目，与小米、OpenAI、Open Voice Bridge 和 BlackHole 的维护者均无隶属关系。本项目采用 [MIT 许可证](LICENSE)。外部应用、驱动、服务和商标仍适用各自条款，详见[第三方说明](THIRD_PARTY_NOTICES.md)。
