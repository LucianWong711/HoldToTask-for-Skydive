# Using HoldToTask for Skydive

[Project home](../README.md) · [Installation](INSTALL.en.md) · [Key mapping](#bridge-helper) · [Troubleshooting](#troubleshooting) · [中文使用指南](USAGE.zh-CN.md)

**Hold Voice to talk. Release to listen. Press Home when you’re done.** With read-aloud enabled, HoldToTask reads a recognized answer or question once per turn. If you missed a word, tap Menu.

| RC003 button | What happens |
| --- | --- |
| **Voice** · microphone | Hold until Skydive is listening. Speak, pause for a second, then release. Skydive can keep working. Hold again to interrupt playback and start a new turn. |
| **Menu** · three lines | After releasing Voice, tap to replay the reply from this turn. You can also choose **重读本轮回复** (Replay this reply) in the waveform menu. |
| **Home** · house | Tap to stop playback and quit Skydive. Listen for [two falling notes](../assets/exit.wav) after it exits. |

> [!IMPORTANT]
> An open Skydive session can still use your allowance after you release Voice or hear a result. If you miss the exit sound, check the Dock and quit Skydive there if necessary. Closing HoldToTask alone can leave Skydive running.

## Get ready

**Installed from HoldToTask-0.3.0-arm64.dmg?** Open **Install HoldToTask.app** in the image. Select **Refresh** to see what still needs attention. After pairing and choosing RC003 Pro, **Install & configure** applies outstanding settings. A new installation requests access automatically. **Request permissions** repeats that check. Choose **Start remote** after granting access. Keep setup open until you have tried the buttons. See the [DMG walkthrough](INSTALL.en.md#installer).

For everyday use you can eject the image. Open the bridge and the installed `~/Applications/HoldToTask.app` directly. After a successful manual test, quit Skydive and opt in to **Standby at login** from the installer. The controller will keep reading the virtual audio input while ready. Give the bridge time to reconnect after login, then check the waveform menu.

Start with the [installation guide](INSTALL.en.md) if you haven’t paired the RC003, set up the bridge and both BlackHole devices, or installed the app. The waveform menu in the Mac menu bar uses Chinese labels.

1. Bring a single signed-in ChatGPT window to the front. Close dialogs and keep the sidebar area clear. You can leave the sidebar closed. HoldToTask looks for the Skydive button first. If necessary, it can open the sidebar once and try to close it again after triggering Skydive. A sidebar you opened stays open.
2. Choose **刷新环境检查** (Refresh checks). Confirm the bridge sends audio to **BlackHole 2ch**, the Mac input is **BlackHole 16ch**, and both use **48 kHz**. Select the built-in speakers and unmute them.
3. For replies in floating captions, select **识别独立字幕中的回答和提问…** (Recognize overlay replies) → **随语音控制开启** (Enable with voice control). Allow Screen Recording for the installed app. If macOS asks you to quit and reopen, do so and check the option again. A dash means the preference is saved for the next voice session.
4. Leave **检测遥控器按键** (Button test) if active. Choose **原生语音联调…** (Native voice control) → **启用联调** (Enable). If the menu already shows **遥控器待命** (Remote ready), skip this step. Check that **朗读 Skydive 回答和提问** (Read replies aloud) is ticked. Enabling the overlay reader also turns on speech.

<a name="wake"></a>
## Wake and standby

- **Hold Voice and keep the mouse still.** Once HoldToTask detects the press and remote audio, it may bring ChatGPT to the front. It locates **Open Skydive** in a single main window, moves the pointer to the center of the button, then checks the window under the pointer with macOS and the button with Accessibility. It sends at most one system mouse click per hold and leaves the pointer in place. Wait until Skydive is listening before speaking.
- **You see Control computer.** Keep holding Voice. If the newly opened English composer has only **Stop Skydive** and **Speak to Skydive**, HoldToTask verifies the controls and tries the latter once. Wait until Skydive is listening, speak, then pause for one second before releasing. If you released early and the text box stayed open, press Home and try a fresh hold. Review any other prompt yourself.
- **The pointer moved but nothing opened.** If HoldToTask detects a covered button, a window change, a pointer that moved off target or a released Voice button, it cancels the pending click. Close any dialogs, release mouse buttons and modifier keys, then hold Voice again. A timeout from an earlier launch request won’t cancel the new hold.
- **Skydive is running in the background.** Leave the process alone. If HoldToTask confirms twice that the same process has no windows and only the controller is capturing audio, holding Voice can ask ChatGPT to reopen Skydive. If you still see **Control computer**, the composer is open. Press Home to quit fully. If a voice window is already open, check whether it is listening or paused. The controller won’t force-quit a session to reopen it.
- **After locking the Mac.** With [standby at login](INSTALL.en.md#standby) enabled and the remote ready before the lock, release Voice and unlock your own desktop. HoldToTask rechecks permissions, the bridge and audio before returning to standby. Unlocking alone won’t launch Skydive, resume the old hold or replay a command. If you turned voice control off manually, enable it again yourself.

**Check recovery.** With standby at login enabled, press Home to quit Skydive. The waveform menu may show **Skydive 已退出** (Skydive has quit). Check that **原生语音联调…** (Native voice control) is still selected. Open the Apple menu  and choose **Lock Screen**. Keep your account signed in. Wait five seconds, then unlock your Mac. Wait for standby without touching the remote. Hold Voice once. When connected, say “用计算器算九乘八” (multiply nine by eight in Calculator). Release, check for **72** and press Home to quit. Connecting can use your voice allowance.

<a name="read-aloud"></a>
## Try two turns

These Mandarin prompts come from the 0.2.4 RC003 test. Stay by the screen the first time. The test uses Skydive voice allowance.

1. Hold Voice. Wait for the native cue to finish and confirm that Skydive is listening. Say **“请只回答这句话，今天天气很好，适合去公园散步，记得带一瓶水。”** Release. Listen for the sentence about taking a walk and bringing water. Wait five seconds. It should play once.
2. Tap Menu to hear it again. Midway through playback, hold Voice. The old audio should stop immediately. Once Skydive is listening, say **“请只回答，熊猫喜欢吃竹子。”** Release. Listen for the sentence about pandas eating bamboo. Press Home to quit.

In the test, the old caption disappeared when the next turn began. Skydive controls the visible bubble. HoldToTask clears the previous replay text when you press Voice again or quit.

## What you’ll hear

- **An answer or a question.** The reader waits for stable text. A flickering caption won’t trigger another automatic reading in the same turn. Menu can replay the in-memory reply even if the bubble has faded, for up to ten minutes from release while the same session remains active.
- **[Two rising notes](../assets/complete.wav).** A recognized completion message or calculation result can trigger this cue before speech. Try “用计算器算七乘八，告诉我结果” (multiply seven by eight in Calculator and tell me the result). Check for **56** yourself. A number shown only in Calculator won’t trigger the cue.
- **Silence.** The reader skips unclear, incomplete or potentially sensitive replies. It no longer repeats “需要你查看屏幕” (“Please check the screen”). You may still hear specific voice connection or pause notices.

The overlay reader processes only a verified Skydive window locally after release. It can miss or misread text. Replies over 12 detected lines or 480 characters are skipped. Speech uses a Mandarin voice. People nearby can hear it, and filters can miss private details. Untick **朗读 Skydive 回答和提问** to turn off speech and clear the overlay preference. Review approvals and consequential actions yourself. Menu only replays speech.

<a name="bridge-helper"></a>
## Set up the remote without F13–F15 keys

**Installer route.** Choose **Install & configure** after connecting the remote and selecting RC003 Pro. If all three keys already match, setup preserves the other bindings. If any of the three need remapping, setup replaces all bindings and disables the other ten buttons. It can also configure the bridge output and audio devices. Use the [installer’s Restore action](INSTALL.en.md#restore) for changes made through that interface.

**Source route.** The standalone Swift helper below handles button settings only. Use its own restore command only for changes made by that script.

Use the optional helper only with the signed **Open Voice Bridge 0.4.0** app and the **RC003 Pro** profile. **It replaces the entire custom button map.** If you want to keep other shortcuts, use an extended keyboard and [map the three keys manually](INSTALL.en.md#bridge). We tested backup and restore in memory only. We haven’t tested a full restore on a real device.

### Preview the mapping

In the bridge, select RC003 Pro and confirm that the voice output is BlackHole 2ch. Quit Skydive, HoldToTask and the bridge, including its menu bar app. If you used a different source folder, adjust the paths below. These two commands preview the settings and run an in-memory check without reading or changing your preferences.

```bash
swift "$HOME/HoldToTask/scripts/configure-bridge.swift"
swift "$HOME/HoldToTask/scripts/configure-bridge.swift" --self-test
```

### Apply and test

Continue only if you want Voice, Home and Menu mapped to F13, F14 and F15, with the ten other buttons disabled. The helper enables custom mapping and disables double-click toggling and the Mac Fn microphone shortcut. Pairing, audio output and login settings stay unchanged.

```bash
swift "$HOME/HoldToTask/scripts/configure-bridge.swift" --apply
```

Before making a change, the helper backs up the four affected settings to `~/Library/Application Support/HoldToTask/bridge-0.4.0-rc003.plist`. It stops if a backup already exists. If the configuration already matches, no new backup is created. Reopen the bridge, check the mapping and [test each button](INSTALL.en.md#permissions).

### Restore your previous settings

Keep the same bridge version and remote profile. Quit the bridge again, then run the command below. After a successful restore, the helper removes its backup. If you’ve changed the mapping or switches since setup, the helper refuses to overwrite them. Keep the backup and check your settings manually.

```bash
swift "$HOME/HoldToTask/scripts/configure-bridge.swift" --restore
```

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| The installer or controller is blocked | The ad hoc build lacks Developer ID signing and Apple notarization. Keep security protections enabled. Follow [Build from source](INSTALL.en.md#source). |
| A component is still missing | Reopen the installer, choose **Refresh**, then **Get missing tools** if needed. Approve one driver package at a time. Save your work before restarting. Reopen the image and check again. |
| The app is installed but the bridge is pending | Open the signed 0.4.0 bridge, select RC003 Pro and grant its own permissions. Return to setup, choose **Refresh**, then repeat **Install & configure**. Check that both BlackHole devices are available. |
| Holding Voice does nothing | Check Bluetooth and the bridge. If Skydive is closed, tap Menu to wake the remote. Close ChatGPT dialogs and keep holding while HoldToTask retries the launcher lookup for up to seven seconds. If voice still hasn’t connected after about 12 seconds, release, press Home and check the app. |
| The mouse opens Skydive but Voice doesn’t | Bring one ChatGPT window to the front. Close menus, floating panels and dialogs. Leave the button uncovered and release any mouse buttons or modifier keys. Confirm the running controller is 0.3.0. If it still fails, note the waveform menu status and ChatGPT version. |
| No response after unlocking | Release Voice, check that you are on your own desktop, and verify standby at login, permissions and the bridge. If you disabled voice control manually, turn it on again. See [Check recovery](#wake). |
| **正在自动恢复** (Recovering) | Release Voice. Wait for **遥控器监听已恢复** (Listener restored), then start a fresh hold. Recovery does not resend the earlier instruction. |
| **Paused** | Release and inspect the prompt. If you choose to continue, resume the microphone on the Mac. The optional **唤醒时恢复套餐内语音** setting allows one resume attempt during a fresh launch for recognized English weekly or five-hour notices showing 1–50% remaining. Resuming uses your allowance. |
| **Couldn’t start voice** | Press Home, check connectivity and try native Skydive voice directly before using the remote again. |
| No answer or replay | Check both read-aloud settings, the built-in speakers and Screen Recording. The system audio-only permission is insufficient. Retry the short panda example above. |
| Permissions stopped working after an upgrade | Choose **检查并申请控制权限…** (Check permissions). Verify Accessibility, Input Monitoring and Microphone for `~/Applications/HoldToTask.app`. For overlay reading, also check Screen Recording. Reopen the installed app. If an old entry remains, remove and re-add that app where macOS allows it. |

### Check the target without clicking it

If the menu shows **未核实唯一可点击的 Skydive 入口**, expand the sidebar. Run this command and switch back to ChatGPT within five seconds. Keep **Open Skydive** visible until the check finishes, then return to Terminal.

```bash
sleep 5 && "$HOME/Applications/HoldToTask.app/Contents/MacOS/HoldToTask" --click-check
```

**通过** means the button was stable and the point matched it during the check. **不可用** means you should check the foreground window, dialogs, obstructions and permissions. The check won’t move the pointer, click the button or launch voice. It can’t predict whether ChatGPT will respond. Terminal permissions may differ from those of the installed app.

## Return to normal audio

**DMG installation.** Press Home to quit Skydive. Open **Install HoldToTask.app** again. If you enabled **Standby at login**, turn it off before uninstalling. Use **Restore** for the [backups created during setup](INSTALL.en.md#restore). You can restore audio without rolling back the controller. Later manual changes may prevent restoration. Check your current microphone and speakers before a call. Restore leaves third-party components installed.

**Manual installation.**

Press Home and wait for Skydive to quit. Toggle **原生语音联调…** off or choose **关闭 HoldToTask** (Quit HoldToTask). In **System Settings → Sound**, restore your previous input and output. Check the microphone selected in meeting apps too.

With a source checkout, these commands disable standby at login and show the resulting setting. Adjust the source folder if needed. An already running controller keeps its current mode until you stop it.

```bash
bash "$HOME/HoldToTask/scripts/login-standby.sh" disable
bash "$HOME/HoldToTask/scripts/login-standby.sh" status
```

[Privacy and security](../SECURITY.md) · [Report a problem](../CONTRIBUTING.md)

**Further help in Chinese** · [Setup](INSTALL.zh-CN.md) · [Bridge key mapping](USAGE.zh-CN.md#bridge-helper) · [More diagnostics](USAGE.zh-CN.md#troubleshooting) · [Removal and rollback](USAGE.zh-CN.md#uninstall)
