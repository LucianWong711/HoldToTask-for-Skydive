# Contributing to HoldToTask for Skydive

[简体中文](#zh-cn)

We welcome compatibility reports from real devices, corrections to the guides and focused fixes. If you’re new to the project, start with the [installation guide](docs/INSTALL.en.md) and [usage guide](docs/USAGE.en.md). For privacy or security concerns, read the [security policy](SECURITY.md) first.

## Report a problem

Use GitHub Issues for details you can share publicly. Try reproducing the problem with a made-up calculation or a choice between two colors. Remove usernames, device identifiers, customer information and private paths. Keep full logs, recordings, screenshots, authorization files and bridge preference backups out of the report.

You can copy this table into your issue.

| What to include | Example |
| --- | --- |
| Setup | Apple silicon, macOS and Swift versions, RC003, bridge and BlackHole versions |
| Mode | First launch or standby at login, whether read-aloud, overlay recognition and automatic resume within your plan are enabled |
| Audio | Bridge output to 2ch, default system input set to 16ch, both at 48 kHz, built-in speakers |
| Steps | Hold Voice, wait for listening, ask for a calculation, release, hold again, quit |
| Expected and actual results | Expected 47 on the second turn, still saw 42. Include a summary of any menu error and how often the problem occurred. |
| Test coverage | Unit tests, simulated windows, physical button presses or live voice. Say what you couldn’t test. |

## Make and test a change

Work on a branch and keep the change focused. [RemoteCore](Sources/RemoteCore) contains the core logic. [HoldToTask](Sources/HoldToTask) handles menus, windows and devices. For new states, add tests for cases such as rejecting unknown windows, cancelling on release, losing the audio stream or losing permissions. Use synthetic test data. Keep real recordings, captions, desktop images and accounts out of fixtures.

Run these commands from the repository root on macOS. The build script writes only to the workspace build directory and `dist` and signs the app locally.

```bash
swift test
bash scripts/build-app.sh
codesign --verify --strict dist/HoldToTask.app
dist/HoldToTask.app/Contents/MacOS/HoldToTask --simulate
swift scripts/configure-bridge.swift --self-test
```

One test requires a graphical login session and is skipped by default. Run `HOLD_LOCAL_FIXTURE=1 swift test` while signed in to your Mac to include it. The test creates and launches a temporary app, checks hiding and quitting, then cleans up. The simulation and bridge self-test leave Skydive closed and bridge settings unchanged.

### If Apple Command Line Tools can’t find the Testing macros

If the toolchain reports a missing XCTest module or Testing macro plugin, first check that you have matching Apple developer tools installed. The following command worked with the Command Line Tools used in testing. It includes the graphical session test. Remove `HOLD_LOCAL_FIXTURE=1` if you don’t have a graphical session. If the library is missing, check the selected toolchain and avoid downloading plugins from unknown sources.

```bash
(
  set -eu
  plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
  test -f "$plugin"
  HOLD_LOCAL_FIXTURE=1 swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$plugin"
)
```

For changes involving Bluetooth hardware, speakers, screen capture or login behavior, record what you tested using the [field checklist (in Chinese)](FIELD-TEST.zh-CN.md). Get the user’s consent before any test that may use their allowance or change their preferences.

### Build and check the Apple silicon installer

On a Mac with Apple silicon, run these commands from the repository root.

```bash
bash scripts/build-installer.sh
bash scripts/check-installer.sh
```

Keep installer changes in [Installer](Installer). For changes to the download or setup flow, check missing tools, existing settings, repeat installation and independent rollback. Use isolated fixtures for writes. Report any live Mac tests separately. The DMG must exclude third-party binaries. Label ad hoc builds clearly and link to the [source build](docs/INSTALL.en.md#source) if macOS blocks the app.

## Before release

- Lead with English in the [project README](README.md), repository description and release notes. Keep the [Simplified Chinese overview](README.zh-CN.md) one click away. Update both languages together when setup or usage changes.
- Run `git diff --check` and `git diff --cached --check`. Exclude build artifacts, real diagnostic data and third-party installers.
- The scripts `python3 scripts/make-complete.py` and `python3 scripts/make-exit.py` rebuild the rising completion chime and falling exit chime respectively. If you change either sound, listen to the result and update the audio fingerprints in the packaging script.
- Run `python3 scripts/source-preview.py` to create `dist/HoldToTask-source-preview.zip` locally from an explicit file list. Update the list whenever you add source files, tests or documentation, then inspect the archive. The script performs limited checks for sensitive data and uploads nothing.
- In your pull request, describe the visible changes, test commands, actual results, untested cases and how to roll back. Original contributions are released under the project’s [MIT License](LICENSE).

---

<a name="zh-cn"></a>

# 参与 HoldToTask for Skydive

欢迎提交实机兼容性反馈、教程勘误和小范围修复。首次使用请先看[安装教程](docs/INSTALL.zh-CN.md)和[使用指南](docs/USAGE.zh-CN.md)。涉及隐私或安全的问题，请先读[安全说明](SECURITY.md#zh-cn)。

## 报告问题

在仓库 Issues 中描述可公开的现象。可以复制下表。请用虚构算式或颜色选择题复现，去除用户名、设备标识、客户资料和私人路径。不要附完整日志、录音、截图、授权文件或桥接偏好备份。

| 项目 | 示例 |
| --- | --- |
| 环境 | Apple 芯片、macOS 版本、Swift 版本、RC003、桥接与 BlackHole 版本 |
| 模式 | 首次开启或登录待命，是否开启朗读、独立字幕和套餐内恢复 |
| 音频 | 桥接写 2ch，系统默认输入 16ch，两路 48 kHz，内建扬声器 |
| 复现步骤 | 首次按住、等到聆听、说算式、松手、再按、退出 |
| 预期与实测 | 预期第二次显示 47，实际停在 42。菜单报错摘要。复现次数 |
| 验证范围 | 单元测试、模拟窗口、真实按键或实际语音。无法验证的项目注明未测 |

## 修改与验证

从自己的分支提交小改动。核心逻辑放在 [RemoteCore](Sources/RemoteCore)，菜单、窗口和设备交互见 [HoldToTask](Sources/HoldToTask)。涉及新状态时，同时补上拒绝未知窗口、松手中止、断流或权限丢失等边界测试。避免把录音、字幕、桌面图像或真实账号做成测试数据。

在 macOS 的仓库根目录运行以下命令。构建脚本只写入工作区的构建目录和 `dist`，会对应用做本机签名。

```bash
swift test
bash scripts/build-app.sh
codesign --verify --strict dist/HoldToTask.app
dist/HoldToTask.app/Contents/MacOS/HoldToTask --simulate
swift scripts/configure-bridge.swift --self-test
```

默认跳过一个需要图形登录会话的测试。在自己的 Mac 登录会话内可运行 `HOLD_LOCAL_FIXTURE=1 swift test`。它会创建并启动一个临时应用，验证隐藏与退出，结束后清理。模拟和自检不启动 Skydive，也不改桥接设置。

### Apple 命令行工具找不到 Testing 宏时

若工具链报缺少 XCTest 或找不到 Testing 宏插件，先确认已安装匹配的 Apple 开发工具。下列写法在实测命令行工具环境可用，会运行图形会话测试。没有图形会话时请移除 `HOLD_LOCAL_FIXTURE=1`。如果系统不含该动态库，请检查所选工具链，不要下载不明来源的插件。

```bash
(
  set -eu
  plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
  test -f "$plugin"
  HOLD_LOCAL_FIXTURE=1 swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$plugin"
)
```

涉及真实蓝牙、扬声器、录屏或登录行为的改动，请按[复测清单](FIELD-TEST.zh-CN.md)记录覆盖范围。请先征得使用者同意再运行涉及额度或修改偏好的测试。

### 构建和检查 Apple 芯片安装包

在 Apple 芯片 Mac 的仓库根目录依次执行。

```bash
bash scripts/build-installer.sh
bash scripts/check-installer.sh
```

安装器改动放在 [Installer](Installer)。调整下载或配置流程时，检查缺少组件、已有配置、重复安装及各项独立还原。写入测试请使用隔离环境，另列真实 Mac 的实测结果。DMG 中不包含第三方二进制文件。明确标注本地临时签名，并为被 macOS 阻止的用户提供[源码构建入口](docs/INSTALL.zh-CN.md#source)。

## 发布前检查

- GitHub [项目首页](README.md)、仓库简介和发行说明都先展示英文，在首页保留直达[简体中文](README.zh-CN.md)的入口。安装或用法变动时同步更新中英文教程。
- 用 `git diff --check` 和 `git diff --cached --check` 检查文本。确保未提交构建产物、真实诊断资料或第三方安装包。
- `python3 scripts/make-complete.py` 和 `python3 scripts/make-exit.py` 可分别重建上行完成音和下行退出音。若调整音效，请复听并同步更新打包脚本里的音频指纹。
- `python3 scripts/source-preview.py` 按明确清单生成本地预览包 `dist/HoldToTask-source-preview.zip`。新增源码、测试或文档时同步更新清单并检查压缩包内容。脚本只做有限的敏感信息检查，不会上传。
- 在拉取请求中写清用户能观察到的变化、测试命令、实际结果、未验证项和回退方法。贡献的原创部分随项目按照 [MIT](LICENSE) 许可发布。
