"""Test Reflex and the pinned Freefall client against a disposable Mac window."""
import asyncio
import os
import plistlib
import subprocess
from pathlib import Path

from freefall.config import Config
from freefall.server import Hub, listen


def build_fixture():
    root = Path(".build/bench")
    app = root / "ReflexFixture.app"
    binary = app / "Contents/MacOS/FixtureApp"
    binary.parent.mkdir(parents=True, exist_ok=True)
    source = Path("ThirdParty/Freefall/app/Sources/FixtureApp/main.swift").read_text()
    # Keep the fixture visible on a full-screen Space without taking focus.
    source = source.replace("w.orderFront(nil)", "w.orderFrontRegardless()")
    source = source.replace("app.setActivationPolicy(.regular)", "app.setActivationPolicy(.accessory)")
    (root / "main.swift").write_text(source)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleName": "ReflexFixture",
        "CFBundleIdentifier": "io.github.harsheet35.ReflexFixture",
        "CFBundleExecutable": "FixtureApp",
        "CFBundlePackageType": "APPL",
    }))
    subprocess.run(["swiftc", root / "main.swift", "-o", binary], check=True)
    subprocess.run(["codesign", "--force", "--sign", "-", app], check=True)


async def main():
    os.chdir(Path(__file__).resolve().parent.parent)
    os.environ.pop("FREEFALL_OLLAMA_BASE_URL", None)
    os.environ.pop("OLLAMA_API_KEY", None)
    build_fixture()
    config = Config(provider="ollama:abliterant/qwen3.5-rana:9b", decider="local",
                    stt="fake", log_sessions=False)
    config.coordinate_space = "norm1000"
    async with listen(Hub(config).websocket, "127.0.0.1", 0, origins=[None]) as server:
        port = str(server.sockets[0].getsockname()[1])
        child = await asyncio.create_subprocess_exec(
            "swift", "test", "-j", "3", "--filter", "LiveControlTests",
            env=dict(os.environ, REFLEX_LIVE_CONTROL="1", REFLEX_FIXTURE_PORT=port))
        return await child.wait()


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
