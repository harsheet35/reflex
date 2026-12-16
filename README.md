# Reflex Studio

Find a button, highlight text or preview a task on your Mac. Start with a sample board, then use the same command bar in your apps.

**[Download Reflex Studio for Apple Silicon](https://github.com/harsheet35/reflex/releases/download/v0.2.0/Reflex-Studio-arm64.dmg)** · [Release notes and checksum](https://github.com/harsheet35/reflex/releases/tag/v0.2.0)

macOS 14+ on an M-series Mac. Voice needs macOS 26+. The sample board runs offline. No account, terminal, model or permissions required.

<img src="docs/images/welcome.png" width="455" alt="Reflex opens with Preview a move and optional permissions below.">

## Try your first move

1. Open the downloaded disk image. Drag **Reflex Studio** into **Applications** and open it there.
2. Choose **Preview a move**. Ticket **#42** stays in Inbox while you review its new destination.
3. Press **Esc** to cancel, or choose **Confirm move** and then **Preview undo**. Only the sample board changes.

**Mac blocked the app?** This preview has an ad hoc signature and lacks Apple notarization. Only proceed if you trust the download. Check the SHA-256 in the release notes. After trying to open the app, go to **System Settings > Privacy & Security > Open Anyway**. Keep Gatekeeper enabled.

## Try it in another app

Open Calculator with one window. Press **Control + Option + Command + J**. Type `Agent locate 7`, press Return and choose **Highlight**. Reflex reads the window locally and marks the digit without pressing it.

<img src="docs/images/command-bar.png" width="530" alt="Reflex floating command bar">

| What you want | What to do |
| --- | --- |
| See where to click | Type `Agent click Search button` in an app with that button. Pick **Guide me**, then **Preview**. |
| Talk instead | In the Agent panel, choose **Live voice**. Say “Locate Search” and then “Stop”. The speaker button turns replies on. |
| Try a model | Enter a visual request. Pick a provider and model. Start with **Simulate**. [Model setup](docs/GUIDE.md) |
| Stop | Press **Esc** or choose **Stop**. Actions already sent may finish. |

**Setup** on the sample board shows optional permissions. Screen Recording enables window reading. Accessibility enables named controls. Microphone enables voice. Reopen Reflex after changing access. Quit older Reflex builds if the shortcut is busy.

**Take action** can send input immediately. Hosted models can receive screenshots and app data even in simulation. Review sharing before approving. Provider charges may apply.

## Build from source

Install Xcode 26+, Git and uv. Use the Studio branch for the current app.

```sh
git clone --branch reflex-studio --recurse-submodules https://github.com/harsheet35/reflex.git
cd reflex
./scripts/run.sh --studio
```

[Full guide](docs/GUIDE.md) · [Measurements and limits](docs/CAPABILITIES.md) · [Freefall integration](docs/FREEFALL.md) · [Freefall license](ThirdParty/Freefall-LICENSE.txt)

## License

Original Reflex code is available under the [MIT License](LICENSE). Freefall retains its [own MIT notice](ThirdParty/Freefall-LICENSE.txt). Other dependencies retain their respective licenses.
