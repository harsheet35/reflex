# Reflex Studio guide

[Download and try your first command](../README.md)

Press **⌃⌥⌘J** in any Mac app. Type or dictate a command, review the target and change your mind before you commit.

<img src="images/command-bar.png" width="560" alt="Reflex command bar with a microphone, commands menu and close button">

**[Build plan and review decisions](PLAN.md)** · macOS 14+ · Voice on macOS 26+ · Local mode needs no keys

[Reflex and Freefall capability comparison](CAPABILITIES.md) · [Real-app vision measurements](CAPABILITIES.md#pixel-only-mac-pilot)

## Try the app agent

Reflex Studio brings Freefall's planner and overlay into the command bar. Choose Ollama, LM Studio or vLLM locally, or use OpenAI, Anthropic, Gemini, OpenRouter, DeepSeek or Vercel AI Gateway. Run these commands with Xcode 26+, Git and uv installed.

```sh
git submodule update --init ThirdParty/Freefall
./scripts/run.sh --studio
```

Close other Reflex builds first so the shortcut is available. In a disposable app window, press **⌃⌥⌘J**, type **Agent zoom in** and press Return. This shortcut needs no key or running model. **Simulate** starts app capture and previews commands without posting clicks or keys. **Guide me** shows targets. **Take action** allows immediate input in the app, with Freefall's risk checks. Use **Stop** to end capture and cancel pending work.

Try **Agent click Search button** over a window with a Search button. Reflex can locate named buttons and links through Accessibility without starting a model or capturing pixels. **Preview** shows what would happen in Simulate. **Guide me** highlights the target. In **Take action**, check the highlighted control and choose **Confirm press**. If the label is missing, use **Use vision** to switch explicitly.

For visual requests, enter a vision model ID from your chosen provider. Start the server for a local model. For a hosted model, open the gear, save a personal key to Keychain and optionally set input and output prices. **Review sharing** shows what will leave your Mac. **Share once** approves one request, which can include several screenshots and model calls. Even simulation can send data and incur charges.

For a fast local vision preview, choose Ollama and `abliterant/qwen3.5-rana:9b`. Try **Click the italic button in the toolbar** in Simulate or Guide. Choose **Use vision** when the panel offers local controls. The smaller vision request applies only to single-target previews with this model. Take action keeps the full planner.

Try **Steps: next tab; zoom in; scroll down** from the bookmark menu. Reflex checks the focused window between steps. Save a request to reuse it in that app. Reopening a saved request starts in Simulate.

Read [permissions, data flow and limitations](FREEFALL.md) before sharing real windows. The [disk image](https://github.com/harsheet35/reflex/releases/tag/v0.2.0) bundles its own Python runtime. Only source builds from `run.sh` need the adjacent `.build/brain` environment.

## Run without the planner

From a checkout on a Mac with Xcode 26 or newer, run

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./scripts/run.sh
```

The app loads its own temporary board in WebKit. Closing the session discards its contents. Finder, voice and model calls are opt-in. Local rules are the default. This script builds and opens an ad hoc signed development app in `.build/Reflex.app`. Rebuilding can require granting permissions again.

The macOS build links Freefall directly. The run and check scripts initialize its pinned Git submodule on first use. For raw SwiftPM commands, run `git submodule update --init ThirdParty/Freefall` first.

## Command bar

Reflex opens at the top of the screen. Drag the bar by its background. Press **Return** to preview, **Esc** to dismiss, or use **…** for Files, Routines, Sandbox and the Ollama switch. The mic starts and finishes a dictation. Partial text appears below the bar. Only the final transcript enters routing.

| Try | Result |
| --- | --- |
| Type Reviewed by Sam | Preview an append to the active TextEdit .txt file. |
| Use list view | Preview a Finder view change, confirm once and check the result. |
| Switch to Finder | Check the target and confirm with **⌘Return**. A brief message reports the result. |
| Show controls | List visible, uniquely named buttons in the current window. Choose one to highlight it. |
| Highlight Search | Point to a named control in the active window. Requires Accessibility. |
| Find report.pdf | Send the request to Quick Find. Choose a folder before the first search. |
| Start Coding | Review a saved workspace in Routines. |
| Replay Coding | Check the saved search again. |
| Move 42 to Review | Fill the sandbox command. Preview and approve on the board. |

### Native Freefall actions

Quit other Reflex builds, run `./scripts/run.sh --native` and allow **Reflex Native** in System Settings > Privacy & Security > Accessibility. This separate build leaves older app bundles in place.

In TextEdit, open a disposable saved .txt file and place the cursor at the end. Press **⌃⌥⌘J**, type **Type Reviewed by Sam**, then press **Return**. Review the filename and literal text. Choose **Insert text** or **Cancel**. Reflex verifies the edit in memory. TextEdit controls autosave. See [execution limits and tests](FREEFALL.md).

### Open a selection across apps

Quit other Reflex builds and run `./scripts/run.sh --workflows`. Grant Accessibility to **Reflex Workflows**. In Finder icon view, select up to five supported files, press **⌃⌥⌘J**, then type **Open selected files**. Review every filename, its app and the order. One approval covers the displayed list.

<img src="images/batch.png" width="560" alt="A single approval covering a PDF in Preview and text in TextEdit">

The singular command still requires one file. Unsupported items, ambiguous selection or changes before dispatch invalidate the batch. After approval, Reflex checks each file again before opening, then checks its active app and document path before continuing. **Stop opening** skips remaining files. A request already sent to macOS can finish. Previously opened windows stay open. The receipt measures elapsed time after the initial selection check.

### Agent requests and Freefall

[Optional MCP setup, tested scope and differences from Freefall](FREEFALL.md). Agent previews default to off.

### Open a document

Quit older Reflex builds to free the shortcut. Run `./scripts/run.sh --documents` and enable **Reflex Documents** in macOS Accessibility. Select one file in Finder icon view, press **⌃⌥⌘J**, and type **Open selected file**. Review the folder, filename and destination app before confirming. Alternatively, use **Find** and choose **Open in TextEdit** or **Open in Preview** on a Quick Find result.

<img src="images/document-preview.png" width="560" alt="Reflex asks to open Field notes.pdf in Preview">

Text files (`.txt`) open in TextEdit. PDFs, PNGs and JPEGs open in Preview. Reflex checks the selection or search results again, then asks macOS to open the file once. The receipt requires the destination app to be active, its focused document URL to resolve to the chosen path, and the file metadata to match. If verification fails, check the app before retrying. Esc can cancel a pending preview. Opening a document may add it to macOS Recents.

The check uses device, inode, creation and modification times, and size. It cannot guarantee unchanged contents or eliminate a race between checking and opening. Finder views that do not expose the selected URL require Quick Find.

To exercise both paths, set `REFLEX_DOCUMENT_FIXTURE` to the canonical path of a disposable folder with `Field notes.txt` and `Field notes.pdf`, then run `swift test --filter DocumentTests`. The test opens both documents and needs Accessibility for the test host.

### Change a Finder view

Quit earlier Reflex builds to free the shortcut. Run `./scripts/run.sh --actions` and enable **Reflex Actions** in macOS Accessibility. In a Finder window with the view buttons visible, press **⌃⌥⌘J**. Type **Use list view** or choose **…** and **Finder**. Icon, list, column and gallery are supported with English toolbar labels.

1. Check the Finder window title, original view and highlighted destination. Edit the command to change it, for example **Actually, gallery view**. Editing drops the previous approval.
2. Choose **Confirm view** or **⌘Return**. Reflex checks the frontmost app, focused window, title, selected view, button identity and position before sending a single Accessibility press. Finder can remember the view setting.
3. Reflex reads the selected view back. **Preview restore** checks the current state and prepares the previous view for a fresh confirmation. It is available while the receipt remains open.

<img src="images/view-preview.png" width="560" alt="Reflex previews a Finder change from Icon View to List View">

<img src="images/view-verified.png" width="560" alt="Reflex verifies List View and offers a restore preview">

**Esc** cancels pending work. Once Finder receives a press, Stop cannot retract it. Reflex checks the result without retrying the press. Accessibility checks and presses are separate operations. The window title is not a persistent folder identifier, and a matching selection cannot prove who changed it. This feature only targets Finder toolbar view controls. It never clicks coordinates, opens files or presses arbitrary buttons.

To exercise changes, stale approvals, cancellation and restore in a temporary folder, run `REFLEX_VIEW_TEST=1 swift test --filter ViewActionTests`. Keep Finder in front during the test. The test host needs Accessibility.

### Explore an unfamiliar window

Open a Finder window and press **⌃⌥⌘J**. Select the crosshair or type **Show controls**. Pick **Search**. The mint outline and label point to the button for up to a minute. Both let clicks pass through. You decide whether to click. Use the crosshair again for another hint, or **Esc** to dismiss. From another app, try **Switch to Finder** and choose **Switch & show controls** to combine the steps.

This guide reads button names and positions through macOS Accessibility. It takes no screenshots and makes no model calls. Grant access to the exact app you launched, such as **Reflex Routines** for `./scripts/run.sh --routines`. Apps with custom controls or inaccessible names may return few choices. The list is a snapshot. Reflex checks the window and selected element again, then removes the hint if the target moves or focus changes.

<img src="images/finder-guide.png" width="560" alt="Finder controls listed in Reflex under XCTest">

*Finder running under the desktop test. The test host supplies the folder icon.*

### Guide a sequence

Run `./scripts/run.sh --guide` for the separate **Reflex Guide** build. Quit older Reflex builds first so the shortcut is available. This build has its own Accessibility permission.

In Finder, try **Show Search then Share** with both toolbar buttons visible. Use **Next**, **Back**, **⌘Right** or **⌘Left**. Type **Actually, Search** and press **Return** or choose **Apply** to go back by name. To explore all listed buttons, pick one from **Show controls** instead. Follow-ups stay inside that list. Stop the guide before issuing unrelated commands.

<img src="images/guide-correction.png" width="560" alt="Correcting the first hint with Actually, Share">

<img src="images/guide-result.png" width="560" alt="The guide has moved to the Share button">

**Live voice** on macOS 26 listens on device for up to one minute. Pause between short commands such as **Next**, **Back**, **Again** and **Stop**. A partial Stop can end the guide. Other speech must be final. Typing or pressing the listening button turns off the microphone. **Stop** ends guidance and **Esc** closes the bar. A changed window or an invalid target ends the guide. Each hint expires after about a minute of inactivity.

Sequences accept up to 12 named buttons in one window. The guide points to each control. You click it yourself. To run the optional speech test with a generated English recording, use

```sh
say -o .build/guide11.aiff 'Next. [[slnc 1900]] Back. [[slnc 1900]] Stop.'
REFLEX_GUIDE_SPEECH="$PWD/.build/guide11.aiff" swift test --filter VoiceTests.testGuideVoiceTurns
```

### Local suggestions

Direct commands skip inference. By default, Reflex sends other requests to Ollama on this Mac (`127.0.0.1:11434`) for a suggestion. Only the command and classification instructions are sent. No screen, file listing or app inventory is attached. The board's provider settings are separate. Edit the request or press Stop to discard a pending suggestion.

<img src="images/suggestion.png" width="560" alt="A local suggestion to switch to Finder, with Edit and Preview controls">

For suggestions, run Ollama with `abliterant/qwen3.5-rana:9b` installed. Direct commands still work without Ollama. The model can suggest an app switch, highlight, file search, workspace start or replay. It cannot authorize a switch, copy a file path or perform arbitrary clicks. Test these suggestions with `REFLEX_COMMAND_TEST=1 swift test --filter CommandTests`.

## Routines

Run `./scripts/run.sh --routines` and press **⌃⌥⌘R**. This separate build uses its own workspace library. The default build includes the same commands under **⌃⌥⌘W**.

1. Create a workspace called **Coding** with two open apps. Choose **Save and review**, then **Back**.
2. Browse to a small folder or paste its absolute path. Type or dictate “Start my Coding workspace and find yesterday’s report” and choose **Preview**.
3. Pick a match if several appear. Review the file path and apps. **Start and copy path** starts the workspace and replaces the clipboard with the selected path after checking the result. **Back** discards the preview. Stop cannot recall launches already sent to macOS.

### Save a routine

Choose **Save routine** in the file preview, then **Back**. Each workspace can remember one search. Use **Replay** on its card or type or dictate “Replay Coding” and preview it. **Review** on the workspace card still starts an apps-only preview.

Reflex stores the folder path and identity, filename or stem, optional parent folder and relative date in local preferences. Each replay resolves today or yesterday against your current calendar, searches again and requests fresh approval. It never saves a selected match or approval. If the folder moves or gets replaced, select the new folder, preview the command again and choose **Replace routine**.

To forget a search while keeping its apps, choose **Edit**, **Remove routine**, then **Save and review**.

Local rules recognize **Start** or **Launch**, a saved name, and an optional **and find** or **then find** clause. Try “Launch Coding then find report.txt in May” to narrow by immediate parent folder. Today and yesterday use local calendar days and file modification time. Search matches an exact filename or stem, skips hidden files and package contents, and stops after 10,000 entries.

Reflex checks the matches again before starting apps and before copying. If the matches change or another copy occurs during startup, Reflex skips copying. It never opens the matched file. These checks are separate from macOS launch and clipboard operations, so a change can still occur between checks.

Run `REFLEX_ROUTINE_TEST=1 swift test --filter WorkspaceTests` to exercise Finder and Calculator with temporary reports and a private pasteboard. This test can change the foreground app.

## Workspaces

Run `./scripts/run.sh --workspaces` to install a separate development build at `.build/Reflex Workspaces.app`. Existing builds keep their permissions. If another app owns the shortcut, choose **Workspaces** from the sandbox toolbar.

1. Open the apps you want to use together. Press **⌃⌥⌘W** and choose **Create workspace**. Name it, pick two to five apps, and choose the main app.
2. **Save and review** stores the group locally. Review which apps will open and which will stay running. **Start workspace** or **⌘Return** approves this run only.
3. Reflex requests background launches for missing companion apps, then brings the main app forward. Reopen the panel to see the result. Search by name and press Return when one workspace matches to preview it again.
4. Escape discards a preview or stops remaining steps. Apps already requested can still open. Reflex never quits apps or rearranges windows. Choose **Edit** to update or remove a group.

Workspaces use macOS Launch Services without Accessibility, a microphone or a model. The app saves workspace names, app names, bundle identifiers and paths in local preferences. Replay checks the paths, identifiers and running instances again. Review again after a change. If an app moves, remove it from the group and pick it again while running. An app can change between a check and dispatch, ignore a background launch request or take focus. A verified run means the apps were running and the main app was frontmost at readback. It makes no guarantee about individual windows or documents.

## Desktop

Run `./scripts/run.sh --desktop` to open a separate development build at `.build/Reflex Desktop.app`. This keeps earlier builds and their permission entries intact. If another app owns a shortcut, use the corresponding button on the board. To inspect another app, invoke the shortcut inside that app.

1. Open a Finder window with the Search button visible. Press **⌃⌥⌘K** and type **Show Search**. Grant Accessibility to Reflex Desktop when prompted and repeat the command. The outline lets clicks through and clears after about six seconds.
2. Type **Switch to Calculator** with Calculator already running. Return previews the switch. Check the app name, then confirm with the button or **⌘Return**. Look for a brief message confirming whether the original process came forward. Reflex requests activation through Launch Services. If the app quits during dispatch, macOS may reopen it. A new process counts as unverified.
3. Edit the command, start dictating, press Escape or leave the panel to discard a preview. A switch already sent to macOS cannot be recalled.

Desktop uses local rules for text and on-device English dictation. **Show** and **Highlight** look for an exact, case-insensitive Accessibility title or description on button-like controls in the focused window. Reflex never presses the control. Duplicate matches, missing labels and large trees can prevent a highlight. Scans stop at 600 nodes or a three-second budget checked between nodes. No screenshots or model calls are needed.

Run `REFLEX_DESKTOP_TEST=1 swift test --filter DesktopTests` with Accessibility enabled for the test host and Finder’s Search button visible. The opt-in test switches Finder windows using disposable files. Add `REFLEX_TIMINGS=1` to measure 30 local control lists and Search lookups. The timings exclude rendering and human input.

## Quick Find

Run `./scripts/run.sh --preview` instead of the regular launch command to keep an existing installation intact. The preview uses `.build/Reflex Quick Find.app` and its own permission entry. Run only one Quick Find build at a time. If another process owns the shortcut, open **Quick Find** from the board.

1. With Reflex running, press **⌃⌥⌘F**. Choose a small local folder. The panel remembers the folder for the session.
2. Type a filename and press Return, or click the mic and click it again to finish dictation. All file searches use local rules, even when a hosted model is selected for the board.
3. Review the paths. **Copy path** writes the selected path to your clipboard. **Reveal** asks Finder to select one file after checking the matches again. It requires Accessibility permission. Escape closes the panel. Switching focus clears pending results.
4. Finder verification requires two observations of the selected URL in the same focused window. Use icon view. Unsupported views can produce an unverified result. Once dispatched, a reveal cannot be recalled.

| Input | Search behavior |
|---|---|
| `report.txt` | Exact, case-sensitive filename |
| `Find report` | Case-insensitive filename or stem, including different extensions |
| `Find report in May` | Require the immediate parent folder to be named May |
| `Actually, April` | Keep the previous filename and change its parent filter |

Search skips hidden entries, package contents, aliases and symbolic links. It stops on enumeration errors or above 10,000 entries. The search does not read file contents. The grammar is intentionally limited. Filenames starting with command words can be interpreted as instructions.

To exercise the voice search fixture on macOS 26 with US English speech assets, run

```sh
mkdir -p .build
say -v Samantha -o .build/find.aiff "Find report in May"
REFLEX_FIND_SPEECH="$PWD/.build/find.aiff" swift test --filter VoiceTests.testFindByVoice
```

## Try a two-ticket move

1. In Sandbox, select **Tune microphone levels** and **Restore last session**, then choose **Review**. You can also type or say “Move 42 and 16 to Review”.
2. Click **Reverse rows**. Check that both titles stay highlighted. Choose **Done** under Change to, or say “Actually, Done”.
3. To leave a ticket behind, use the remove button on its preview row or say “Skip 42”. Check every title and destination before approving.
4. Click **Move 2 tickets** if you kept both. Open **Board history** to inspect the writes. Choose **Preview undo**, then **Confirm undo** to restore both.

Repeat the preview and click **Simulate edit to #42**. The board drops the entire pending approval. Stop or Escape cancels before dispatch. After dispatch, Reflex checks each ticket against its receipt. If only some match, Reflex names the verified and unverified tickets and disables undo.

See [M3 timings and failure cases](M3.md).

## Try voice and models

In Sandbox, hold **Hold to talk**, grant microphone access when prompted, and hold again if needed. Wait for “Listening on device”, say “Move forty two to review” and release. Check the preview. Hold again and say “Actually, Done”. Review the title and destination, then click **Confirm move**. Stop or Escape discards a pending command.

Voice uses Apple's on-device US English transcription on macOS 26+ with installed speech assets. Holding pauses pending work. The app displays partial text. Only a final transcript enters the typed command path. Capture times out after 20 seconds. Reflex does not save audio or transcripts to disk. You can also focus the microphone and press Space to start or finish dictation. The strip floats inside the board window. Finder remains a separate manual workflow.

Click **Local rules** to choose a provider.

- **Ollama** uses the loopback API. Start Ollama, select an installed local model by tag and try “Mark ticket 42 as finished”. The tested tag is `abliterant/qwen3.5-rana:9b`. Use a model supporting JSON schema output.
- **Jev** or **OpenAI** sends single-ticket commands or final transcripts that need a provider and static lane instructions to the selected provider. No board snapshot, file paths from Finder or raw audio are included. Use personal keys only. The app stores them in macOS Keychain under `Reflex.Jev` or `Reflex.OpenAI`. Remove entries with Keychain Access. No automatic provider fallback.
- Card selection, structured multi-ticket commands and “Skip” corrections run locally. With Ollama selected, exact commands and explicit alternatives use local rules first. For other requests the model proposes a lane. Reflex resolves a single numeric ticket ID locally, or reuses the pending ID for “Actually” corrections. Check the preview even when a model sounds certain. Canceling a request cannot guarantee cancellation of billing.

See [M2 test results](M2.md) for the six synthetic cases and limitations.

## Verify

```sh
./scripts/check.sh
# Optional live test brings Finder forward and cleans up its own temporary files.
REFLEX_FINDER_TEST=1 swift test --filter FinderTests
```

The [GitHub Actions template](github-actions.example.yml) is inactive. To enable it, place it in `.github/workflows/check.yml` with a workflow-authorized account.

Use Node 22+ for the independent board tests. The Swift tests exercise parsing, approval, stale replies, readback and a real WKWebView. The JavaScript tests exercise duplicate delivery, a lost acknowledgement, reordering, session isolation and rejected undo after intervening changes.

## Boundaries

- `Sources/ReflexCore` owns the command grammar and the lifetime of an approval.
- `Sources/Reflex` owns the native window, WebKit bridge and Finder adapter. Both workflows share a typed approval button. Each verifies its own result.
- `Sources/Reflex/Board` owns the sample data, the version check and the write ledger.

The Swift package exposes only ReflexCore and its tests on non-macOS hosts. Run `swift test` there. Windows and Linux desktop adapters and mobile clients remain future work.

The board has an atomic check-and-write operation. Ordinary Mac apps may provide much weaker guarantees. This is a development build. The roadmap describes future capabilities.


### Acknowledgments

The macOS app links [FreefallCore and FreefallClient](../ThirdParty/Freefall) for Finder and TextEdit actions. The document handoff in [DocumentOpen.swift](../Sources/Reflex/DocumentOpen.swift) also adapts AXNode attribute access and [Executor.performOpen](https://github.com/walidboulanouar/freefall/blob/2f7aa07bdc65e59bf2c5cd8bcf36132e975fa900/app/Sources/FreefallClient/Executor.swift#L474-L502). Copyright 2026 Freefall contributors. The [MIT notice](../ThirdParty/Freefall-LICENSE.txt) ships with the development app.
