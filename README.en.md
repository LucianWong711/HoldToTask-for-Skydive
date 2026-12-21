# HoldToTask for Skydive

**OpenAI just introduced [Skydive](https://openai.com/index/meet-skydive/). I gave it a Xiaomi remote.**

[中文](README.md) · [Setup guide in Chinese](docs/INSTALL.zh-CN.md) · [Troubleshooting in Chinese](docs/USAGE.zh-CN.md)

You walk to the back of the room to check the projector. The slide title is too small. Your Mac is up at the lectern. You stay right where you are.

Hold the voice button on your Xiaomi Bluetooth Remote 2 Pro (RC003) and wait for Skydive to start listening. Here’s an example, translated from Mandarin.

> 🧑 **You**　“Make the title two points bigger. Ask me whether to use blue or green.”
>
> 💻 **Your Mac reads the question aloud**　“Would you like blue or green?”
>
> 🧑 **You**　“Blue. Let me know when you’re done.”

Let go. Skydive keeps working. When HoldToTask recognizes a reply like “Task complete,” your Mac plays **two rising notes**.

From the back row, you can tell at a glance whether the title is big enough. Still too small? Hold the button and say, “A little bigger.” Happy with it? Press Home. **Two falling notes** tell you Skydive has quit.

**HoldToTask for Skydive turns a Xiaomi remote into a walkie-talkie for your Mac.**

Your voice goes straight to Skydive. With read-aloud enabled, your Mac can speak supported short questions in Mandarin. Missed one? Press Menu to hear it again while it’s still on screen.

## Step away from the keyboard. Stay in the loop.

| Feature | Experience |
| --- | --- |
| 🎙️ Push to talk | Wake Skydive and give voice commands |
| ✋ Release to work | Stop sending audio while keeping the conversation alive |
| 🔔 [Completion chime](assets/complete.wav) | Hear two rising notes when a completion reply is recognized |
| 🔊 Read-aloud | Hear supported questions from across the room |
| ☰ Instant replay | Press Menu to hear the current question again |
| 🏠 [One-button exit](assets/exit.wav) | Quit Skydive and hear two falling notes |
| 🎙️ Wake with the sidebar closed | Hold the voice button. When HoldToTask finds the Show Sidebar button, it opens the sidebar, starts Skydive and closes the sidebar again when possible. |
| 🔄 Automatic recovery | Reconnect the button listener after a dropout. Keep holding to retry if the Skydive button takes time to appear. |
| ⚡ Automatic standby | Have your remote ready when you log in |

No additional speech-to-text service. No API key required.

### ⭐ Enjoying this project?

If this saves you a trip back to the keyboard, [give HoldToTask a star on GitHub](https://github.com/LucianWong711/HoldToTask-for-Skydive).

Development questions or suggestions? Email me anytime at **[lucianwongfm@gmail.com](mailto:lucianwongfm@gmail.com)**.

I’d love to hear what you’d like to do with your Mac from across the room.

---

The slide is an example. On a real Mac, we tested the rising cue with Calculator and heard the Mandarin coffee-or-tea question read aloud and replayed. For replies drawn in Skydive’s overlay, enable the optional caption reader. A cue reports what Skydive said. Verify the result yourself.

> [!IMPORTANT]
> **Release to stop sending audio. Press Home to quit Skydive.** An open session can still use your allowance after you release the button or hear the completion cue. Stay at the screen for consequential steps. If you miss the exit cue, check the Dock. [OpenAI’s usage guide](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## Try it

1. Hold the voice button. Wait for the native cue and confirm that Skydive is listening. Say “用计算器算七乘八，告诉我结果” (multiply seven by eight in Calculator and tell me the result). Release. Look for **56** and listen for the rising notes.
2. Hold again and say “只问我一句，你想喝咖啡还是茶？等我回答” (ask whether I’d like coffee or tea and wait). Release. Press Menu while the question is visible to replay it.
3. Hold to reply, or press Home to quit and listen for the descending notes.

## Set up your Mac

Start with a Mac where native Skydive voice already works in the ChatGPT desktop app. You’ll need an RC003, Open Voice Bridge, both BlackHole 2ch and 16ch, built-in speakers, and Apple’s command line tools. See the [tested configuration](VERIFICATION.zh-CN.md) and [full installation guide](docs/INSTALL.zh-CN.md) in Chinese.

```bash
git clone https://github.com/LucianWong711/HoldToTask-for-Skydive.git "$HOME/HoldToTask" &&
cd "$HOME/HoldToTask" &&
bash scripts/build-app.sh
```

1. Install the resulting `dist/HoldToTask.app` under `~/Applications` before granting permissions. Map Voice, Home and Menu in the bridge to F13, F14 and F15 without modifiers.
2. Set the bridge output to BlackHole **2ch**. Set the Mac input to BlackHole **16ch** and both virtual devices to **48 kHz**. Choose the built-in speakers for output and alerts. Changing the input can affect other apps. Note the original device so you can restore it.
3. Use the waveform menu to preview both sounds with Skydive closed and voice control off. Grant Accessibility, Input Monitoring and Microphone access to HoldToTask. For overlay recognition, choose **识别独立字幕中的提问和完成提示…** and allow Screen Recording. Only the verified Skydive overlay is captured. Images and recognized captions stay in memory.
4. Test the buttons and audio as described in the setup guide, then choose **原生语音联调…**. The session can use your Skydive allowance. Keep each instruction short. Release and hold again for longer conversations.

This independent project is distributed under the [MIT License](LICENSE). It is unaffiliated with OpenAI, Xiaomi, Open Voice Bridge or BlackHole. [Third-party notices](THIRD_PARTY_NOTICES.md) · [Privacy and security](SECURITY.md)
