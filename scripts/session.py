"""One ephemeral loopback connection. No MCP control socket or persistent logs."""
import asyncio
import secrets
import sys

from freefall.config import Config
from freefall.server import Hub, listen, ws_logger


async def run(provider):
    if not provider.startswith(("ollama:", "lmstudio:", "vllm:")):
        raise ValueError("Expected a local model")
    config = Config(provider=provider, decider="local", stt="fake", log_sessions=False)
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
                      logger=ws_logger(), close_timeout=1) as server:
        print(str(server.sockets[0].getsockname()[1]) + path, flush=True)
        try:
            await asyncio.wait_for(finished.wait(), timeout=15)
        except TimeoutError:
            if claimed:
                await finished.wait()


if __name__ == "__main__":
    asyncio.run(run(sys.argv[1]))
