<p align="center"><img src="docs/images/reflex.png" width="92" alt=""></p>
<h1 align="center">Reflex Studio</h1>
<p align="center"><b>A Mac assistant you can steer.</b><br>Point out a button, guide a task or change your mind before a move.</p>

<p align="center">
  <a href="https://github.com/harsheet35/reflex/releases/download/v0.3.0/Reflex-Studio-arm64.dmg"><b>Download for Mac ↓</b></a> &nbsp; · &nbsp;
  <a href="https://harsheet35.github.io/reflex/">Try the interactive demo</a> &nbsp; · &nbsp;
  <a href="https://harsheet35.github.io/reflex/#film">Watch the 34-second film</a>
</p>

<p align="center"><a href="https://harsheet35.github.io/reflex/#film"><img src="docs/media/preview.gif" width="850" alt="Reflex previews a ticket move to Review. The user changes the destination to Done, confirms once, then undoes the move."></a></p>

<p align="center">Apple Silicon · macOS 14+ · Voice on macOS 26+ · <a href="LICENSE">MIT</a> · <a href="https://github.com/harsheet35/reflex/releases/tag/v0.3.0">Preview release and checksum</a></p>

## Start with a change of plan

1. Open the disk image and drag **Reflex Studio** into **Applications**. Open it there.
2. Choose **Preview a move**. Ticket #42 is still in Inbox. The sample board shows where it would land in Review.
3. Choose **Done** instead. The history still shows zero writes.
4. Choose **Confirm move**. Reflex checks the result. Choose **Preview undo** to review the return trip.

No account, permissions, API key or model needed for the sample. The desktop app currently supports macOS only.

> [!IMPORTANT]
> This preview is ad hoc signed and lacks Apple notarization. macOS may block it. Check the [SHA-256 and installation notes](https://github.com/harsheet35/reflex/releases/tag/v0.3.0) before opening. Keep Gatekeeper enabled.

## Try it in another app

Open Calculator with one window. Press **Control + Option + Command + J**. Type `Locate 7`, press Return and choose **Highlight**. Reflex reads the window locally and marks the digit without pressing it.

<img src="docs/images/command-bar.png" width="530" alt="Reflex floating command bar">

| What you want | What to do |
| --- | --- |
| See where to click | Type `Agent click Search button` in an app with that button. Pick **Guide me**, then **Preview**. |
| Talk instead | In the Agent panel, choose **Live voice**. Say “Locate Search” and then “Stop”. The speaker button turns replies on. |
| Try a model | Choose **Agent** and enter a visual request. Pick a provider and model. Start with **Simulate**. [Model setup](docs/GUIDE.md) |
| Stop | Press **Esc** or choose **Stop**. Actions already sent may finish. |

**Setup** on the sample board shows optional permissions. Screen Recording enables window reading. Accessibility enables named controls. Microphone enables voice. Reopen Reflex after changing access. Quit older Reflex builds if the shortcut is busy.

**Take action** can send input immediately. Hosted models can receive screenshots and app data even in simulation. Review sharing before approving. Provider charges may apply.

## How fast can it pick a target?

We ran the same local Rana 9B model on twelve Calculator and TextEdit prompts. Reflex used a compact single-target prompt and reduced image size. Freefall used its calibrated planner. Both received the same source captures.

| First proposed target | Reflex Studio | Freefall |
| --- | ---: | ---: |
| Median time, misses included | **2.47 s** | 7.97 s |
| Calculator hits | 6/6 | 6/6 |
| TextEdit hits | 5/6 | 2/6 |

One run per prompt. Six prompts informed tuning. Both missed center alignment. These are proposal times, excluding capture, confirmation and execution. The [full results](docs/CAPABILITIES.md) include every miss, the model settings and reproduction steps.

## What runs where?

Reflex links [Freefall](https://github.com/walidboulanouar/freefall) for app control and model sessions. It adds an on-device text finder, reviewed sequences of named controls, verified Finder workflows and a sandbox for practicing corrections. Only supported workflows offer checked undo.

| Run locally | Bring a hosted model |
| --- | --- |
| Built-in rules, Apple Vision and Accessibility | OpenAI, Anthropic, Gemini |
| Ollama, LM Studio, vLLM | OpenRouter, DeepSeek, Vercel AI Gateway |

## Build from source

Install Xcode 26+, Git and uv.

```sh
git clone --recurse-submodules https://github.com/harsheet35/reflex.git
cd reflex
./scripts/run.sh --studio
```

[Full guide](docs/GUIDE.md) · [Measurements and limits](docs/CAPABILITIES.md) · [Freefall integration](docs/FREEFALL.md) · [Freefall license](ThirdParty/Freefall-LICENSE.txt)

## License

Original Reflex code is available under the [MIT License](LICENSE). Freefall retains its [own MIT notice](ThirdParty/Freefall-LICENSE.txt). Other dependencies retain their respective licenses.
