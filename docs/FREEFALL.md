# Agent requests and Freefall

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

M14 verified local MCP discovery and the Reflex review request. Live upstream actions, realtime audio and video, background execution, hosted providers, and end-to-end performance comparisons remain unverified. Native Reflex still lacks general pointer and keyboard automation, arbitrary multi-app planning, screen grounding and per-stage trace replay.
