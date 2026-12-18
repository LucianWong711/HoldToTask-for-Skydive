# 第三方软件与来源说明

[MIT 许可证](LICENSE)仅适用于本项目提供的原创代码、文档和素材。HoldToTask 是独立的 macOS 应用。本项目与小米、OpenAI、Apple 和下列上游项目没有隶属关系。产品名和商标归相应权利人所有，在这里用于说明兼容性。

[Swift 包清单](Package.swift)只声明本项目内部目标。[构建脚本](scripts/build-app.sh)将控制器、应用信息文件和退出音装入本地应用。以下外部应用和驱动需从各自上游另行取得，仍适用各自的条款。版本号指本项目使用的适配版本。

## Open Voice Bridge 0.4.0

[Open Voice Bridge](https://github.com/nijez/open-voice-bridge) 提供小米遥控器桥接，负责连接 RC003、处理遥控器音频并发送快捷键。请从 [0.4.0 发布页](https://github.com/nijez/open-voice-bridge/releases/tag/v0.4.0)取得 macOS 应用。

- 上游版权归 Open Voice Bridge contributors（2026）。上游标明源码使用 **GPL-3.0-only**。参见 [COPYRIGHT](https://github.com/nijez/open-voice-bridge/blob/v0.4.0/COPYRIGHT)、[LICENSE](https://github.com/nijez/open-voice-bridge/blob/v0.4.0/LICENSE) 和[第三方声明](https://github.com/nijez/open-voice-bridge/blob/v0.4.0/THIRD_PARTY_NOTICES.md)。上游对 RC003 适配器所参考的 remote-bridge-hub 和其内含的 Sparkle 框架另有说明。
- 为与独立运行的桥接器配合，本项目依据[该版本的设置和按键格式](https://github.com/nijez/open-voice-bridge/tree/v0.4.0/Sources/XiaomiRemoteBridgeMac)提供[配置示例](scripts/bridge-map.swift)和[可选配置助手](scripts/configure-bridge.swift)。运行时识别桥接发出的按键、读取其日志新增的流状态，并通过虚拟音频设备收音。HoldToTask 的源码包不附带该桥接器或其蓝牙、音频解码实现。

## BlackHole 0.7.1

[BlackHole](https://github.com/ExistentialAudio/BlackHole) 由 Existential Audio Inc. 提供。请通过[上游下载页面](https://existential.audio/blackhole/)分别安装 2ch 和 16ch 驱动。HoldToTask 通过 macOS Core Audio 使用已安装的虚拟设备。

[该版本的许可文件](https://github.com/ExistentialAudio/BlackHole/blob/v0.7.1/LICENSE)将源代码列为 **GNU GPL v3.0**，并对官方编译的二进制、安装包及品牌资源另作权利声明。官方安装包和品牌资源未随本项目分发。

## 设备、平台与服务

- 小米蓝牙遥控器 2 Pro（RC003）须自行准备。项目不附带遥控器固件或厂商产品图。
- ChatGPT 与 Skydive 由 OpenAI 提供。请从 [OpenAI 下载 ChatGPT](https://chatgpt.com/download/)，查看 [Skydive 使用条件](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)、[使用条款](https://openai.com/policies/terms-of-use/)和[隐私政策](https://openai.com/policies/privacy-policy/)。账号、服务权限和用量按适用方案与协议执行。
- HoldToTask 使用 Apple 随 macOS 和开发工具提供的框架，包括 AppKit、Core Audio、ScreenCaptureKit、Vision 和 AVFoundation。系统语音由本机提供。[退出音](assets/exit.wav)由本项目的[波形生成脚本](scripts/make-exit.py)合成。仓库不分发系统语音包或厂商提示音录音。
