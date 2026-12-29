"""Validate native Play screenshots before archiving them with the listing."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import zipfile

from PIL import Image, ImageStat

ROOT = Path(__file__).resolve().parents[1]
CAPTURES = ROOT / "captures"
SCENES = ("01-team", "02-groups", "03-playoffs", "04-matches-dark")
SIZES = {"phone": (1080, 1920), "tablet": (1440, 2560)}


def validate(path, size):
    with Image.open(path) as screen:
        if screen.format != "PNG" or screen.size != size:
            raise ValueError(f"{path} expected a {size} PNG, found {screen.size}")
        pixels = screen.convert("RGB")
        if max(ImageStat.Stat(pixels).stddev) < 5:
            raise ValueError(f"Blank screenshot {path}")
        # A system dialog dims the underlying app. Check the theme's unoccluded
        # surface color, which covers the top bar and gutters in every scene.
        surface = (12, 20, 34) if path.stem.endswith("-dark") else (246, 248, 253)
        palette = pixels.getcolors(maxcolors=65536) or []
        area = sum(count for count, color in palette if color == surface)
        if area < size[0] * size[1] * 0.05:
            raise ValueError(f"Dimmed, obscured or wrong-theme screenshot {path}")
        pixels.save(path)
    if path.stat().st_size > 8 * 1024 * 1024:
        raise ValueError(f"Oversize screenshot {path}")
    return hashlib.sha256(path.read_bytes()).hexdigest()


def package():
    files = {}
    for family, size in SIZES.items():
        for language in ("en", "de"):
            for name in SCENES:
                path = CAPTURES / family / language / f"{name}.png"
                digest = validate(path, size)
                if digest in files.values():
                    raise ValueError(f"Duplicate capture {path}")
                files[path.relative_to(CAPTURES).as_posix()] = digest
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    with zipfile.ZipFile(CAPTURES / "turniere-play.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for name, size in (("icon.png", (512, 512)), ("feature.png", (1024, 500))):
            with Image.open(CAPTURES / name) as image:
                if image.size != size or image.format != "PNG":
                    raise ValueError(f"Incorrect Play graphic {name}")
            archive.write(CAPTURES / name, name)
        for name in files:
            archive.write(CAPTURES / name, name)
        for path in sorted((ROOT / "play").glob("*.md")):
            archive.write(path, path.name)
        archive.writestr("manifest.json", json.dumps({
            "commit": revision, "head": os.environ.get("SOURCE_HEAD", revision), "screens": files,
        }, indent=2))
    print(f"Packaged {len(files)} verified native screenshots for {revision}")


if __name__ == "__main__":
    package()
