# HoldToTask for Skydive

**OpenAI 刚发布了 [Skydive](https://openai.com/index/meet-skydive/)。我给它配了一只小米遥控器。**

[English](README.md) · **[下载 0.3.0 安装包（Apple 芯片 Mac）](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/download/v0.3.0/HoldToTask-0.3.0-arm64.dmg)** · [安装与配置](docs/INSTALL.zh-CN.md) · [使用与排错](docs/USAGE.zh-CN.md) · [实测记录](VERIFICATION.zh-CN.md)

0.3.0 可以直接安装控制器并配置遥控器按键和音频，无需编译或打开终端。确认前可以先查看改动清单。

> [!NOTE]
> 这是社区构建版，仅使用本地临时签名，没有 Apple Developer ID 签名，也未经 Apple 公证。如果 macOS 阻止打开，请保留系统安全设置，改用[源码构建方式](docs/INSTALL.zh-CN.md#source)。

**按住说，松手听。** Mac 能把 Skydive 的回答读给你听。每轮自动读一遍，没听清按三横线，想插话就再按住语音键。[开启回复朗读](docs/USAGE.zh-CN.md#read-aloud)

你站在会议室最后一排，投影上那张表的字小得看不清。Mac 在讲台上，你手里有一只小米蓝牙遥控器 2 Pro（RC003）。

> 🧑 **你按住说**　“这页表格里，哪一项花钱最多？”
>
> 🔊 **松手，Mac 读出答案**　“场地租赁，占总预算的三成。”
>
> 🧑 **你接着说**　“把这一行标出来。先问我用什么颜色。”
>
> 🔊 **Mac**　“你想用蓝色还是绿色？”
>
> 🧑 **你**　“蓝色。再把字号放大两号。”

你留在最后一排，正好能看清修改效果。识别到“任务已完成”这样的明确回复时，Mac 会响起**两声上扬的提示音**。满意了，按小房子，听到**两声降调**，就知道 Skydive 已经退出。

**HoldToTask for Skydive 把遥控器变成了 Mac 的对讲机。** 你说的话直接交给 Skydive 原生语音处理。读完本轮回复后，Mac 就安静下来，等你开口。

**[唤醒与解锁待命](docs/USAGE.zh-CN.md#wake)**　看到顶部的 **Control computer**？继续按住。识别到刚打开的文字输入框后，HoldToTask 会帮你按下 **Speak to Skydive**。等它开始聆听，再说你的指令。启用了登录待命，锁屏前遥控器也已就绪的话，解锁后它还会自动恢复待命。

## 离开键盘，听得见进展

| 功能 | 使用体验 |
| --- | --- |
| 🎙️ 按住说话 | 唤醒 Skydive，直接下达语音指令 |
| ✋ 松开继续执行 | 停止送音，保留会话上下文 |
| 🔔 [任务完成音](assets/complete.wav) | 识别到明确的完成回复后，播放上行双音 |
| 🔊 回复朗读 | 普通回答、多行字幕和提问，识别稳定后每轮自动读一次 |
| ☰ 一键重读 | 按三横线再听本轮回复。按住语音键即可打断，开始下一轮 |
| 🏠 [一键退出](assets/exit.wav) | 退出 Skydive，播放下行双音 |
| 🎙️ 侧栏收起也能唤醒 | 直接长按语音键。HoldToTask 会在识别到「显示侧边栏」时自动展开，打开 Skydive 后尽量收回侧栏 |
| 🔄 自动恢复 | 按键监听中断后自动重连。唤醒入口出现得慢时，保持按住可重试查找 |
| ⚡ 登录自动待命 | 可选。登录或解锁后，在波形菜单确认待命 |

无需额外的语音转文字服务，无需 API Key。

### ⭐ 喜欢这个项目？

如果它让你少往键盘前跑了一趟，欢迎给 [HoldToTask](https://github.com/lucianwongfm/HoldToTask-for-Skydive) 点个 **Star**。

有开发问题或改进建议，欢迎随时写信到 **[lucianwongfm@gmail.com](mailto:lucianwongfm@gmail.com)**。

我也很想知道，你最想用遥控器让 Mac 做什么。

---

上面是演示场景。[0.2.5 的 RC003 实测](VERIFICATION.zh-CN.md)中，解锁后遥控器恢复待命，Skydive 在后台没有窗口时也能一次长按接通。在 0.2.4 的朗读测试中，两轮普通回答各自动读了一次，重读时按住语音键，朗读立即停止，旧字幕随之消失。完成音表示识别到了 Skydive 的回复，重要结果仍请亲自核对。

> [!IMPORTANT]
> **松手停止送音，小房子退出 Skydive。** 松手或听到完成音后，会话仍可能消耗额度。重要操作请留在屏幕前。用完没听到退出音时，请在程序坞确认 Skydive 是否仍在运行。[OpenAI 使用与用量说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## 拿起遥控器试一遍

先登录 ChatGPT，保留一个主窗口并置于前台，让侧栏入口不被遮挡。再按[使用教程](docs/USAGE.zh-CN.md#read-aloud)开启朗读和独立字幕识别。第一次测试请留在 Mac 旁边。

1. **听答案**　按住语音键，等原生提示音结束并确认正在聆听，说“请只回答这句话，今天天气很好，适合去公园散步，记得带一瓶水”。松手，听完等几秒。
2. **重听和插话**　短按三横线。重读到一半时按住语音键，等接通后说“请只回答，熊猫喜欢吃竹子”。松手，听第二句。
3. **结束会话**　按小房子，听下行双音。只松手会保留会话。

## 在 Mac 上安装

准备一台带内建扬声器的 Apple 芯片 Mac 和一只小米 RC003。先登录 [ChatGPT Mac 客户端](https://chatgpt.com/download/)，确认账号已能使用 Skydive 原生语音，试完退出 Skydive。

1. 打开[磁盘映像](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/download/v0.3.0/HoldToTask-0.3.0-arm64.dmg)并启动 **Install HoldToTask.app**。选择「获取缺少的组件」，确认后从各自的发布方下载 Open Voice Bridge 0.4.0 和缺少的 BlackHole 0.7.1 驱动。安装器核对文件哈希和桥接器签名，将桥接器安装到 `~/Applications`。按 macOS 提示一次安装一个驱动。
2. 在蓝牙设置中配对遥控器，在桥接器中选择 **RC003 Pro**，给桥接器开启蓝牙、辅助功能和输入监控。
3. 选择「安装并配置」，核对改动后确认。控制器会装到 `~/Applications`，替换符合条件的 0.2.x 旧版前会先备份。如果后来才完成配对或安装驱动，再执行一次即可。已经匹配的设置会保留。
4. 为 **HoldToTask** 单独开启辅助功能、输入监控和麦克风。需要朗读独立字幕时，再开启录屏。按[安装教程](docs/INSTALL.zh-CN.md)检查按键和音频，然后在波形菜单中选择「原生语音联调…」。

**确认前请留意两件事。** 更改 Mac 默认输入也可能影响会议和录音软件。需要重设按键时，新的映射会禁用下表三个按键之外的十个键。已有备份时，可以[分别恢复应用、Mac 音频和桥接设置](docs/INSTALL.zh-CN.md#restore)。

[升级与回退](docs/INSTALL.zh-CN.md#upgrade) · [发行说明](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/tag/v0.3.0)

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

[工作原理](DESIGN.zh-CN.md) · [贡献指南](CONTRIBUTING.md#zh-cn)

## 使用边界

- HoldToTask 在本机转发音频，不做语音转文字，不粘贴指令，也不需要提供 API 密钥。语音由 Skydive 处理。系统麦克风指示灯在待命时可能常亮。
- 一次实测中，遥控器在约 60 秒时停止传输，即使还按着键。长指令建议每段少于 50 秒，松手后再按住续说。
- **朗读可选**。独立字幕识别需要录屏权限，只处理核验通过的 Skydive 字幕窗口。识别不稳定或疑似敏感的内容会跳过，取消了反复催你看屏幕的通用播报。识别和过滤都有可能出错，附近的人也能听见回答。
- **恢复语音可选**。只对启动时核实的特定英文套餐余量暂停提示尝试恢复一次。不自动批准购买、权限请求或任务确认。恢复语音会继续使用额度。
- **唤醒时请保持鼠标静止**。长按可能让 ChatGPT 切到前台。HoldToTask 会把指针移到核验过的「打开 Skydive」按钮，复查窗口和按钮后用系统鼠标点击。每次长按最多点击一次，指针不会自动移回。若无法确认目标，会取消点击。
- **登录待命可选**。启用后每次登录自动启动桥接器和控制器。锁屏前已待命时，解锁后会复查权限和音频并尝试恢复待命。登录和解锁本身都不会请求打开 Skydive。

[日常用法、登录启动、常见故障与卸载](docs/USAGE.zh-CN.md) · [实机检查表](FIELD-TEST.zh-CN.md) · [隐私与安全报告](SECURITY.md#zh-cn)

## 许可与致谢

HoldToTask 是独立项目，与小米、OpenAI、Open Voice Bridge 和 BlackHole 的维护者均无隶属关系。本项目采用 [MIT 许可证](LICENSE)。外部应用、驱动、服务和商标仍适用各自条款，详见[第三方说明](THIRD_PARTY_NOTICES.md#zh-cn)。
