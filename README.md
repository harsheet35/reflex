# Reflex

A Mac assistant you can redirect before it acts. The first build is a local, text-driven test board for exploring what happens when instructions or records change.

**[Build plan and review decisions](docs/PLAN.md)** · macOS 14+ · Swift 6 · No API keys

## Run

From a checkout on a Mac with full Xcode 16 or newer:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift run Reflex
```

The app loads its own temporary board in WebKit. Closing the session discards its contents. It does not operate other applications, capture the screen, use a microphone or call a model.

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
```

The [GitHub Actions template](docs/github-actions.example.yml) is inactive. To enable it, place it in `.github/workflows/check.yml` with a workflow-authorized account.

Use Node 22+ for the independent board tests. The Swift tests exercise parsing, approval, stale replies, readback and a real WKWebView. The JavaScript tests exercise duplicate delivery, a lost acknowledgement, reordering, session isolation and rejected undo after intervening changes.

## Boundaries

- `Sources/ReflexCore` owns the command grammar and the lifetime of an approval.
- `Sources/Reflex` owns the native window and WebKit bridge.
- `Sources/Reflex/Board` owns the sample data, the version check and the write ledger.

The board has an atomic check-and-write operation. Ordinary Mac apps may provide much weaker guarantees. This is a development build. The roadmap describes future capabilities.
