"""Exercise the real Freefall wire protocol using generated pixels and synthetic acknowledgments."""
import asyncio
import io
import json
import statistics
import sys
import time
from pathlib import Path

from PIL import Image
from freefall.server.session import HEADER
from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed


async def exercise(vendor, endpoint):
    child = await asyncio.create_subprocess_exec(
        sys.executable, "-I", str(Path(__file__).with_name("session.py")), vendor + ":fixture",
        env={"FREEFALL_" + vendor.upper() + "_BASE_URL": endpoint},
        stdout=asyncio.subprocess.PIPE)
    try:
        address = (await child.stdout.readline()).decode().strip()
        base = "ws://127.0.0.1:" + address
        async with connect(base + "invalid", proxy=None) as denied:
            try:
                await denied.recv()
            except ConnectionClosed as error:
                assert error.rcvd.code == 1008
            else:
                raise AssertionError("Invalid session admitted")
        async with connect(base, proxy=None) as ws:
            async def send(kind, **data):
                await ws.send(json.dumps(dict(type=kind, data=data)))

            async def wait(kind, **matches):
                async with asyncio.timeout(5):
                    while True:
                        event = json.loads(await ws.recv())
                        data = event["data"]
                        if event["type"] == kind and matches.items() <= data.items():
                            return data
                        assert event["type"] not in ("computer.commands", "error"), event

            jpeg = io.BytesIO()
            Image.new("RGB", (640, 480), "white").save(jpeg, "JPEG")
            await send("session.create", mode="dry-run", modes=["dry-run"],
                       capture="app", target_app="org.example.fixture")
            await wait("session.created")
            times = []
            for seq, prompt in enumerate(["Locate the synthetic dot"] + [
                    "scroll down", "next tab", "zoom in", "previous tab", "zoom out", "scroll up"] * 3, 1):
                await ws.send(HEADER.pack(1, seq / 10, seq) + jpeg.getvalue())
                await send("media.frame.meta", seq=seq, display=1)
                start = time.monotonic()
                await send("input.text.append", text=prompt)
                task = await wait("task.updated", state="active", title=prompt)
                commands = (await wait("computer.commands"))["cmds"]
                assert commands and all(c["seq"] == seq for c in commands), commands
                if seq == 1:
                    assert commands[0]["line"].startswith("click "), commands
                    await send("computer.input.nack", scope="user-input", cmd_ids=[])
                    await wait("task.updated", state="stopped")
                    continue
                times.append((time.monotonic() - start) * 1000)
                expected = "scroll " if prompt.startswith("scroll") else "press "
                assert commands[0]["line"].startswith(expected), commands
                await send("computer.command.results", results=[
                    dict(cmd_id=c["cmd_id"], at=seq, ok=True, error="") for c in commands])
                done = await wait("task.updated", state="done", task_id=task["task_id"])
                assert done["origin"] == "user"
            print(f"{vendor}: {len(times)} instant proposals, median {statistics.median(times):.2f} ms, "
                  f"max {max(times):.2f} ms. Synthetic frames, no desktop execution.")
        assert await asyncio.wait_for(child.wait(), 4) == 0
    finally:
        if child.returncode is None:
            child.terminate()
            await child.wait()


async def main():
    requests = []

    async def planner(reader, writer):
        try:
            headers = (await reader.readuntil(b"\r\n\r\n")).decode().lower()
            size = int(headers.split("content-length: ")[1].split("\r")[0])
            data = json.loads(await reader.readexactly(size))
            assert data["model"] == "fixture" and "data:image/jpeg" in json.dumps(data)
            requests.append(data["model"])
            event = {"choices": [{"delta": {"content": 'click 200 180\ndone "found"\n'}}]}
            body = ("data: " + json.dumps(event) + "\n\ndata: [DONE]\n\n").encode()
            writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n"
                         b"Connection: close\r\n\r\n" + body)
            await writer.drain()
        finally:
            writer.close()

    async with await asyncio.start_server(planner, "127.0.0.1", 0) as server:
        endpoint = f"http://127.0.0.1:{server.sockets[0].getsockname()[1]}/v1"
        for vendor in ["ollama", "lmstudio", "vllm"]:
            requests.clear()
            await exercise(vendor, endpoint)
            assert len(requests) == 1, "Navigation unexpectedly called a planner"


if __name__ == "__main__":
    asyncio.run(asyncio.wait_for(main(), 30))
