# HoldToTask for Skydive

**OpenAI just introduced [Skydive](https://openai.com/index/meet-skydive/). I gave it a Xiaomi remote.**

**[Download 0.3.0 for Apple silicon (.dmg)](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/download/v0.3.0/HoldToTask-0.3.0-arm64.dmg)** · [Installation guide](docs/INSTALL.en.md) · [Use and troubleshoot](docs/USAGE.en.md) · [简体中文](README.zh-CN.md)

The 0.3.0 installer sets up the controller, remote buttons and audio routing without a compiler or Terminal. Review the proposed changes before applying them.

> [!NOTE]
> This community build uses a local ad hoc signature. It has no Apple Developer ID signature or Apple notarization. If macOS blocks it, use the [source build instructions](docs/INSTALL.en.md#source) and leave macOS security protections enabled.

**Hold to talk. Let go to listen.** Your Mac can read Skydive’s answer aloud once per turn. Missed a detail? Tap Menu to replay it. Ready to jump in? Hold the voice button to interrupt.

You’re in the back row. The table on the projector is too small to read, and your Mac is up at the lectern. You have a Xiaomi Bluetooth Remote 2 Pro (RC003) in hand. Here’s how that might play out, translated from Mandarin.

> 🧑 **You hold the button**　“Which item on this slide costs the most?”
>
> 🔊 **You let go. Your Mac reads the answer**　“Venue rental, at 30% of the budget.”
>
> 🧑 **You**　“Highlight that row. Ask me which color to use first.”
>
> 🔊 **Mac**　“Would you like blue or green?”
>
> 🧑 **You**　“Blue. And make the text two points bigger.”

From the back row, you can see whether that did the trick. When HoldToTask recognizes a completion message, your Mac plays **two rising notes**. Press Home when you’re done. **Two falling notes** tell you Skydive has quit.

**HoldToTask for Skydive turns a Xiaomi remote into a walkie-talkie for your Mac.** Your voice goes straight to Skydive. Once your Mac has read the reply, it stays quiet until you ask for more.

**[Wake with one hold](docs/USAGE.en.md#wake)** · See **Control computer** at the top of your screen? Keep holding Voice. When HoldToTask recognizes the newly opened text box, it presses **Speak to Skydive** for you. Wait until Skydive is listening, then speak. If you enabled standby at login and the remote was ready before you locked your Mac, it returns to standby after you unlock.

## Step away from the keyboard. Stay in the loop.

| Feature | Experience |
| --- | --- |
| 🎙️ Push to talk | Wake Skydive and give voice commands |
| ✋ Release to work | Stop sending audio while keeping the conversation alive |
| 🔔 [Completion chime](assets/complete.wav) | Hear two rising notes when a completion reply is recognized |
| 🔊 Read-aloud | Hear a stable answer or question once per turn, including multi-line captions |
| ☰ Instant replay | Tap Menu to replay this turn’s reply. Hold Voice to interrupt |
| 🏠 [One-button exit](assets/exit.wav) | Quit Skydive and hear two falling notes |
| 🎙️ Wake with the sidebar closed | Hold the voice button. When HoldToTask finds the Show Sidebar button, it opens the sidebar, starts Skydive and closes the sidebar again when possible. |
| 🔄 Automatic recovery | Reconnect the button listener after a dropout. Keep holding while the controller looks for the Skydive button. |
| ⚡ Automatic standby | Opt in to restore standby at login and after unlocking |

No additional speech-to-text service. No API key required.

### ⭐ Enjoying this project?

If this saves you a trip back to the keyboard, [give HoldToTask a star on GitHub](https://github.com/lucianwongfm/HoldToTask-for-Skydive).

Development questions or suggestions? Email me anytime at **[lucianwongfm@gmail.com](mailto:lucianwongfm@gmail.com)**.

I’d love to hear what you’d like to do with your Mac from across the room.

---

### Tested with a Xiaomi RC003

In **0.2.5**, the remote returned to standby after we unlocked the Mac. With Skydive still running in the background and its window closed, one hold brought it back into voice mode. We asked for 6 × 13 and saw **78** in Calculator. Pressing Home quit Skydive.

In **0.2.4**, the Mac read each of two replies once. Holding Voice during a replay stopped playback and the previous caption disappeared. We used Mandarin commands for both tests. [Full field notes in Chinese](VERIFICATION.zh-CN.md)

> [!IMPORTANT]
> **Release to stop sending audio. Press Home to quit Skydive.** An open session can still use your allowance after you release the button or hear the completion cue. A completion chime reflects Skydive’s reply. Verify important results yourself. If you miss the exit cue, check the Dock. [OpenAI’s usage guide](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## Try it

Bring a single signed-in ChatGPT window to the front and leave the sidebar area clear. Enable [read-aloud and overlay recognition](docs/USAGE.en.md). The app uses a Mandarin system voice. The examples below give the English meaning first, followed by the Mandarin wording we tested.

1. **Listen.** Hold Voice until the native cue finishes and Skydive is listening. Ask Skydive to say only “It’s a lovely day for a walk in the park. Remember to bring water.” Release and listen.
   > 请只回答这句话，今天天气很好，适合去公园散步，记得带一瓶水。

2. **Replay and interrupt.** Tap Menu. Halfway through the replay, hold Voice. Once connected, ask Skydive to say only “Pandas like eating bamboo.” Release and listen for the new answer.
   > 请只回答，熊猫喜欢吃竹子。

3. **Quit.** Press Home and listen for the descending notes.

## Set up your Mac

You’ll need a Xiaomi RC003, built-in speakers and a Mac with Apple silicon. Sign in to [ChatGPT for Mac](https://chatgpt.com/download/), try Skydive’s native voice once and quit Skydive.

1. Mount the [disk image](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/download/v0.3.0/HoldToTask-0.3.0-arm64.dmg) and open **Install HoldToTask.app**. **Get missing tools** offers to download Open Voice Bridge 0.4.0 and any missing BlackHole 0.7.1 drivers from their publishers. After you approve the download, setup checks the file hashes and the bridge signature. It installs the bridge in `~/Applications`. Approve each driver separately in macOS Installer.
2. Pair the RC003 in Bluetooth settings. In the bridge, choose **RC003 Pro** and grant Bluetooth, Accessibility and Input Monitoring access.
3. Choose **Install & configure** and review the changes. It installs the controller in `~/Applications` and saves a private backup before replacing a verified 0.2.x copy. If you pair the remote or install drivers later, repeat this step. Matching settings stay in place.
4. Grant **HoldToTask** Accessibility, Input Monitoring and Microphone access. Allow Screen Recording only if you want the optional overlay reader. Test the buttons and audio in the [setup guide](docs/INSTALL.en.md), then choose **Native voice control** (原生语音联调…) in the waveform menu.

**Before applying changes**, check the two options. Bridge setup directs the remote’s audio to BlackHole **2ch**. Mac audio setup selects BlackHole **16ch** for input and built-in speakers for output, with both virtual devices at **48 kHz**. Other apps may follow the new default input. If your keys need remapping, the new map assigns Voice, Home and Menu to F13, F14 and F15 and disables the other ten buttons. You can [restore the app, audio and bridge settings separately](docs/INSTALL.en.md#restore) when backups are available.

[Upgrade or roll back](docs/INSTALL.en.md#upgrade) · [Release notes](https://github.com/lucianwongfm/HoldToTask-for-Skydive/releases/tag/v0.3.0)

**Keep the mouse still while waking Skydive.** Holding Voice may bring ChatGPT to the front. HoldToTask moves the pointer to the verified **Open Skydive** button and rechecks the window and button before sending a system mouse click. It clicks at most once per hold and skips the click if it can’t verify the target. It leaves the pointer in place.

**Privacy.** The reader skips uncertain or potentially sensitive captions without repeatedly asking you to look at the screen. Recognition and filtering can miss details. People nearby can hear your replies. Switch off **Read replies aloud** (朗读 Skydive 回答和提问) in shared spaces.

This independent project is distributed under the [MIT License](LICENSE). It is unaffiliated with OpenAI, Xiaomi, Open Voice Bridge or BlackHole.

[Contributing](CONTRIBUTING.md) · [Privacy and security](SECURITY.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)
