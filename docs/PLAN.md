# Reflex build plan

Decision record · 15 December 2026

## Product decision

The launch user is a Mac developer who wants to direct a computer by voice while retaining control over what changes. The first public demonstration must establish three things in one take: a correction supersedes a pending action, the application can show what it changed, and a real Mac application responds to an approved request.

A local board provides reproducible failure cases. It is insufficient on its own for a desktop-control launch. The first real workflow will find a named report inside a user-selected test folder, reveal it in Finder and verify the selection. Two matching names must produce a choice. No renaming, uploading, deleting or moving user files.

## Review decisions

| Proposal | Challenge raised during review | Decision |
|---|---|---|
| Native issue board | Astra challenged a demo that checks only its own Swift state. | WebKit owns the records and receipts. Use a packaged page so no server or network permission is required. |
| Highlight each target for a fixed interval | Artificial waits hide real speed. | Neon and Astra converged on immediate previews, explicit approval and a single Escape. |
| Let the agent repair missing targets automatically | A similar label could point to a different record. | Pause, show the change and ask for a new approval. |
| Use the same undo implementation everywhere | Neon flagged that external apps lack the board's atomic version checks. | Expose undo only when the adapter can validate an inverse. |
| Launch with a model race and workflow learning | A broad demo is hard to reproduce. | Ship the control loop first. Add reuse and races after real integration and measurement. |

## Execution contract

The model can propose a typed action or ask a question. Only the host can authorize a write. Approval covers the displayed target, source state, destination and operation ID. Editing or stopping invalidates the pending revision. A callback for an old revision is discarded. Dispatch consumes approval once. Never resend a write just because a response went missing. Read back the effect against the expected record, then report verified, rejected or unresolved. A later change invalidates the inverse.

The sandbox currently proposes a single move using local rules. Its page verifies session, ID, version, title and lane synchronously. The bridge checks the receipt and resulting ticket. If it cannot establish the result it reports uncertainty. The board history tracks mutations only. It is not a complete attempt log.

## Milestones and gates

### M0 · Controlled text workflow (current)

- Preview, correct, stop, confirm and preview an inverse. Show the exact ticket and destination above timing data.
- Exercise late callbacks, duplicates, conflicting edits, repeated labels with distinct IDs in future fixtures, and changed row order.
- Gate: tests show no stale writes in the exercised schedules and a successful changed instruction produces exactly one write. Keep the negative cases paired with valid moves.

### M1 · Prove desktop feasibility first

- Test Finder on a disposable folder containing nested folders and duplicate report names. Resolve the approved file using its filesystem identity and a fresh accessibility observation. Determine which identity signals survive focus changes.
- Verify the actual selection. If identity cannot be established, report that limitation and stop. Request Accessibility only on opt-in. No blanket disk or screen access.
- Separate Finder capabilities from board-only assumptions. Define the smallest adapter interface that both implementations need.
- Gate: select the right report, refuse ambiguous selection, and stop on window change or missing permission. If AX cannot support verification, revise the workflow before investing in voice polish.

### M2 · Push-to-talk and model parity

- Add on-device speech where available. Speech onset pauses pending work. Partial transcripts are visible and cannot approve. Final text follows the same path as typed input.
- Compare one local model through Ollama and one opt-in hosted Decisions provider on the same typed intents. Start with Jev, then compare OpenAI. The hosted provider sees only the disclosed context. Store personal credentials in Keychain. Keep work credentials and private traces out of the project.
- Add a compact floating command strip. Give target, destination and Stop priority. Log elapsed time, provider, cancellations, retries and billed usage. Show unknown costs explicitly. No raw microphone or screen logs by default.
- Gate: both providers complete the same positive and ambiguous cases. Report measured failures, including missing or malformed output. No automatic escalation to a paid provider.

### M3 · Demonstrate and publish

- Add a bounded multi-ticket action with a complete preview. Include a reorder, a user correction and a post-dispatch change. Verify every affected record and distinguish partial completion.
- Replay fixed delays before response, before dispatch, during write and after commit. Compare unchanged and changed states with identical starting data. Include positive controls to catch a runner that simply refuses every request.
- Report p50 and p95 for input to preview, stop to invalidation, and dispatch to verified result. Report user review time separately. Initial targets are under 50 ms p95 to invalidate and under 400 ms median to preview on a named warm configuration. These are goals, not measurements.
- Record a 40-second demo: correct a move during a reorder, inspect the write history, verify an inverse, then reveal a real report in Finder. Publish actual timings and limitations alongside the commit and fixtures. No launch until another person can run a verified example from a clean checkout.
- Keep the repository private until the owner chooses publication and licensing. Public release requires a clean secrets review, installation instructions, a permission matrix and a reproducible benchmark.

### Later · Earn the larger vision

Let users save an approved sequence with variable inputs and stop on unverifiable drift. Measure repeat-task cost and time with the same correctness checks. Race providers on isolated snapshots, with no shared write authority. Only build a standalone Arena if users want to compare their own models.

## Scope and evidence

Prior Steerbench experiments motivated these tests but did not measure Reflex. They used synthetic controls and a 50 ms interruption, earlier than all observed responses in the matched sample. The next experiment must vary timing. A successful test on the packaged board cannot certify another application's behavior.
