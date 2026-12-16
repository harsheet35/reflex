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
    hosted = vendor not in {"ollama", "lmstudio", "vllm"}
    child = await asyncio.create_subprocess_exec(
        sys.executable, "-IB", str(Path(__file__).with_name("session.py")), vendor + ":fixture",
        *(["--share-once"] if hosted else []), stdin=asyncio.subprocess.PIPE,
        env={"FREEFALL_" + vendor.upper() + "_BASE_URL": endpoint},
        stdout=asyncio.subprocess.PIPE)
    try:
        if hosted:
            child.stdin.write(b"fixture-token")
        child.stdin.close()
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
                    if hosted:
                        await send("computer.command.results", results=[
                            dict(cmd_id=c["cmd_id"], at=seq, ok=True, error="") for c in commands])
                        if not any(c["line"].startswith("done ") for c in commands):
                            finish = (await wait("computer.commands"))["cmds"]
                            assert all(c["line"].startswith("done ") for c in finish)
                            await send("computer.command.results", results=[
                                dict(cmd_id=c["cmd_id"], at=seq, ok=True, error="") for c in finish])
                        done = await wait("task.updated", state="done", task_id=task["task_id"])
                        assert done["notes"][-1] == "reflex-usage [1,120,12]", done
                        print(vendor, "verified model, image, key and usage")
                        break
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
            if times:
                print(f"{vendor}: {len(times)} instant proposals, median {statistics.median(times):.2f} ms, "
                  f"max {max(times):.2f} ms. Synthetic frames, no desktop execution.")
        assert await asyncio.wait_for(child.wait(), 4) == 0
    finally:
        if child.returncode is None:
            child.terminate()
            await child.wait()


async def main():
    for flags, expected in [([], b"Consent required"), (["--share-once"], b"Missing provider key")]:
        child = await asyncio.create_subprocess_exec(
            sys.executable, "-IB", str(Path(__file__).with_name("session.py")), "openai:fixture", *flags,
            env={}, stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE)
        out, err = await child.communicate()
        assert child.returncode and not out and expected in err

    requests = []

    async def planner(reader, writer):
        try:
            headers = (await reader.readuntil(b"\r\n\r\n")).decode().lower()
            size = int(headers.split("content-length: ")[1].split("\r")[0])
            data = json.loads(await reader.readexactly(size))
            assert "image/jpeg" in json.dumps(data)
            if vendor not in {"ollama", "lmstudio", "vllm"}:
                assert "fixture-token" in headers
            assert data.get("model") == "fixture" or "/models/fixture:" in headers
            requests.append(vendor)
            usage = {"input_tokens": 120, "output_tokens": 12}
            text = 'click 200 180\ndone "found"\n'
            if vendor == "openai":
                events = [{"type": "response.output_text.delta", "delta": text},
                          {"type": "response.completed", "response": {"usage": usage}}]
            elif vendor == "anthropic":
                events = [{"type": "message_start", "message": {"usage": usage}},
                          {"type": "content_block_delta", "delta": {"type": "text_delta", "text": text}},
                          {"type": "message_delta", "usage": usage}, {"type": "message_stop"}]
            elif vendor == "gemini":
                events = [{"candidates": [{"content": {"parts": [{"text": text}]}}],
                           "usageMetadata": {"promptTokenCount": 120, "candidatesTokenCount": 12}}]
            else:
                events = [{"choices": [{"delta": {"content": text}}],
                           "usage": {"prompt_tokens": 120, "completion_tokens": 12}}]
            body = ("".join("data: " + json.dumps(e) + "\n\n" for e in events) + "data: [DONE]\n\n").encode()
            writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n"
                         b"Connection: close\r\n\r\n" + body)
            await writer.drain()
        finally:
            writer.close()

    async with await asyncio.start_server(planner, "127.0.0.1", 0) as server:
        endpoint = f"http://127.0.0.1:{server.sockets[0].getsockname()[1]}/v1"
        for vendor in ["ollama", "lmstudio", "vllm", "openai", "anthropic", "gemini", "deepseek", "openrouter", "vercel"]:
            requests.clear()
            await exercise(vendor, endpoint)
            assert len(requests) == 1, "Navigation unexpectedly called a planner"


if __name__ == "__main__":
    asyncio.run(asyncio.wait_for(main(), 30))
