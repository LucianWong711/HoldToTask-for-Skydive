# 参与 HoldToTask for Skydive

欢迎提交实机兼容性反馈、教程勘误和小范围修复。首次使用请先看[安装教程](docs/INSTALL.zh-CN.md)和[使用指南](docs/USAGE.zh-CN.md)。涉及隐私或安全的问题，请先读[安全说明](SECURITY.md)。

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

## 发布前检查

- 用 `git diff --check` 和 `git diff --cached --check` 检查文本。确保未提交构建产物、真实诊断资料或第三方安装包。
- `python3 scripts/make-complete.py` 和 `python3 scripts/make-exit.py` 可分别重建上行完成音和下行退出音。若调整音效，请复听并同步更新打包脚本里的音频指纹。
- `python3 scripts/source-preview.py` 按明确清单生成本地预览包 `dist/HoldToTask-source-preview.zip`。新增源码、测试或文档时同步更新清单并检查压缩包内容。脚本只做有限的敏感信息检查，不会上传。
- 在拉取请求中写清用户能观察到的变化、测试命令、实际结果、未验证项和回退方法。贡献的原创部分随项目按照 [MIT](LICENSE) 许可发布。
