#!/usr/bin/env python3
"""Generates the placeholder app icon: the Fruit Basket basket mark (ink basket, seed-red seeds)
on Paper F4EFE3, 1024x1024, square corners (iOS applies the mask), no alpha channel.

The mark is taken from the lockup SVG inside design/fruit-basket-mobile.zip (its first <g>), so
the icon follows the brand file. Chrome headless renders it; Pillow drops the alpha channel.

    scripts/gen-app-icon.py            write App/Resources/Assets.xcassets/AppIcon.appiconset
    CHROME=/path/to/chrome scripts/gen-app-icon.py

To be reviewed at M5 (UI-SPEC).
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZIP = ROOT / "design" / "fruit-basket-mobile.zip"
MEMBER = "fruit-basket-mobile/standalone/assets/fruit-basket-lockup.svg"
OUT = ROOT / "App" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset"
SIZE = 1024
PAPER = "#F4EFE3"

CHROME_CANDIDATES = [
    os.environ.get("CHROME", ""),
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    shutil.which("google-chrome") or "",
    shutil.which("chromium") or "",
]


def mark_svg() -> str:
    lockup = zipfile.ZipFile(ZIP).read(MEMBER).decode("utf-8")
    # The first group is the basket mark; drop its transform and frame it on its own.
    m = re.search(r"<g[^>]*>(.*?)</g>", lockup, re.S)
    if not m:
        sys.exit("basket mark group not found in the lockup SVG")
    # Mark spans x 14..106 and y ~27..109 in its own units (plus stroke). Centre it in a
    # 160-unit square, so the mark fills ~61% of the icon.
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="-20 -12 160 160" width="{SIZE}" height="{SIZE}">'
        f'<rect x="-20" y="-12" width="160" height="160" fill="{PAPER}"/>{m.group(1)}</svg>'
    )


def main() -> int:
    chrome = next((c for c in CHROME_CANDIDATES if c and Path(c).exists()), None)
    if not chrome:
        sys.exit("Chrome not found; set CHROME=/path/to/chrome")
    try:
        from PIL import Image
    except ImportError:
        sys.exit("Pillow is needed: pip install pillow")

    with tempfile.TemporaryDirectory() as tmp:
        html = Path(tmp) / "icon.html"
        shot = Path(tmp) / "icon.png"
        html.write_text(
            f"<!doctype html><html><body style='margin:0;background:{PAPER}'>{mark_svg()}</body></html>",
            encoding="utf-8",
        )
        subprocess.run(
            [chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
             f"--window-size={SIZE},{SIZE}", f"--screenshot={shot}", html.as_uri()],
            check=True, capture_output=True,
        )
        image = Image.open(shot).convert("RGB")  # no alpha: App Store icons must be opaque
        if image.size != (SIZE, SIZE):
            image = image.crop((0, 0, SIZE, SIZE))

        OUT.mkdir(parents=True, exist_ok=True)
        image.save(OUT / "AppIcon-1024.png", optimize=True)

    contents = {
        "images": [{"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    }
    (OUT / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}/AppIcon-1024.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
