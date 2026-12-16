<p align="center"><img src="docs/images/reflex.png" width="92" alt=""></p>
<h1 align="center">Reflex Studio</h1>
<p align="center"><b>A Mac assistant you can steer.</b><br>Filter launch issues, review the right files and record a decision across four Mac apps.</p>

<p align="center">
  <a href="https://github.com/harsheet35/reflex/releases/download/v0.3.0/Reflex-Studio-arm64.dmg"><b>Download for Mac ↓</b></a> &nbsp; · &nbsp;
  <a href="https://harsheet35.github.io/reflex/">Try the interactive demo</a> &nbsp; · &nbsp;
  <a href="https://harsheet35.github.io/reflex/#film">Watch the 34-second film</a>
</p>

<p align="center"><a href="https://harsheet35.github.io/reflex/#film"><img src="docs/media/preview.gif" width="850" alt="Reflex filters 18 issues in Zen, cancels an outdated selection in Finder and verifies two files in Preview and TextEdit."></a></p>

<p align="center">Apple Silicon · macOS 14+ · Voice on macOS 26+ · <a href="LICENSE">MIT</a> · <a href="https://github.com/harsheet35/reflex/releases/tag/v0.3.0">Preview release and checksum</a></p>

## Can we ship checkout today?

The [34-second film](https://harsheet35.github.io/reflex/#film) shows a launch review using real Mac apps and sample data. You choose the next step. Reflex checks the targets.

| App | What happened on the test Mac |
| --- | --- |
| **Zen** | Three named controls narrowed 18 issues to 12 mobile issues, 7 checkout issues and 2 blockers. |
| **Finder** | The selection changed after preview. Reflex canceled the three-file plan before it opened anything. |
| **Preview + TextEdit** | Reflex checked the revised pair, opened the launch brief and decision log, and verified both files in 1.071 seconds on this run. |
| **TextEdit** | Reflex appended the supplied decision and checked the exact text. Saving stayed with the user. |

[Try the interactive replay](https://harsheet35.github.io/reflex/) · [Open the sample tracker](https://harsheet35.github.io/reflex/orbit/) · [Download the sample files](https://harsheet35.github.io/reflex/orbit/Orbit-review.zip)

The film edits together separate local commands with scripted approvals. The timer covers opening and verifying the two files only. No model wrote the decision.

## Try Reflex

1. [Download the Mac preview](https://github.com/harsheet35/reflex/releases/download/v0.3.0/Reflex-Studio-arm64.dmg). Drag **Reflex Studio** into **Applications** and open it.
2. Choose **Preview a move** for an offline practice task. Change the destination to Done, confirm, then try **Preview undo**. No keys or permissions needed.
3. In **Setup**, enable Accessibility for the four-app workflow. Reopen Reflex. Press **Control + Option + Command + J** over Zen and choose **Agent**.

<img src="docs/images/command-bar.png" width="530" alt="Reflex floating command bar">

Open the sample tracker. Enter `Steps: click Mobile; click Checkout; click Blockers`. Choose **Take action**, then **Preview**. Check all three names before confirming. [Follow the remaining steps](https://harsheet35.github.io/reflex/#lab).

> [!IMPORTANT]
> This Apple Silicon preview is ad hoc signed and lacks Apple notarization. macOS may block it. Check the [checksum and installation notes](https://github.com/harsheet35/reflex/releases/tag/v0.3.0). Windows is unsupported.

## Reflex and Skydive

[OpenAI Skydive](https://openai.com/index/meet-skydive/) offers real-time interaction through ChatGPT. Reflex is an open-source option for running specific commands locally and choosing your model for other requests. We haven’t measured Reflex against Skydive on matched tasks.

**Take action** can send input immediately. Stop cancels pending steps. Earlier actions can remain in effect. Hosted models can receive screenshots and app data even in simulation. Review sharing before approving.

## What runs where?

Use on-device text recognition, reviewed sequences of named controls and verified Finder workflows without starting a model. Only supported workflows offer checked undo.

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

[Full guide](docs/GUIDE.md) · [Measurements and limits](docs/CAPABILITIES.md) · [Integration details](docs/FREEFALL.md)

## Credits and license

Reflex uses [Freefall](https://github.com/walidboulanouar/freefall) for underlying app control and model sessions.

Original Reflex code is available under the [MIT License](LICENSE). Freefall retains its [own MIT notice](ThirdParty/Freefall-LICENSE.txt). Other dependencies retain their respective licenses.
