"""Offline checks for local vision previews, including the crop coordinate transform."""
import asyncio
import io
import runpy
from pathlib import Path
from types import SimpleNamespace

from freefall.types import Frame, Message
from PIL import Image

worker = runpy.run_path(str(Path(__file__).with_name("session.py")))


async def check():
    data = io.BytesIO()
    Image.new("RGB", (900, 1200), "white").save(data, "JPEG")
    frame = Frame(data.getvalue(), 900, 1200, 0)
    original = [Message("user", "original")]
    response = "click 400 600"

    async def provider(messages, *, images, max_tokens):
        if messages == original:
            assert images == [frame] and max_tokens == 800
            yield "original"
            return
        assert len(images) == 1 and max_tokens == 16
        assert max(images[0].width, images[0].height) <= 896
        yield response[:4]
        yield response[4:]

    brain = SimpleNamespace(provider=SimpleNamespace(stream=provider), cfg=SimpleNamespace(guide=False))
    stream = worker["compact_stream"](brain)

    async def first(text):
        brain.task = text
        lines = [line async for line in stream(original, images=[frame], max_tokens=800)]
        return lines[0].strip()

    assert await first("Click the top button") == "click 400 600"
    assert await first("Click the toolbar icon") == "click 400 200"
    brain.cfg.guide = True
    assert await first("Point to the toolbar icon") == 'point 400 200 "Target"'
    for response in ("NONE", "0 300", "400 1001", "400 500\npress cmd+q", "click 100 200 right"):
        assert await first("Select item") == 'say "No clear target."'
    for task in ("Click X then Y", "Click X and press Z", "What is on screen?", "Click X; type Y"):
        assert await first(task) == "original"
    print("Vision preview checks passed")


if __name__ == "__main__":
    asyncio.run(check())
