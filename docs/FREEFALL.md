# Agent requests and Freefall

## Reflex Studio

The [Mac download](https://github.com/harsheet35/reflex/releases/tag/v0.2.0) includes the Freefall runtime. The sample board is local. Use **Setup** to add permissions as needed.

* **Locate** reads a single visible app window with Apple Vision. It highlights one matching line. No model receives the image. Choose **Use model** explicitly to switch paths.
* **Live voice** listens locally for up to one minute on macOS 26. Try “Locate Search” or “Stop”. It only guides. The speaker button can read responses aloud. Turn it off around sensitive material.
* **Steps: click A; click B** previews named buttons or links already present in the window. In Take action, review the full list before confirming. Each press can change app state. Earlier steps may already have run when a later step stops.

Open **…** in the command bar over another app and choose **Agent**. You can also prefix a request with `Agent `. Check the app name, mode, model and text before starting. On macOS 26+, the microphone transcribes locally. Dictating a correction stops the current session and lets you review the replacement.

### What Share allows

* The local control route uses Accessibility alone. All vision modes use Screen Recording to capture the selected app's windows. Multiple windows can be visible. The planner can receive app pixels, Accessibility information and the task. Avoid sensitive windows. Use a trusted local model server. A server can log or forward its inputs.
* Studio runs a short-lived Freefall planner on a random loopback port. One session can connect using a random URL. The planner uses a local decider. Ollama, LM Studio and vLLM use ports 11434, 1234 and 8000 respectively. The local route receives no API key. The separate MCP integration below has different permissions.
* Simulate records input plans. Guide shows targets. Take action allows real app input, including clicks, typing, scrolling and shortcuts. It requires Accessibility and a working takeover monitor. Freefall may ask for confirmation on risky actions. A normal step can run immediately. Actions inside an app can affect other systems.
* Stop, closing the panel, task completion or switching apps ends the session. Escape works while the panel has focus. Global Escape depends on macOS event permissions. Stopping cannot reverse an action already sent. First result measures dispatch to the first executor response, excluding startup. A planner completion does not verify the resulting app state.

### Local control matching

Reflex first tries a local preview for commands such as “Click Search button”, “Press Save” and “Open the second report result”. The last example matches “second report result” or “report result 2” by name. It does not count rows. An adjacent field qualifier requires a matching non-password field on the same line. Duplicate targets, incomplete searches and missing labels stop the request. **Use vision** explicitly switches to the model route.

Each local press requires confirmation within 20 seconds. Reflex repeats the lookup, checks window, element identity, role, labels, identifier, position and enabled state, then sends one Accessibility press. A successful press only confirms macOS accepted the action. The app may change between validation and dispatch. The live test separately reads the fixture’s resulting state.

### Providers and costs

Exact tab, scroll and zoom commands run locally, including sequences of up to six steps. Requests outside local navigation and control matching use the selected planner. Reflex never escalates a local failure to a hosted provider. Choose a vision-capable model ID. A provider may also offer text-only models that reject images.

Studio stores each hosted key separately in macOS Keychain. After **Share once**, it passes only that provider’s key through a private stdin pipe. Approval applies to one app, instruction, model, provider and mode. Editing the request cancels pending approval. A single run may send several frames. Simulate and Guide also require approval for hosted planning. **Stop** cannot recall data already sent.

The gear accepts optional USD prices per million input and output tokens for each model. Completed runs use reported token counts. Missing usage, interrupted sessions or missing prices leave the corresponding totals unknown. Estimates exclude unreported usage, caching adjustments, retries without usage and provider fees. Check the provider invoice for actual charges.

### Reuse a request

The bookmark menu stores up to ten literal requests per app in local preferences. Anyone with access to those preferences can read them. Avoid secrets. Clear the list from the same menu.

Start with `Steps:` for one to six semicolon-separated actions. Use next tab, previous tab, zoom in, zoom out, scroll down or scroll up. Each goes through Freefall's instant command path. Multiple steps require Accessibility and a focused window. Reflex waits for a newer frame and checks window identity before continuing. It cannot verify which tab is active or whether a scroll moved the page. Other saved requests are interpreted again and may produce different actions.

### Background checks

```sh
REFLEX_BUILD_ONLY=1 ./scripts/run.sh --studio
swift test
node --test Tests/board.test.cjs
.build/brain/bin/python -I scripts/check_session.py
```

The protocol check uses generated JPEGs, a loopback fixture that streams a scripted response and synthetic command acknowledgments. It tests interruption, invalid session URLs and the six navigation actions across three local adapters. It checks six hosted adapters against fake endpoints, including authentication headers, image payloads and token receipts. It rejects missing consent and empty keys. It measures proposal latency only. It does not evaluate a real model, foreground apps or capture your desktop.

## Native integration

The macOS target links FreefallCore and FreefallClient from the pinned submodule. These actions run inside Reflex without Python, network calls, screenshots or a separate Freefall client.

* **Finder** retains the exact window, button and Freefall element snapshot at preview. On approval, Reflex checks the view and button again. Reflex passes a typed press command to Freefall's background executor with no coordinate mapping. Reflex blocks synthesized events and reads Finder's resulting view before offering restore.
* **TextEdit** accepts `Type` or `Insert` followed by one literal line of up to 120 characters. Reflex reads the focused .txt document's text into memory to check for edits. Freefall checks the target in dry-run mode. After approval, Reflex checks the same field, document URL, content and end position again. It sets AXSelectedText once through Freefall's AXNode and checks the full resulting value. The general executor can replace AXValue on fallback, so this path excludes that fallback.

Accessibility checks and writes are separate operations. A concurrent edit can still race dispatch. If verification fails, inspect the document before trying again. Reflex issues no save or undo command.

Run `REFLEX_NATIVE_TEST=1 swift test --filter NativeInputTests` with Accessibility for the test host. This opens a disposable .txt file in TextEdit, checks insertion and rejects reused and stale approvals. Close the test document afterward. Run `REFLEX_VIEW_TEST=1 swift test --filter ViewActionTests` for Finder.

## Optional Python integration

Reflex Workflows runs independently of Python. The optional scripts use uv, Python 3.12 and [Freefall at 7709dd5](https://github.com/walidboulanouar/freefall/tree/7709dd5c5a5d68bbaaaa2611b922a22fd5af9868). First launch downloads the pinned source and dependencies.

## Request a human review from an MCP client

1. Start Reflex Workflows, open the command bar and enable **Agent previews** under **…**. Close the bar. Keep Finder in front with one to five supported documents selected in icon view.
2. Set the MCP client's stdio command to the absolute path of `scripts/freefall.sh` with the single argument `mcp`. Ensure uv is on that client's PATH.
3. Call `reflex_review_selection` without arguments. Check the on-screen request and approve or cancel.

<img src="images/agent-request.png" width="560" alt="Agent request requiring human confirmation">

The tool posts a local macOS notification. It returns no paths, pixels or confirmation result. Any local process can request this preview while the setting is enabled. The label identifies an external request, not an authenticated caller. Reflex ignores requests when another command is open, Finder is inactive or the setting is off.

## Optional upstream capabilities

Use `scripts/freefall.sh mcp --include-freefall` only for trusted clients. It adds nine upstream tools, including observation, tasks, direct actions and mode changes. They use Freefall's own session, permissions, providers and safety rules. They do **not** pass through Reflex approval. A live Freefall session may send screen content to a provider and act on the desktop. A connected Freefall client is needed for live input.

The same wrapper exposes upstream `run`, `serve`, `bench`, `models` and `replay`. Check each subcommand with `--help`. These are separate processes. They do not turn the Reflex bar into a continuous screen agent.

## Reproduce the offline comparison

```sh
./scripts/freefall.sh plan "open selected files" "scroll down" "next tab" "zoom in"
```

This invokes Freefall's instant parser on a synthetic 1440 × 900 display. No screen capture, model or input injection occurs. The parser returns a literal open command for “open selected files”. Reflex instead enumerates the actual Finder selection for review. Freefall generates scroll, tab and zoom commands that Reflex does not execute natively. This checks parsing only. It says nothing about the full Freefall planner's success rate.

Local MCP discovery and the Reflex review request were tested separately. Live MCP actions, continuous audio, hosted screen streaming, arbitrary cross-app planning and comparative end-to-end performance remain unverified.

## Live Mac comparison

With the Studio environment installed, start a trusted local Ollama server with `abliterant/qwen3.5-rana:9b` available. Grant the test host Accessibility and Screen Recording access. Run the following from the repository root.

```sh
.build/brain/bin/python -I scripts/compare_live.py
```

The script builds Freefall’s sample app as a nonactivating accessory window. Each prompt goes to the pinned Freefall client in app-only dry-run mode with live pixels, Accessibility tables, a local decider and calibrated coordinates. The test checks the first press against the expected element ID or the first click against the live control bounds. It then invokes Reflex’s local matcher and press function on that window and reads back the resulting text. The fixture closes after the test. Only the fixture receives presses.

On 2026-12-16, the paired run on macOS with Freefall 7709dd5 produced these timings in milliseconds. These are the final run after allowing time for Freefall to publish its task receipts.

| Prompt | Reflex lookup | Reflex through readback | Freefall first command | Freefall target |
| --- | ---: | ---: | ---: | --- |
| Click the Search button next to the invoice field | 13.6 | 117.0 | 7642 | Search |
| Click the second invoice result | 19.8 | 62.9 | 6526 | Second result |
| Select the first invoice result | 70.1 | 154.5 | 6821 | First result |
| Open the third invoice result | 53.3 | 116.7 | 53 | Tried to open “third invoice result” as an app or path |

The test excludes setup, user confirmation and panel rendering. Reflex timings cover request parsing and Accessibility lookup. Readback times also include revalidation, a real press and polling for the expected label. Freefall timings cover text submission through its first simulated command or error. These measurements describe four commands on one UI with known labels. They do not measure general visual reasoning, full desktop task completion or the speed of either packaged interface.

## Local grounding pilot

The latest light-mode rerun scored 3/4 for Reflex, 0/4 for stock Freefall and 3/4 for Freefall configured with the same coordinate system. Each scored 3/3 on navigation. Reflex now routes ordinal requests like “Open the third invoice result” to the visual planner. It proposed (168, 367), nine pixels above the target. Both Freefall configurations proposed an app launch. The three correct Reflex proposals took 7.51, 7.94 and 7.71 seconds. The calibrated control varied between runs, so the original one-hit lead did not hold.

### Original run

On 2026-12-16, we compared the pinned Freefall server (7709dd5) and the Reflex session wrapper with the same Ollama model, `abliterant/qwen3.5-rana:9b`, and local decider. The fixture shows an invoice search box, three results and a Send button. Each request starts a fresh dry-run session. Timing starts at text submission and ends at the first proposed command, with a 16-second deadline. The harness never dispatches input.

| First proposal | Reflex light | Freefall light | Reflex dark | Freefall dark | Freefall light with norm1000 |
| --- | --- | --- | --- | --- | --- |
| Search button | hit | timeout | hit | timeout | hit |
| Second result | hit | miss | hit | miss | miss |
| First result | hit | miss | hit | miss | hit |
| Open third result | miss | miss | miss | miss | miss |
| Scroll down, next tab, zoom in | 3/3 | 3/3 | 3/3 | 3/3 | 3/3 |

Reflex returned its three correct light-mode clicks in 6.87, 6.89 and 7.08 seconds. Both systems parsed “Open the third invoice result” as an app or folder launch. The three navigation commands took 1 to 2 ms with Freefall's shared instant parser.

The original Reflex and Freefall configurations both timed out on Search. The model repeatedly returned x=872 on an 840-pixel image. We changed the Reflex default for this exact model to Freefall's built-in `norm1000` coordinate mode. The comparison above includes that change. The calibrated Freefall column tests the same setting directly. This was a diagnostic on one layout used during tuning. Repeated light and dark renders share geometry. One run per prompt cannot establish superiority, real click success, or end-to-end speed.

To reproduce, start a local Ollama server with the model installed. From the repository root, use the Studio Python environment created by the build. The script reads only the generated fixture image.

```sh
swift build --package-path ThirdParty/Freefall/app --product FixtureApp
fixture=ThirdParty/Freefall/app/.build/debug/FixtureApp
"$fixture" --render "$PWD/.build/fixture.png"
"$fixture" --render "$PWD/.build/fixture-dark.png" --dark
.build/brain/bin/python -I scripts/compare_grounding.py
.build/brain/bin/python -I scripts/compare_grounding.py --dark
.build/brain/bin/python -I scripts/compare_grounding.py --calibrated
```
