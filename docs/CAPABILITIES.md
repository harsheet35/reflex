# Reflex Studio and Freefall

This comparison covers the macOS Studio build and the [Freefall revision linked into Reflex](https://github.com/walidboulanouar/freefall/tree/7709dd5). The capabilities below come from code and documentation. Only the separately described experiments measure behavior. An upstream feature counts as a Studio feature only when users can access it through Reflex.

| Job | Reflex Studio | Freefall |
| --- | --- | --- |
| Find a named control | Local Accessibility lookup, highlight, then optional confirmed press. Rechecks identity and context. | Supplies numbered Accessibility elements to its planner and checks targets before execution. Also has instant commands. |
| Find a visual target | Exact text highlights on device. Compact single-target previews for local Rana in Simulate and Guide. Full planner for other models and Take action. | Streams frames to the general planner and supports a separate pointer model. |
| Run a sequence | Up to six named presses after one review. Saved per-app requests and up to six tab, zoom or scroll steps with window checks. A general agent request can take multiple steps in one app. | General task queue, app switching, multiple steps, continuous observation and replanning. |
| Change Finder or TextEdit | Dedicated Finder view changes with checked restore, selected document batches, verified append to a supported text document. | General input actions, Accessibility reads and planner feedback. No equivalent dedicated receipt for these workflows identified. |
| Repeat a work setup | Named workspaces, saved searches, date resolution and clipboard checks. | Instant launch commands, task history and app notes. |
| Talk while working | On-device English dictation, one-minute voice guidance and optional spoken feedback on macOS 26+. A correction interrupts the pending session. | Push-to-talk, local Whisper option, multilingual input, spoken replies and experimental live audio and video. |
| Share a screen | App-scoped sessions and per-request hosted consent. Local control lookup uses no pixels. | App-only or display capture, excluded apps and display selection. |
| Control input | Simulate, Guide and app-targeted background actions. A named local press needs confirmation. | Dry-run, Guide, Background and opt-in Drive with real pointer control. |
| Choose a model | Nine Studio adapters, personal Keychain keys, optional price estimates. Jev is a separate board decision provider. | Additional OpenAI-compatible endpoints, ChatGPT through Codex, OpenAI Realtime, Gemini Live and Gemini Computer Use. |
| Connect external agents | Selection review MCP tool and optional upstream bridge. | Built-in observation, task and input MCP tools, CLI and server. |
| Inspect what happened | First result time, reported usage, workflow-specific readbacks and sandbox history. | Six-stage timing, session logs and replay. |
| Install | Apple Silicon disk image with bundled Python and optional permissions. Ad hoc signed. | Downloadable macOS app and permission walkthrough. |

## Studio 0.2 local checks

On one Mac, we opened Calculator and a disposable TextEdit document in the background. We captured one window per app and tested six exact labels selected after inspecting the screens. Neither system clicked in these apps.

| Request | Reflex local text recognition | Freefall first proposal |
| --- | --- | --- |
| Locate 7 | Hit, 113 ms | Hit, 5509 ms |
| Locate 8 | Hit, 46 ms | Hit, 5269 ms |
| Locate 5 | Hit, 46 ms | Hit, 5307 ms |
| Locate Helvetica | Hit, 102 ms | Miss, 10132 ms |
| Locate Bold | Hit, 95 ms | Miss, 10448 ms |
| Locate Quarterly notes | Hit, 94 ms | Hit, 10333 ms |

Reflex measured Apple Vision on the captured images. Freefall used the local Rana 9B model with normalized coordinates and resized JPEGs. Both exclude window capture. This small comparison favors exact text. Icons, paraphrases and general reasoning still need other paths. A separate live fixture lookup including capture took 562 ms. The first run with automatic compute selection took 47.5 seconds. We selected CPU processing for the release. A fresh machine may differ.

On the live invoice fixture, Reflex verified 4 of 4 named presses and a separate three-press sequence. Freefall targeted 3 of 4 correctly in simulation. We scored its first proposals without sending input. These tests do not measure autonomous task completion.

Use `Agent Steps: click First; click Second` with controls already visible in the same window. Review all names in **Take action**. Each press rechecks its target. A stopped or failed sequence may leave earlier presses in effect. Verify the result in the app.

## How to choose

For repeated file and workspace operations, use Reflex’s native commands. They expose the intended change before it happens and can check specific results. For open-ended multi-app tasks, live conversation or full pointer control, Freefall has broader coverage. Both products depend on the chosen model for general visual reasoning.

See [test protocols and limits](FREEFALL.md) for the controlled Mac comparison. These results do not establish completion rates for unattended workflows.

## Pixel-only Mac pilot

On December 16, 2026, both planners saw the same Calculator and TextEdit window captures from a Mac. TextEdit used a disposable rich-text document. The first ten prompts used captured frames. For the last two, we reopened the applications in the background and took fresh window captures. Each frame stayed fixed during inference. No Accessibility tables, real clicks or hosted services were involved.

Both systems used local Ollama with `abliterant/qwen3.5-rana:9b` and normalized coordinates. The comparison uses Freefall’s calibrated planner with the standard system prompt. Reflex used a short single-target prompt, one downscaled frame and a 16-token output limit. For explicit toolbar requests Reflex retained the top third at higher detail. This assumes a top toolbar. Other models, Take action, and complex instructions keep the full planner.

| Window | Reflex correct | Freefall correct | Reflex median | Freefall median |
| --- | ---: | ---: | ---: | ---: |
| Calculator | 6/6 | 6/6 | 1.97 s | 5.36 s |
| TextEdit | 5/6 | 2/6 | 2.85 s | 10.34 s |
| Both | 11/12 | 8/12 | 2.47 s | 7.97 s |

Time starts at text submission after frame delivery and ends at the first proposed command, including misses. Setup, model loading, capture, approval and execution are excluded. A hit requires a left click in the manually marked rectangle. The first six prompts informed tuning. Six new prompts used the same layouts, with 6/6 hits for Reflex and 4/6 for Freefall. Each system ran once per prompt in the final comparison. Both missed center alignment. This small sample measures pointing on two layouts, not general desktop reliability.

| Prompt | Reflex ms | Freefall ms | Reflex hit | Freefall hit |
| --- | ---: | ---: | --- | --- |
| Click the number 7 key | 2043 | 5311 | True | True |
| Click the underline button in the toolbar | 2851 | 10289 | True | False |
| Click the equals button | 1888 | 5351 | True | True |
| Click the font family menu in the toolbar | 2850 | 10276 | True | True |
| Click the plus button | 1853 | 5293 | True | True |
| Click the center alignment button in the toolbar | 2837 | 10769 | False | False |
| Click the number 2 key | 2148 | 5377 | True | True |
| Click the italic button in the toolbar | 2787 | 10115 | True | False |
| Click the percent button | 1868 | 5753 | True | True |
| Click the font size menu in the toolbar | 3664 | 11214 | True | True |
| Click the multiply key | 2076 | 5834 | True | True |
| Click the bold button in the toolbar | 3189 | 10390 | True | False |

### Run on your own captures

Start a local Ollama server with the model above and build Studio. Prepare a JSON array of cases. Each case names a trusted local image, bundle ID, prompt, original image size and target bounds in original pixels, ordered left, top, right, bottom. Adjust these example coordinates to your window.

```json
[{"path":"calculator.png","bundle":"com.apple.calculator","prompt":"Click the number 7 key","size":[460,816],"bounds":[20,374,116,470]}]
```

From the repo root, run `.build/brain/bin/python -I scripts/compare_vision.py cases.json`. The harness resizes each capture to a maximum edge of 1280 pixels and sends the same JPEG to both planners. Use `.build/brain/bin/python -I scripts/check_vision.py` for offline checks without a model.
