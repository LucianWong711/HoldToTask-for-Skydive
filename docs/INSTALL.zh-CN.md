# 在 Mac 上安装 HoldToTask for Skydive

[中文首页](../README.zh-CN.md) · [English](INSTALL.en.md) · [从旧版升级](#upgrade) · [日常使用](USAGE.zh-CN.md)

仓库名为 `HoldToTask-for-Skydive`。安装后，应用、菜单和权限列表里显示的名称均为 `HoldToTask`。
目标是让一只小米蓝牙遥控器 2 Pro（RC003）控制 ChatGPT 中的 Skydive。先在屏幕前完成配对、按键和收音检查，再试语音。**按住送音，松手保留会话，按小房子退出。** Skydive 保持聆听时，安静也可能消耗额度。

## 1. 确认这台 Mac 能用 Skydive

- 点左上角  →「关于本机」。[Skydive 官方说明](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)要求 macOS 26 或更高版本，账号和所在地区也须支持。HoldToTask 应用声明的最低版本 14.2 只适用于控制器本身。实测组合为 Apple 芯片、macOS 27.2.1、Swift 6.4.2、RC003、Open Voice Bridge 0.4.0 和 BlackHole 0.7.1。
- 将 [ChatGPT 桌面版](https://chatgpt.com/download/) 放在 `/Applications/ChatGPT.app`，首次登录后展开侧栏，确认头像附近有 Skydive 入口。检查完就可以收起侧栏。若看不到，先更新并重开 ChatGPT，确认账号可用再继续。请保留 ChatGPT 管理的 `~/.codex/skydive/`。
- 按 [OpenAI 使用说明](https://learn.chatgpt.com/docs/features/skydive)完成首次引导。按系统提示为 ChatGPT 或 Skydive 授权。语音模式可以看到屏幕并操作电脑，先收起敏感窗口。若已启动，测试前先在一秒内连按两次 Esc 退出 Skydive，保留 ChatGPT。
- 打开「系统设置 → 声音」，记下原来选中的输入和输出设备，方便还原。确认有可用的 **Mac 内建扬声器**。当前版本要求它是默认输出、没有静音、音量大于零。外接显示器、耳机和蓝牙音箱无法通过这项检查。

**第一次用终端**　按 ⌘ 空格，输入「终端」，按回车。每次粘贴一个完整代码框，按回车，等提示符重新出现再继续。出现错误先停下。文中的 `~` 和命令中的 `$HOME` 都指个人主文件夹。访达里按 ⇧⌘G 可以粘贴以 `~/` 开头的路径。

## 2. 安装两路虚拟音频驱动

HoldToTask 用 [BlackHole](https://github.com/ExistentialAudio/BlackHole#installation-instructions) 分开遥控器原始声音和允许送给 Skydive 的声音。**两个规格都要装。** 已有两路的用户可以直接检查格式。

1. 下载 [BlackHole2ch-0.7.1.pkg](https://existential.audio/downloads/BlackHole2ch-0.7.1.pkg) 和 [BlackHole16ch-0.7.1.pkg](https://existential.audio/downloads/BlackHole16ch-0.7.1.pkg)。另下载 [OpenVoiceBridge-macOS-0.4.0.dmg](https://github.com/nijez/open-voice-bridge/releases/download/v0.4.0/OpenVoiceBridge-macOS-0.4.0.dmg)，第 3 步用。保留原文件名。
2. 若下载到了「下载」文件夹，可用下面的命令逐行核对文件指纹。文件名或指纹不符时，先对照 [2ch 清单](https://formulae.brew.sh/api/cask/blackhole-2ch.json)、[16ch 清单](https://formulae.brew.sh/api/cask/blackhole-16ch.json) 和 [桥接发布页](https://github.com/nijez/open-voice-bridge/releases/tag/v0.4.0)。下面的值仅适用于这些版本。

```bash
(cd "$HOME/Downloads" && shasum -a 256 BlackHole2ch-0.7.1.pkg BlackHole16ch-0.7.1.pkg OpenVoiceBridge-macOS-0.4.0.dmg)
```

```text
57b540f27a3e29c37e310e01bee0fdfab76733087e47f997ef9dccf851400dcf  BlackHole2ch-0.7.1.pkg
57254e2f76cd40db7f3f715238b1a2cb2bd08819d38abf4087f2944f71a3641a  BlackHole16ch-0.7.1.pkg
d2bdd05473e5c445c1ee0d345e4c91aaaaa5ec5df30e8960d3430826056003c2  OpenVoiceBridge-macOS-0.4.0.dmg
```

3. 依次双击两个 `.pkg`，按安装器提示验证管理员身份。保存工作，装完两份后重启一次。已使用 Homebrew 的用户也可用 `brew install --cask blackhole-2ch blackhole-16ch` 一次安装两个当前版本，和手动安装二选一。[2ch 安装说明](https://formulae.brew.sh/cask/blackhole-2ch)和 [16ch 安装说明](https://formulae.brew.sh/cask/blackhole-16ch)均提示安装后重启。
4. 按 ⌘ 空格搜索「音频 MIDI 设置」。若左侧没有设备列表，点「窗口 → 显示音频设备」。分别选中 BlackHole 2ch 和 BlackHole 16ch，把「格式」里的采样率都设为 **48,000 Hz**。保留各自声道数，不需要新建聚集设备。

## 3. 配对并配置小米遥控器桥接

[Open Voice Bridge 0.4.0](https://github.com/nijez/open-voice-bridge/tree/v0.4.0) 负责从遥控器接收按键和声音。以下按 RC003 设置，建议只连接一只同名小米遥控器。

1. 打开「系统设置 → 蓝牙」。同时长按遥控器的 **主页键（小房子）和菜单键（三横线）**。在[附近设备](https://support.apple.com/zh-hans/guide/mac-help/blth1004/mac)中找「小米蓝牙语音遥控器」、MI RC 或 Xiaomi Bluetooth Remote 2 Pro，点「连接」。已有配对可跳过。
2. 打开下载的 `.dmg`，把「小米遥控器桥接.app」拖到「应用程序」。如提示替换，先取消并核对已有版本。推出磁盘映像，从「应用程序」打开桥接。允许蓝牙。在桥接的「设置 → 权限」分别请求**输入监控、辅助功能**，在系统设置中打开这两项，再完全退出并重开桥接。
3. 确认桥接已启用，型号为 **RC003**。若未连上，短按一下遥控器按键唤醒它，再选「立即重新连接」。在「设置 → 连接 → 虚拟麦克风 → 语音输出」选 **BlackHole 2ch**。关闭「兼容 Mac 键盘 Fn」、双击语音键切换桥接、桥接自己的「登录时自动启动」。只使用遥控器时，桥接无需本机麦克风权限。
4. 进入「设置 → 按键」，启用 RC003 自定义按键映射。点遥控器图上的按键，选「录制自定义快捷键…」，用键盘录入对应的单个功能键，不加 ⌘、⌥、⇧ 或 ⌃。键盘没有 F13 至 F15 时，可借用扩展键盘，或先完成第 4 步，再按[使用教程中的可选按键配置助手](USAGE.zh-CN.md#bridge-helper)配置并重开桥接，核对下表后再做第 5 步。

| 实体键 | 桥接设置 | 预期动作 |
| --- | --- | --- |
| 语音键 | F13，按住型 | 按下和松开分别产生事件 |
| 主页键 | F14 | 退出 Skydive |
| 菜单键 | F15 | 重读本轮回答或提问 |
| 电源、四个方向、确定、返回、TV、音量加减 | 逐个设为禁用 | 减少操作其他窗口的风险 |

先留在空白窗口，别在终端或带有未保存工作的窗口试按。验收时使用遥控器，直接敲键盘上的 F13 并不能验证桥接来源。

## 4. 构建并安装 HoldToTask

只需为当前用户安装。终端运行以下命令，按 [Apple 的说明](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools)完成开发工具安装。提示已经安装时可以继续。

```bash
xcode-select --install
```

确认 Git 和 Swift 都能显示版本。建议使用与系统匹配的新版开发工具。

```bash
git --version
swift --version
```

把源码下载到个人主文件夹的 `HoldToTask`。如果这个目录已经存在，请先检查它的来源和内容，不要覆盖。

```bash
git clone --branch v0.2.5 --depth 1 https://github.com/lucianwongfm/HoldToTask-for-Skydive.git "$HOME/HoldToTask"
```

下面整块一起粘贴。命令先检查是否已有同名应用，再编译、本机签名并复制到个人「应用程序」。遇到旧应用会停止。无需 `sudo`。

```bash
(
  set -eu
  cd "$HOME/HoldToTask"
  dest="$HOME/Applications/HoldToTask.app"
  for app in "$dest" /Applications/HoldToTask.app
  do
    if [ -e "$app" ] || [ -L "$app" ]; then
      echo "已保留已有应用 $app，请先检查版本。"
      exit 1
    fi
  done
  bash scripts/build-app.sh
  mkdir -p "$HOME/Applications"
  mkdir "$dest"
  /usr/bin/ditto dist/HoldToTask.app "$dest"
  /usr/bin/codesign --verify --strict "$dest"
  bash scripts/start.command --check
  echo "安装和签名检查通过"
)
```

最后一行显示「安装和签名检查通过」才继续。`--check` 检查两款应用的安装和签名，不启动语音，也不验证系统权限。如果失败，保留报错，先查桥接是否从正式 DMG 安装并保留了原名。后面只打开安装好的这份，避免把权限给了源码的 `dist` 副本。

## 5. 授权并单独检查按键和收音

```bash
open "$HOME/Applications/HoldToTask.app"
```

在屏幕右上角找圆形波形图标。首次打开默认只显示菜单。保持 Skydive 关闭，先不要启用联调。依次点「试听任务完成音」和「试听退出音」，应先听到[上行双音](../assets/complete.wav)，再听到[下行双音](../assets/exit.wav)。

1. 如需外放 Skydive 气泡里的普通答案，点「识别独立字幕中的回答和提问… → 随语音控制开启」。若 macOS 提示未取得权限，按下表授权并重开安装版，再开启此项。短横线表示下次启用联调时生效。字幕图片和文字在本机内存里处理，周围的人也可能听到回答。无需朗读气泡可跳过此步。
2. 选择「检查并申请控制权限…」。按提示在「系统设置 → 隐私与安全性」逐项允许 **HoldToTask**。每次系统要求退出重开时照做，回来重新点一次检查，直到菜单报告「控制和音频权限已就绪」。

| HoldToTask 权限 | 用途 |
| --- | --- |
| 辅助功能，部分系统显示「设备控制和数据访问」 | 识别 Skydive 状态，核验 ChatGPT 窗口和启动按钮，移动指针并用系统鼠标点击 |
| 输入监控 | 接收按键和松开事件，处理重复按键 |
| 麦克风 | 读取 BlackHole 2ch 虚拟输入 |
| 录屏与系统录音，可选 | 只在选择独立字幕识别时需要，允许录屏的区域应开启 |

[系统权限](https://support.apple.com/zh-cn/guide/mac-help/mchl211c911f/mac)按应用分别管理。列表里没有应用时，可在支持「＋」的页面点「＋」，再按 ⇧⌘G 输入 `~/Applications/HoldToTask.app`。如果已勾选仍无效，退出应用，移除该应用的旧条目后再添加安装好的副本。麦克风权限从应用发起请求。[录屏权限](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)与仅允许系统录音不同。本机构建更新后可能需要重新授权。

**只看见部分权限时**，先检查辅助功能和输入监控。若刚刚授权，退出并重新打开安装好的 HoldToTask，再点「检查并申请控制权限…」。使用这项检查时，如果已选择独立字幕，程序会在麦克风通过后检查录屏权限。首次从菜单单独开启独立字幕时，也可能直接收到录屏请求。只需处理仍未生效的项目。遇到不同位置的副本时，认准 `~/Applications/HoldToTask.app`。

3. 点「检测遥控器按键」。按住语音键约三秒，松开，短按小房子，再短按三横线。语音键按住时和每次松开后分别查看波形菜单的状态行，依次应能看到 F13 按住、F13 松开、F14 主页键、F15 菜单键。这个模式不启动 Skydive。如果出现连续叮声、听写或其他快捷键，先停止测试，复查映射和两款应用的权限。
4. 保持按键检测，关闭会议、录音、录屏应用和使用麦克风的网页。在「系统设置 → 声音 → 输入」临时选 **BlackHole 2ch** 看输入电平。按住语音键报几个数应有起伏，松手后继续说话应归于安静。这里无需录音。测完马上改成 **BlackHole 16ch**，关闭声音设置，再点一次「检测遥控器按键」结束检测。

## 6. 核对音频方向，完成第一次对话

| 设置位置 | 最终选择 |
| --- | --- |
| 桥接的语音输出 | **BlackHole 2ch**，仅供桥接写入 |
| HoldToTask | 自动读取 2ch，满足按住和聆听等条件后转发到 16ch |
| Mac「声音 → 输入」 | **BlackHole 16ch**，让 Skydive 跟随默认输入 |
| Mac「声音 → 输出」 | **内建扬声器**，取消静音 |

**修改默认输入会影响其他应用。** 选择 2ch 的应用可能直接听见遥控器，选择 16ch 的应用可能听见获准转发的声音。通话或录屏前先停用联调并恢复自己的麦克风。HoldToTask 不做语音转文字，原生识别由 Skydive 完成。

1. 点「刷新环境检查」，确认 16ch 是默认输入，内建扬声器就绪。登录 ChatGPT，只保留一个主窗口，置于前台并关闭弹窗。保持侧栏区域无遮挡。可以收起侧栏测试自动唤醒。需要在唤醒时尝试恢复明确有余量的套餐内语音，可自行勾选「唤醒时恢复套餐内语音」。它只尝试一次，其他弹窗仍需本人处理。
2. 点「原生语音联调… → 启用联调」。需要朗读时确认「朗读 Skydive 回答和提问」已勾选。启用独立字幕后它会自动勾选，重复点击会关闭两项功能。**接下来会使用 Skydive 额度。**
3. 按住语音键，**先别碰鼠标或触控板**。指针会自动移到「打开 Skydive」按钮，点击后不会自动移回。若先出现「Control computer」，继续按住，让程序核验并按下「Speak to Skydive」。等原生提示音结束、界面确认正在聆听，再说「只用计算器算四十加二」，停一秒松开。看到 **42** 后再次按住，确认聆听后说「在刚才结果上加五」，松开，预期 **47**。若停在 Paused，松手后自行决定是否恢复。若 12 秒仍没接通，先松手按小房子退出。
4. 若已开启独立字幕，按住说「请只回答，熊猫喜欢吃竹子」，松手听一次回答。按三横线重读，再按住语音键打断并追问。详见[两轮实测与排错](USAGE.zh-CN.md#read-aloud)。
5. 按小房子，确认 Skydive 消失并听见退出音。若未退出，用 Skydive 自身的退出操作。仅关闭 HoldToTask 可能让 Skydive 继续聆听。

<a name="upgrade"></a>

## 从 0.2.4 升级到 0.2.5

已经配好遥控器、桥接和两路 BlackHole 的用户，只需要更新 HoldToTask。下面的步骤保留旧源码和原有登录脚本。

1. 按小房子退出 Skydive，再在波形菜单选择「关闭 HoldToTask」。检查当前的安装位置是 `~/Applications/HoldToTask.app`。
2. 在终端把 0.2.5 下载到新目录，构建并核对版本。若目录已经存在，先检查内容，不要覆盖旧工程。

```bash
git clone --branch v0.2.5 --depth 1 https://github.com/lucianwongfm/HoldToTask-for-Skydive.git "$HOME/HoldToTask-0.2.5" &&
cd "$HOME/HoldToTask-0.2.5" &&
bash scripts/build-app.sh &&
plutil -extract CFBundleShortVersionString raw dist/HoldToTask.app/Contents/Info.plist
```

3. 看到 `0.2.5` 后，在访达按 ⇧⌘G 前往 `~/Applications`。将旧应用移到单独的备份文件夹，再把 `~/HoldToTask-0.2.5/dist/HoldToTask.app` 复制到 `~/Applications`。保持应用名不变，只运行新安装的这份。
4. 打开新版。若波形菜单中的「原生语音联调…」已勾选，先取消勾选，再点「检查并申请控制权限…」。本机签名会随构建变化。依次复查辅助功能、输入监控、麦克风和可选的录屏。若开关已开但未生效，在允许移除的列表中移除旧条目，重新添加安装版并开启。麦克风通过后才可能出现录屏申请。检查结束后，关闭并重新打开安装版，让已配置的登录待命重新生效。
5. 运行 `bash "$HOME/HoldToTask-0.2.5/scripts/start.command" --check` 检查安装。按[唤醒和解锁检查](USAGE.zh-CN.md#wake)和[两轮对话步骤](USAGE.zh-CN.md#read-aloud)测试。后文脚本示例中的源码目录相应改为 `$HOME/HoldToTask-0.2.5`。
6. 若需回退，先退出 Skydive 和控制器，把新版移出安装位置，放回备份并重新检查授权。

## 7. 选择启动方式和回退

**手动启动**　下次登录后，在终端运行以下命令。若控制器已在运行，脚本会保留当前模式，需从菜单启用联调。

```bash
bash "$HOME/HoldToTask/scripts/start.command"
```

**可选的登录后直接待命**　建议先完成上面的对话测试。启用后当前登录也可能立即启动两个程序。控制器会在后台持续读取虚拟输入，免去应用自己的联调确认，系统授权仍需本人完成。待命本身不会启动 Skydive。该脚本会把 `~/小米遥控器` 设为仅当前用户可访问，请勿把共享资料放在那里。

```bash
bash "$HOME/HoldToTask/scripts/login-standby.sh" enable
bash "$HOME/HoldToTask/scripts/login-standby.sh" status
```

状态应显示已安装和已加载均为 `yes`、免确认偏好为 `1`。这只证明登录项配置，实际是否待命请检查波形菜单。登录项会运行 `~/小米遥控器/启动遥控器.command`，不要移动它。如果锁屏或睡眠前已经待命，返回本人桌面后会再次检查权限与音频并尝试恢复。等菜单显示「遥控器待命」，再重新按住语音键。[如何检查解锁恢复](USAGE.zh-CN.md#wake)

**取消登录启动**　执行后，已经运行的程序会保持当前状态。

```bash
bash "$HOME/HoldToTask/scripts/login-standby.sh" disable
```

**还原或卸载**　先退出 Skydive，再关闭 HoldToTask 和桥接。如果用过按键助手，在删除桥接前按[还原步骤](USAGE.zh-CN.md#bridge-helper)恢复映射。在「声音」中恢复第 1 步记下的输入、输出。若不再使用，可撤销两款应用的权限，将安装的应用和启动脚本移到废纸篓。保留仍被其他软件使用的驱动，确需移除时按 [BlackHole 卸载说明](https://github.com/ExistentialAudio/BlackHole#uninstallation-instructions)操作。保留源码便于日后维护。

下一步阅读[日常使用、离屏朗读和故障排查](USAGE.zh-CN.md)。
