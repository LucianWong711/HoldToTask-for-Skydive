# Using HoldToTask for Skydive

[Project home](../README.en.md) · [Installation](INSTALL.en.md) · [中文使用指南](USAGE.zh-CN.md) · [Troubleshooting](#troubleshooting)

**Hold Voice to talk. Release to listen. Press Home when you’re done.** With read-aloud enabled, HoldToTask 0.2.4 reads a recognized answer or question once per turn. If you missed a word, tap Menu.

| RC003 button | What happens |
| --- | --- |
| **Voice** · microphone | Hold until Skydive is listening. Speak, pause for a second, then release. Skydive can keep working. Hold again to interrupt playback and start a new turn. |
| **Menu** · three lines | After releasing Voice, tap to replay the reply from this turn. You can also choose **重读本轮回复** (Replay this reply) in the waveform menu. |
| **Home** · house | Tap to stop playback and quit Skydive. Listen for [two falling notes](../assets/exit.wav) after it exits. |

> [!IMPORTANT]
> An open Skydive session can still use your allowance after you release Voice or hear a result. If you miss the exit sound, check the Dock and quit Skydive there if necessary. Closing HoldToTask alone can leave Skydive running.

## Get ready

Start with the [installation guide](INSTALL.en.md) if you haven’t paired the RC003, set up the bridge and both BlackHole devices, or installed the app. The waveform menu in the Mac menu bar uses Chinese labels.

1. Sign in to ChatGPT. Keep one main window open. You can leave the sidebar closed. HoldToTask looks for the Skydive button first. If necessary, it can open the sidebar once and try to close it again after triggering Skydive. A sidebar you opened stays open.
2. Choose **刷新环境检查** (Refresh checks). Confirm the bridge sends audio to **BlackHole 2ch**, the Mac input is **BlackHole 16ch**, and both use **48 kHz**. Select the built-in speakers and unmute them.
3. For replies in floating captions, select **识别独立字幕中的回答和提问…** (Recognize overlay replies) → **随语音控制开启** (Enable with voice control). Allow Screen Recording for the installed app. If macOS asks you to quit and reopen, do so and check the option again. A dash means the preference is saved for the next voice session.
4. Leave **检测遥控器按键** (Button test) if active. Choose **原生语音联调…** (Native voice control) → **启用联调** (Enable). If the menu already shows **遥控器待命** (Remote ready), skip this step. Check that **朗读 Skydive 回答和提问** (Read replies aloud) is ticked. Enabling the overlay reader also turns on speech.

## Try two turns

These Mandarin prompts were tested with an RC003. Stay by the screen the first time. The test uses Skydive voice allowance.

1. Hold Voice. Wait for the native cue to finish and confirm that Skydive is listening. Say **“请只回答这句话，今天天气很好，适合去公园散步，记得带一瓶水。”** Release. Listen for the sentence about taking a walk and bringing water. Wait five seconds. It should play once.
2. Tap Menu to hear it again. Midway through playback, hold Voice. The old audio should stop immediately. Once Skydive is listening, say **“请只回答，熊猫喜欢吃竹子。”** Release. Listen for the sentence about pandas eating bamboo. Press Home to quit.

In the test, the old caption disappeared when the next turn began. Skydive controls the visible bubble. HoldToTask clears the previous replay text when you press Voice again or quit.

## What you’ll hear

- **An answer or a question.** The reader waits for stable text. A flickering caption won’t trigger another automatic reading in the same turn. Menu can replay the in-memory reply even if the bubble has faded, for up to ten minutes from release while the same session remains active.
- **[Two rising notes](../assets/complete.wav).** A recognized completion message or calculation result can trigger this cue before speech. Try “用计算器算七乘八，告诉我结果” (multiply seven by eight in Calculator and tell me the result). Check for **56** yourself. A number shown only in Calculator won’t trigger the cue.
- **Silence.** The reader skips unclear, incomplete or potentially sensitive replies. It no longer repeats “需要你查看屏幕” (“Please check the screen”). You may still hear specific voice connection or pause notices.

The overlay reader processes only a verified Skydive window locally after release. It can miss or misread text. Replies over 12 detected lines or 480 characters are skipped. Speech uses a Mandarin voice. People nearby can hear it, and filters can miss private details. Untick **朗读 Skydive 回答和提问** to turn off speech and clear the overlay preference. Review approvals and consequential actions yourself. Menu only replays speech.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Holding Voice does nothing | Check Bluetooth and the bridge. If Skydive is closed, tap Menu to wake the remote. Close ChatGPT dialogs and keep holding while HoldToTask retries the launcher lookup for up to seven seconds. If voice still hasn’t connected after about 12 seconds, release, press Home and check the app. |
| **正在自动恢复** (Recovering) | Release Voice. Wait for **遥控器监听已恢复** (Listener restored), then start a fresh hold. Recovery does not resend the earlier instruction. |
| **Paused** | Release and inspect the prompt. If you choose to continue, resume the microphone on the Mac. The optional **唤醒时恢复套餐内语音** setting allows one resume attempt during a fresh launch for recognized English weekly or five-hour notices showing 1–50% remaining. Resuming uses your allowance. |
| **Couldn’t start voice** | Press Home, check connectivity and try native Skydive voice directly before using the remote again. |
| No answer or replay | Check both read-aloud settings, the built-in speakers and Screen Recording. The system audio-only permission is insufficient. Retry the short panda example above. |
| Permissions stopped working after an upgrade | Choose **检查并申请控制权限…** (Check permissions). Verify Accessibility, Input Monitoring and Microphone for `~/Applications/HoldToTask.app`. For overlay reading, also check Screen Recording. Reopen the installed app. If an old entry remains, remove and re-add that app where macOS allows it. |

## Return to normal audio

Press Home and wait for Skydive to quit. Toggle **原生语音联调…** off or choose **关闭 HoldToTask** (Quit HoldToTask). In **System Settings → Sound**, restore your previous input and output. Check the microphone selected in meeting apps too.

If you enabled standby at login, these commands disable it and show the resulting setting. Adjust the source folder if needed. An already running controller keeps its current mode until you stop it.

```bash
bash "$HOME/HoldToTask/scripts/login-standby.sh" disable
bash "$HOME/HoldToTask/scripts/login-standby.sh" status
```

**Further help in Chinese** · [Setup](INSTALL.zh-CN.md) · [Bridge key mapping](USAGE.zh-CN.md#bridge-helper) · [More diagnostics](USAGE.zh-CN.md#troubleshooting) · [Removal and rollback](USAGE.zh-CN.md#uninstall) · [Privacy](../SECURITY.md)
