# Reflex

A Mac assistant you can redirect before it acts. Preview one to three ticket moves on a local board or find a file and verify what Finder selected.

**[Build plan and review decisions](docs/PLAN.md)** · macOS 14+ · Voice on macOS 26+ · Local mode needs no keys

## Run

From a checkout on a Mac with Xcode 26 or newer, run

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./scripts/run.sh
```

The app loads its own temporary board in WebKit. Closing the session discards its contents. Finder, voice and model calls are opt-in. Local rules are the default. This script builds and opens an ad hoc signed development app in `.build/Reflex.app`. Rebuilding can require granting permissions again.

## Try a two-ticket move

1. In Sandbox, select **Tune microphone levels** and **Restore last session**, then choose **Review**. You can also type or say “Move 42 and 16 to Review”.
2. Click **Reverse rows**. Check that both titles stay highlighted. Choose **Done** under Change to, or say “Actually, Done”.
3. To leave a ticket behind, use the remove button on its preview row or say “Skip 42”. Check every title and destination before approving.
4. Click **Move 2 tickets** if you kept both. Open **Board history** to inspect the writes. Choose **Preview undo**, then **Confirm undo** to restore both.

Repeat the preview and click **Simulate edit to #42**. The board drops the entire pending approval. Stop or Escape cancels before dispatch. After dispatch, Reflex checks each ticket against its receipt. If only some match, Reflex names the verified and unverified tickets and disables undo.

See [M3 timings and failure cases](docs/M3.md).

## Try voice and models

In Sandbox, hold **Hold to talk**, grant microphone access when prompted, and hold again if needed. Wait for “Listening on device”, say “Move forty two to review” and release. Check the preview. Hold again and say “Actually, Done”. Review the title and destination, then click **Confirm move**. Stop or Escape discards a pending command.

Voice uses Apple's on-device US English transcription on macOS 26+ with installed speech assets. Holding pauses pending work. The app displays partial text. Only a final transcript enters the typed command path. Capture times out after 20 seconds. Reflex does not save audio or transcripts to disk. You can also focus the microphone and press Space to start or finish dictation. The strip floats inside the board window. Finder remains a separate manual workflow.

Click **Local rules** to choose a provider.

- **Ollama** uses the loopback API. Start Ollama, select an installed local model by tag and try “Mark ticket 42 as finished”. The tested tag is `abliterant/qwen3.5-rana:9b`. Use a model supporting JSON schema output.
- **Jev** or **OpenAI** sends single-ticket commands or final transcripts that need a provider and static lane instructions to the selected provider. No board snapshot, file paths from Finder or raw audio are included. Use personal keys only. The app stores them in macOS Keychain under `Reflex.Jev` or `Reflex.OpenAI`. Remove entries with Keychain Access. No automatic provider fallback.
- Card selection, structured multi-ticket commands and “Skip” corrections run locally. With Ollama selected, exact commands and explicit alternatives use local rules first. For other requests the model proposes a lane. Reflex resolves a single numeric ticket ID locally, or reuses the pending ID for “Actually” corrections. Check the preview even when a model sounds certain. Canceling a request cannot guarantee cancellation of billing.

See [M2 test results](docs/M2.md) for the six synthetic cases and limitations.

## Try Finder

1. In a small test folder, create `April/report.txt` and `May/report.txt`. Use Finder icon view.
2. Switch to **Finder**, choose that folder, type `report.txt` and click **Preview**.
3. Review both full paths. Click **Reveal** beside the May file. Selection verification requires Accessibility access for the launching process. If prompted, grant access only if you trust that process and preview again.
4. Check Finder, then return to Reflex to see the result. Try switching windows before approval or replacing a previewed file. Both should invalidate the preview.

Search uses exact, case-sensitive filenames. It skips hidden files, package contents, aliases and symbolic links. Searches stop above 10,000 entries or on enumeration errors. Use small local folders.

Reflex rescans before dispatch, comparing paths, device numbers, inodes and creation times. It checks the active window and permission, then asks Finder to select one file. Two observations of the selected file URL in the same focused Finder window must agree with the approved file. Views without this information report an unverified result. Finder can change between observations. Stop works before dispatch. Reflex cannot retract a reveal already sent to Finder.

## Verify

```sh
./scripts/check.sh
# Optional live test brings Finder forward and cleans up its own temporary files.
REFLEX_FINDER_TEST=1 swift test --filter FinderTests
```

The [GitHub Actions template](docs/github-actions.example.yml) is inactive. To enable it, place it in `.github/workflows/check.yml` with a workflow-authorized account.

Use Node 22+ for the independent board tests. The Swift tests exercise parsing, approval, stale replies, readback and a real WKWebView. The JavaScript tests exercise duplicate delivery, a lost acknowledgement, reordering, session isolation and rejected undo after intervening changes.

## Boundaries

- `Sources/ReflexCore` owns the command grammar and the lifetime of an approval.
- `Sources/Reflex` owns the native window, WebKit bridge and Finder adapter. Both workflows share a typed approval button. Each verifies its own result.
- `Sources/Reflex/Board` owns the sample data, the version check and the write ledger.

The Swift package exposes only ReflexCore and its tests on non-macOS hosts. Run `swift test` there. Windows and Linux desktop adapters and mobile clients remain future work.

The board has an atomic check-and-write operation. Ordinary Mac apps may provide much weaker guarantees. This is a development build. The roadmap describes future capabilities.
