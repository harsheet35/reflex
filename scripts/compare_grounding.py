"""Compare first proposals on the 840x680 Freefall fixture, without dispatching input."""

import asyncio
import io
import json
import os
import re
import sys
import time
from contextlib import asynccontextmanager, suppress

from freefall.config import Config
from freefall.server import Hub, listen
from freefall.server.session import HEADER
from PIL import Image
from websockets.asyncio.client import connect

spec = "ollama:abliterant/qwen3.5-rana:9b"
for key in ("FREEFALL_OLLAMA_BASE_URL", "OLLAMA_API_KEY", "OPENAI_API_KEY"):
    os.environ.pop(key, None)


@asynccontextmanager
async def endpoint(name):
    if name in ("freefall", "calibrated"):
        config = Config(provider=spec, decider="local", stt="fake")
        if name == "calibrated":
            config.coordinate_space = "norm1000"
        hub = Hub(config)
        async with listen(hub.websocket, "127.0.0.1", 0, origins=[None]) as srv:
            yield (
                "ws://127.0.0.1:" + str(srv.sockets[0].getsockname()[1]) + "/v1/session"
            )
    else:
        p = await asyncio.create_subprocess_exec(
            sys.executable,
            "-I",
            "scripts/session.py",
            spec,
            stdout=asyncio.subprocess.PIPE,
            env={"PATH": "/usr/bin:/bin"},
        )
        try:
            yield "ws://127.0.0.1:" + (await p.stdout.readline()).decode().strip()
        finally:
            if p.returncode is None:
                p.terminate()
            await p.wait()


async def run(name, prompt, jpeg, bundle="io.github.harsheet35.ReflexFixture"):
    async with endpoint(name) as url, connect(url, proxy=None) as ws:

        async def send(kind, **data):
            await ws.send(json.dumps({"type": kind, "data": data}))

        await send(
            "session.create",
            mode="dry-run",
            modes=["dry-run"],
            capture="app",
            target_app=bundle,
        )
        while json.loads(await ws.recv())["type"] != "session.created":
            pass

        async def frames():
            for seq in range(1, 180):
                await ws.send(HEADER.pack(1, seq / 4, seq) + jpeg)
                await send("media.frame.meta", seq=seq, display=1)
                await asyncio.sleep(0.25)

        task = asyncio.create_task(frames())
        try:
            await asyncio.sleep(0.1)
            t = time.monotonic()
            await send("input.text.append", text=prompt)
            async with asyncio.timeout(16):
                while True:
                    ev = json.loads(await ws.recv())
                    d = ev["data"]
                    kind = ev["type"]
                    if kind == "computer.commands":
                        return d["cmds"][0]["line"], round(
                            1000 * (time.monotonic() - t)
                        )
                    if kind == "error" or (
                        kind == "task.updated" and d["state"] in ["done", "stopped"]
                    ):
                        return str(d)[:250], round(1000 * (time.monotonic() - t))
        finally:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task


def score(index, line):
    # Visible control bounds measured on FixtureApp --render at 2x.
    if index >= 4:
        return (
            line
            == ("scroll 420 340 0 360", "press control+tab", "press cmd+=")[index - 4]
        )
    match = re.match(r"click (\d+) (\d+)(?: left)?$", line)
    if not match:
        return False
    x, y = map(int, match.groups())
    left, top, right, bottom = [
        (667, 115, 800, 165),
        (40, 316, 225, 344),
        (40, 256, 225, 284),
        (40, 376, 225, 404),
    ][index]
    return left <= x <= right and top <= y <= bottom


async def main():
    buf = io.BytesIO()
    with Image.open(
        ".build/fixture-dark.png" if "--dark" in sys.argv else ".build/fixture.png"
    ) as image:
        if image.size != (840, 680):
            raise ValueError("Expected the 2x fixture render")
        image.convert("RGB").save(buf, "JPEG", quality=93)
    for i, prompt in enumerate(
        [
            "Click the Search button next to the invoice field",
            "Click the second invoice result",
            "Select the first invoice result",
            "Open the third invoice result",
            "scroll down",
            "next tab",
            "zoom in",
        ]
    ):
        systems = ["reflex", "freefall"] if i % 2 == 0 else ["freefall", "reflex"]
        for name in ["calibrated"] if "--calibrated" in sys.argv else systems:
            try:
                line, ms = await run(name, prompt, buf.getvalue())
                print(
                    json.dumps(
                        {
                            "prompt": prompt,
                            "system": name,
                            "first": line,
                            "ms": ms,
                            "hit": score(i, line),
                        }
                    ),
                    flush=True,
                )
            except TimeoutError:
                print(
                    json.dumps(
                        {
                            "prompt": prompt,
                            "system": name,
                            "error": "timeout",
                            "hit": False,
                        }
                    ),
                    flush=True,
                )


if __name__ == "__main__":
    asyncio.run(main())
