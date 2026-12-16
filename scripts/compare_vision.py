"""Compare local first proposals on paired window captures, without posting input."""
import asyncio
import io
import json
from pathlib import Path
import re
import runpy
import sys

from PIL import Image

run = runpy.run_path(str(Path(__file__).with_name("compare_grounding.py")))["run"]


async def compare(cases):
    for index, case in enumerate(cases):
        with Image.open(case["path"]) as image:
            original = image.size
            if list(original) != case["size"]:
                raise ValueError("Capture geometry changed. Check target bounds.")
            image.thumbnail((1280, 1280))
            buf = io.BytesIO()
            image.convert("RGB").save(buf, "JPEG", quality=85)
            width, height = image.size
        systems = ["reflex", "calibrated"]
        if index % 2:
            systems.reverse()
        for system in systems:
            try:
                line, ms = await run(system, case["prompt"], buf.getvalue(), case["bundle"])
            except TimeoutError:
                line, ms = "timeout", None
            click = re.fullmatch(r"click (\d+) (\d+)(?: left)?", line)
            hit = False
            if click:
                x, y = map(int, click.groups())
                left, top, right, bottom = case["bounds"]
                hit = (left <= x * original[0] / width < right
                       and top <= y * original[1] / height < bottom)
            print(json.dumps(dict(system=system, prompt=case["prompt"], ms=ms, hit=hit,
                                  command=line if line.startswith("click ") else line.split(" ")[0])), flush=True)


if __name__ == "__main__":
    asyncio.run(compare(json.loads(Path(sys.argv[1]).read_text())))
