# Install HoldToTask for Skydive on a Mac

[English overview](../README.md) · [Using the remote](USAGE.en.md) · [Upgrade to 0.2.5](#upgrade) · [中文安装指南](INSTALL.zh-CN.md)

**Hold Voice to talk, release to let Skydive work, then press Home to quit.** An open session can use your allowance even when the room is quiet. Stay at the Mac for setup and close any sensitive windows before giving Skydive control.

The app appears as **HoldToTask** in the menu bar and in macOS permission lists. This release provides Swift source. You build and sign the controller on your Mac. The bridge and audio drivers come from their respective projects.

## 1. Check the Mac and your account

- Open [ChatGPT for Mac](https://chatgpt.com/download/) from `/Applications/ChatGPT.app`, sign in and open Skydive from the sidebar. Complete onboarding and try voice control once. Check [OpenAI’s Skydive requirements](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac) for your macOS version, account and region. Leave ChatGPT’s managed `~/.codex/skydive/` folder in place.
- Quit Skydive and leave ChatGPT signed in. In **System Settings → Sound**, note your current input and output so you can restore them later. Select the built-in speakers for output and sound effects, unmute them and raise the volume above zero. Headphones and external speakers fail the playback check.
- The [tested setup (field notes in Chinese)](../VERIFICATION.zh-CN.md) used Apple silicon, macOS 27.2.1, Swift 6.4.2, a Xiaomi Bluetooth Remote 2 Pro (**RC003**), Open Voice Bridge 0.4.0 and BlackHole 0.7.1. The controller’s own 14.2 deployment target does not establish Skydive compatibility.

Use Spotlight (⌘ Space) to open Terminal. Run one code block at a time and stop if an error appears. In Finder, ⇧⌘G lets you enter a path such as `~/Applications`.

## 2. Set up both BlackHole devices

Download [BlackHole 2ch](https://existential.audio/downloads/BlackHole2ch-0.7.1.pkg), [BlackHole 16ch](https://existential.audio/downloads/BlackHole16ch-0.7.1.pkg) and [Open Voice Bridge 0.4.0](https://github.com/nijez/open-voice-bridge/releases/download/v0.4.0/OpenVoiceBridge-macOS-0.4.0.dmg). If the files are in Downloads, check them against these version-specific SHA-256 values before installation.

```bash
(cd "$HOME/Downloads" && shasum -a 256 BlackHole2ch-0.7.1.pkg BlackHole16ch-0.7.1.pkg OpenVoiceBridge-macOS-0.4.0.dmg)
```

```text
57b540f27a3e29c37e310e01bee0fdfab76733087e47f997ef9dccf851400dcf  BlackHole2ch-0.7.1.pkg
57254e2f76cd40db7f3f715238b1a2cb2bd08819d38abf4087f2944f71a3641a  BlackHole16ch-0.7.1.pkg
d2bdd05473e5c445c1ee0d345e4c91aaaaa5ec5df30e8960d3430826056003c2  OpenVoiceBridge-macOS-0.4.0.dmg
```

If a value differs, stop and check the [BlackHole project](https://github.com/ExistentialAudio/BlackHole#installation-instructions) or the [bridge release](https://github.com/nijez/open-voice-bridge/releases/tag/v0.4.0). Run both package installers, save your work and restart the Mac. If both devices are already installed, proceed to the format check.

In **Audio MIDI Setup → Window → Show Audio Devices**, select each BlackHole device in turn. Set both formats to **48,000 Hz** and keep their original channel counts. No aggregate device is needed.

<a name="bridge"></a>
## 3. Pair the remote and configure the bridge

1. Open **System Settings → Bluetooth**. Hold **Home** (house) and **Menu** (three lines) together until the remote appears. Connect to the Xiaomi remote. Skip pairing if it is already connected.
2. Open the downloaded disk image. Drag **小米遥控器桥接.app** into Applications and keep its original name. Eject the image and launch the installed bridge. Allow Bluetooth. In **设置 → 权限** (Settings → Permissions), request **Input Monitoring** and **Accessibility** for the bridge. Approve them in System Settings, quit the bridge fully and reopen it.
3. Check that the bridge is enabled and identifies **RC003 Pro**. In **Settings → Connection → Virtual microphone → Voice output** (设置 → 连接 → 虚拟麦克风 → 语音输出), select **BlackHole 2ch**. Disable Mac Fn compatibility, double-clicking Voice to toggle the bridge, and the bridge’s own login launch. Remote-only use does not require the bridge to access the Mac microphone.
4. Under **设置 → 按键**, enable custom mappings. Select each button and use **录制自定义快捷键…** to record one key with no modifiers. Disable the remaining buttons to avoid controlling other windows by accident.

| Remote button | Mapping | Expected behavior |
| --- | --- | --- |
| Voice | F13, press and hold | Separate down and up events |
| Home | F14 | Quit Skydive |
| Menu | F15 | Replay the current turn’s spoken reply |

**No F13–F15 keys?** Use an extended keyboard or build the project in step 4 and then follow the [optional mapping helper](USAGE.en.md#bridge-helper) before step 5. The helper replaces the entire custom mapping. It requires the signed 0.4.0 bridge, the RC003 Pro profile and a fully closed bridge. Its backup and restore functions have been tested in memory only.

<a name="build"></a>
## 4. Build and install the controller

Install [Apple’s command line tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) if necessary, then check that Git and Swift are available.

```bash
xcode-select --install
```

```bash
git --version
swift --version
```

Use an unused source directory. If `~/HoldToTask` already exists, keep it intact and see [Upgrade](#upgrade).

```bash
git clone --branch v0.2.5 --depth 1 https://github.com/lucianwongfm/HoldToTask-for-Skydive.git "$HOME/HoldToTask" &&
cd "$HOME/HoldToTask" &&
bash scripts/build-app.sh
```

The build creates `dist/HoldToTask.app`. Run this block to copy it to your personal Applications folder. It stops if an installed copy already exists. Run as your own user without `sudo`.

```bash
(
  set -eu
  cd "$HOME/HoldToTask"
  dest="$HOME/Applications/HoldToTask.app"
  for app in "$dest" /Applications/HoldToTask.app
  do
    if [ -e "$app" ] || [ -L "$app" ]; then
      echo "Existing app found at $app. Follow the upgrade instructions."
      exit 1
    fi
  done
  mkdir -p "$HOME/Applications"
  mkdir "$dest"
  /usr/bin/ditto dist/HoldToTask.app "$dest"
  /usr/bin/codesign --verify --strict "$dest"
  bash scripts/start.command --check
  echo "Installation and signatures verified"
)
```

Wait for **Installation and signatures verified**. The check verifies the two installed apps without starting voice control. If it fails, check the bridge’s name, installation location and release. Grant permissions only to the installed controller.

<a name="permissions"></a>
## 5. Grant permissions and test without starting Skydive

```bash
open "$HOME/Applications/HoldToTask.app"
```

Click the round waveform icon in the menu bar. With Skydive closed and voice control off, use **试听任务完成音** to preview the [rising completion chime](../assets/complete.wav) and **试听退出音** for the [falling exit chime](../assets/exit.wav).

For spoken answers from Skydive’s on-screen bubbles, select **识别独立字幕中的回答和提问… → 随语音控制开启**. The controller reads a verified, isolated Skydive window after you release Voice. Nearby people can hear replies. Filtering cannot catch every private detail. See [privacy and safety](../SECURITY.md).

Choose **检查并申请控制权限…** (check and request access). In **System Settings → Privacy & Security**, grant access to **HoldToTask** separately from the bridge.

| Permission | Purpose |
| --- | --- |
| Accessibility, also called 设备控制和数据访问 on some systems | Check Skydive’s state, verify the ChatGPT window and launch button, then move the pointer and send a system mouse click |
| Input Monitoring | Detect the bridge’s press and release events |
| Microphone | Read the BlackHole 2ch virtual input |
| Screen & System Audio Recording, optional | Read the isolated caption layer. Enable the screen recording section. System audio alone is insufficient. |

**If a permission is missing**, approve Accessibility and Input Monitoring first. Quit and reopen HoldToTask when prompted, then run the access check again. The app requests Microphone itself. When overlay reading is selected, the check may request Screen Recording only after Microphone succeeds. If the first overlay request failed, select the overlay option again after granting access. A dash means the preference will take effect when voice control starts.

**If an enabled switch has no effect**, quit the controller. On pages with a minus button, remove the stale HoldToTask entry. Click **+**, press ⇧⌘G, enter `~/Applications/HoldToTask.app`, add it and turn the switch on. Reopen the installed app and repeat the check.

1. Choose **检测遥控器按键** (button test). Hold Voice for three seconds and release, then tap Home and Menu separately. Check the waveform menu after each action for **F13 down, F13 up, F14, F15**. Use the physical remote. If you hear repeated alerts or start Dictation, stop and recheck the bridge and permissions.
2. Close apps and browser tabs that use audio input. While still in button test mode, temporarily select **BlackHole 2ch** in **System Settings → Sound → Input**. Hold Voice, count aloud, release and keep talking. The meter should move while held and settle after release.
3. Immediately switch the Mac input to **BlackHole 16ch** and turn off **检测遥控器按键**. Other apps that follow the default input may receive forwarded speech. Before a meeting, disable voice control and restore your usual microphone.

## 6. Try a conversation

| Setting | Final value |
| --- | --- |
| Bridge voice output | BlackHole **2ch**, reserved for the bridge |
| HoldToTask | Reads 2ch and forwards verified speech to 16ch while held |
| Mac default input | BlackHole **16ch** |
| Mac output | Built-in speakers, audible and unmuted |

Choose **刷新环境检查** (refresh checks). Bring one signed-in ChatGPT window to the front. Close dialogs and keep the sidebar area clear. The sidebar may be collapsed. Select **原生语音联调… → 启用联调** (enable voice control). For spoken replies, check that **朗读 Skydive 回答和提问** and the overlay option are both checked. Clicking an already checked read-aloud item turns both options off.

**The following test can use Skydive allowance.** These examples use Mandarin, as in the hardware tests.

1. Hold Voice and **leave the mouse and trackpad alone**. HoldToTask moves the pointer to **Open Skydive** and leaves it there after clicking. If **Control computer** appears first, keep holding Voice while HoldToTask checks for **Speak to Skydive**. Wait for the native cue to finish and confirm Skydive is listening. Say “只用计算器算四十加二” (calculate 40 + 2 in Calculator). Pause for a second and release. Check for **42**. If Skydive is still unavailable after 12 seconds, release and press Home.
2. Hold again and say “请只回答，熊猫喜欢吃竹子” (reply only with “Pandas love eating bamboo”). Release. Listen for one reading and press Menu to replay. A new hold interrupts the reading.
3. Press Home and listen for two falling notes. If you miss the sound, check the Dock and quit Skydive there if needed. Closing HoldToTask alone can leave Skydive running.

<a name="standby"></a>
## 7. Choose how to start next time

For manual startup, run `bash "$HOME/HoldToTask/scripts/start.command"`. If the controller is already open, the script preserves its current mode.

**Optional standby at login** starts the bridge and controller and may start them immediately. The controller continuously reads virtual audio while armed and skips its own voice-control confirmation. macOS still controls permissions. Standby alone does not launch Skydive. The script sets `~/小米遥控器` to owner-only access, so keep shared files elsewhere.

```bash
bash "$HOME/HoldToTask/scripts/login-standby.sh" enable
bash "$HOME/HoldToTask/scripts/login-standby.sh" status
```

Look for `启动项已安装=yes 当前登录已加载=yes 免确认偏好=1`. Confirm readiness in the waveform menu. If the remote was ready before the Mac locked or slept, HoldToTask checks the desktop, permissions and audio again on return. [Verify standby after unlocking](USAGE.en.md#wake) before starting a fresh hold. Leave `~/小米遥控器/启动遥控器.command` in place. To turn off future login startup, run `bash "$HOME/HoldToTask/scripts/login-standby.sh" disable`. Running apps keep their current state.

<a name="upgrade"></a>
## Upgrade to 0.2.5 or roll back

1. Keep your existing source and working app until the new build succeeds. For a separate checkout, use the commands below. Choose a different unused folder if that path exists.

```bash
git clone --branch v0.2.5 --depth 1 https://github.com/lucianwongfm/HoldToTask-for-Skydive.git "$HOME/HoldToTask-0.2.5" &&
cd "$HOME/HoldToTask-0.2.5" &&
bash scripts/build-app.sh &&
plutil -extract CFBundleShortVersionString raw dist/HoldToTask.app/Contents/Info.plist
```

2. Check for version `0.2.5`. Press Home to quit Skydive and choose **关闭 HoldToTask** to quit the controller. You can keep your existing login settings.
3. In Finder, open `~/Applications`. Move the old **HoldToTask.app** into a new backup folder outside Applications. Keep its name. Copy the newly built `~/HoldToTask-0.2.5/dist/HoldToTask.app` to `~/Applications`. If your original installation is system-wide, check that location before adding a second copy.
4. Run `bash "$HOME/HoldToTask-0.2.5/scripts/start.command" --check`. If **原生语音联调…** (Native voice control) is already selected, turn it off before you [recheck permissions](#permissions). A local build can change the app’s signature. Quit and reopen the installed controller to restore your previous standby choice. Repeat the voice test and [check wake and standby](USAGE.en.md#wake). Use the new checkout path in any script commands.
5. To roll back, quit Skydive and the controller. Move the new bundle aside, return the backed-up app to its original path and check its permissions again. Keep the bridge pairing and working driver settings.

[Daily use and troubleshooting](USAGE.en.md) · [中文安装指南](INSTALL.zh-CN.md)
