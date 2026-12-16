"""One ephemeral loopback connection. No MCP control socket or persistent logs."""
import asyncio
import json
import re
import secrets
import sys

from freefall import server
from freefall.config import Config
from freefall.server import Hub, listen, ws_logger


LOCAL = {"ollama", "lmstudio", "vllm"}
HOSTED = {"openai", "anthropic", "gemini", "openrouter", "deepseek", "vercel"}


class StudioConfig(Config):
    def api_key(self, vendor):
        return self.secret if vendor == self.provider.partition(":")[0] else None


class StudioSession(server.Session):
    """Attach counts to task receipts without saving the underlying telemetry."""

    def __init__(self, *args):
        super().__init__(*args)
        self.usage = [0, 0, 0]

    async def start(self, text, mode=None, provider=None, **kwargs):
        # "Open the second result" names a screen element, not an application.
        if provider is None and re.fullmatch(
            r"open (?:the )?(?:first|second|third|fourth|fifth|last|[0-9]+(?:st|nd|rd|th)?) "
            r"(?:[\w-]+ )*(?:row|result|link|item|entry|card|file)[.!]?", text.strip(), re.I
        ):
            provider = self.cfg.provider
        return await super().start(text, mode, provider, **kwargs)

    def brain(self, *args, **kwargs):
        brain = super().brain(*args, **kwargs)
        if kwargs.get("planning"):
            brain.telemetry = self
        return brain

    def event(self, kind, **fields):
        if kind != "turn_done" or self.usage is None:
            return
        counts = (fields.get("input_tokens"), fields.get("output_tokens"))
        if not all(isinstance(n, int) and n >= 0 for n in counts):
            self.usage = None
            return
        self.usage[0] += 1
        self.usage[1] += counts[0]
        self.usage[2] += counts[1]

    def describe(self, task):
        data = super().describe(task)
        receipt = json.dumps(self.usage, separators=(",", ":"))
        data["notes"] = [*(data.get("notes") or []), "reflex-usage " + receipt]
        return data


async def run(provider):
    vendor, _, model = provider.partition(":")
    if vendor not in LOCAL | HOSTED or not model:
        raise ValueError("Unsupported planner")
    config = StudioConfig(provider=provider, decider="local", stt="fake", log_sessions=False)
    config.secret = None
    if vendor in HOSTED:
        if sys.argv[2:] != ["--share-once"]:
            raise ValueError("Consent required")
        config.secret = sys.stdin.buffer.read(4097).decode().strip()
        if not config.secret or len(config.secret) > 4096:
            raise ValueError("Missing provider key")
    # Hub constructs Session directly. This isolated worker owns exactly one Hub.
    server.Session = StudioSession
    # Rana returns points on a 0–1000 grid even when the frame is smaller.
    if provider == "ollama:abliterant/qwen3.5-rana:9b":
        config.coordinate_space = "norm1000"
    hub = Hub(config)
    path = "/" + secrets.token_urlsafe(32)
    claimed = False
    finished = asyncio.Event()

    async def accept(ws):
        nonlocal claimed
        if claimed or ws.request.path != path:
            await ws.close(1008)
            return
        claimed = True
        ws.request.path = "/v1/session"
        try:
            await hub.websocket(ws)
        finally:
            finished.set()

    async with listen(accept, "127.0.0.1", 0, origins=[None], max_size=8 << 20,
                      logger=ws_logger(), close_timeout=1) as listener:
        print(str(listener.sockets[0].getsockname()[1]) + path, flush=True)
        try:
            await asyncio.wait_for(finished.wait(), timeout=15)
        except TimeoutError:
            if claimed:
                await finished.wait()


if __name__ == "__main__":
    asyncio.run(run(sys.argv[1]))
