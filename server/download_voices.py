"""Скачивает русские голоса Piper в образ при сборке."""

import os
import sys
import urllib.request
from pathlib import Path

BASE = "https://huggingface.co/rhasspy/piper-voices/resolve/main/ru/ru_RU"
VOICES = os.getenv("PIPER_VOICES", "dmitri irina").split()
TARGET = Path(os.getenv("PIPER_VOICES_DIR", "/voices"))


def download(url: str, dest: Path) -> None:
    if dest.exists() and dest.stat().st_size > 0:
        print(f"skip {dest.name}")
        return
    print(f"download {url}")
    tmp = dest.with_suffix(dest.suffix + ".part")
    with urllib.request.urlopen(url, timeout=120) as response, tmp.open("wb") as out:
        out.write(response.read())
    tmp.replace(dest)


def main() -> int:
    TARGET.mkdir(parents=True, exist_ok=True)
    for voice in VOICES:
        name = f"ru_RU-{voice}-medium"
        for ext in (".onnx", ".onnx.json"):
            download(f"{BASE}/{voice}/medium/{name}{ext}", TARGET / f"{name}{ext}")
    print("voices:", ", ".join(p.name for p in sorted(TARGET.glob("*.onnx"))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
