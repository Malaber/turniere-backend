"""Validate Play constraints without an emulator."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from PIL import Image

import package


class PlayListingTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        for key, value in (("CAPTURES", self.root), ("SIZES", {"phone": (18, 32)})):
            option = patch.object(package, key, value)
            option.start()
            self.addCleanup(option.stop)
        self.path = self.root / "phone/en/01-team.png"
        for lang in ("en", "de"):
            folder = self.root / "phone" / lang
            folder.mkdir(parents=True)
            for i, scene in enumerate(package.SCENES):
                bg = "#0C1422" if scene.endswith("-dark") else "#F6F8FD"
                image = Image.new("RGBA", (18, 32), bg)
                image.paste("blue" if lang == "en" else "black", (0, 0, 18, 10 + i))
                image.save(folder / (scene + ".png"))
        for name, size in (("icon", (512, 512)), ("feature", (1024, 500))):
            Image.new("RGB", size).save(self.root / (name + ".png"))

    def test_listing(self):
        package.package()
        with zipfile.ZipFile(self.root / "turniere-play.zip") as archive:
            for file in ("manifest.json", "icon.png", "feature.png", "en-US.md", "de-DE.md",
                         "phone/de/04-matches-dark.png"):
                self.assertIn(file, archive.namelist())
        with Image.open(self.path) as screen:
            self.assertEqual(screen.mode, "RGB")

    def test_bad_capture(self):
        for size in ((18, 32), (18, 31)):
            Image.new("RGB", size).save(self.path)
            with self.assertRaises(ValueError):
                package.package()
        self.path.unlink()
        with self.assertRaises(FileNotFoundError):
            package.package()

    def test_dimmed_surface(self):
        image = Image.new("RGB", (18, 32), "#626365")
        image.paste("#F1F0F7", (1, 10, 17, 22))
        image.save(self.path)
        with self.assertRaisesRegex(ValueError, "obscured"):
            package.package()

    def test_duplicate(self):
        self.path.write_bytes((self.path.parent / "02-groups.png").read_bytes())
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            package.package()

    def test_short_descriptions_fit(self):
        for lang in ("en-US", "de-DE"):
            text = (package.ROOT / "play" / (lang + ".md")).read_text().split("\n\n")
            self.assertLessEqual(len(text[2]), 80)
            self.assertLessEqual(len("\n\n".join(text[4:-2])), 4000)
            self.assertLessEqual(len(text[-1]), 500)
