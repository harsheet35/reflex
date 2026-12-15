# Reflex

A Mac assistant you can redirect before it acts. Preview a ticket move on a local board or find a file and verify what Finder selected.

**[Build plan and review decisions](docs/PLAN.md)** · macOS 14+ · Swift 6 · No API keys

## Run

From a checkout on a Mac with full Xcode 16 or newer:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift run Reflex
```

The app loads its own temporary board in WebKit. Closing the session discards its contents. Finder is opt-in. Neither workflow captures the screen, uses a microphone or calls a model.

## Try Finder

1. In a small test folder, create `April/report.txt` and `May/report.txt`. Use Finder icon view.
2. Switch to **Finder**, choose that folder, type `report.txt` and click **Preview**.
3. Review both full paths. Click **Reveal** beside the May file. Selection verification requires Accessibility access for the launching process. If prompted, grant access only if you trust that process and preview again.
4. Check Finder, then return to Reflex to see the result. Try switching windows before approval or replacing a previewed file. Both should invalidate the preview.

Search uses exact, case-sensitive filenames. It skips hidden files, package contents, aliases and symbolic links. Searches stop above 10,000 entries or on enumeration errors. Use small local folders.

Reflex rescans before dispatch, comparing paths, device numbers, inodes and creation times. It checks the active window and permission, then asks Finder to select one file. Two observations of the selected file URL in the same focused Finder window must agree with the approved file. Views without this information report an unverified result. Finder can change between observations. Stop works before dispatch. Reflex cannot retract a reveal already sent to Finder.

## Try a correction

1. Type `Move #42 to Review` and press Return, or click the example.
2. Click **Reverse rows**. The selected ticket stays highlighted by ID.
3. Click **Actually, Done**. Only the revised move is available for confirmation.
4. Click **Confirm move**. Inspect the single write in board history.
5. Click **Preview undo**, review the inverse and confirm it.

Try the same preview again, then click **Simulate edit to #42** before confirmation. The board rejects the outdated version. Stop or Escape cancels a pending proposal. Once a move is dispatched, Reflex checks the result. It cannot promise cancellation after dispatch.

The command grammar is deliberately small. Use `Move #<number> to <Inbox|Review|Done>` or `Actually, <lane>` while correcting a move. There is no free-form language parser in this milestone.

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
