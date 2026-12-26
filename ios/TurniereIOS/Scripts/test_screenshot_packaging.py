import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from PIL import Image
from capture_screenshots import (
    RUNTIME, RUNTIME_BUILD, SCENES, capture_metadata, matching_runtime,
    package_captures, package_device,
)


class RuntimeTests(unittest.TestCase):
    def test_selects_available_exact_build_despite_shared_identifier(self):
        desired = {
            "identifier": "com.apple.CoreSimulator.SimRuntime.iOS-" + RUNTIME.replace(".", "-"),
            "buildversion": RUNTIME_BUILD,
            "isAvailable": True,
            "bundlePath": "/verified.simruntime",
        }
        others = [
            dict(desired, buildversion="other", bundlePath="/other.simruntime"),
            dict(desired, isAvailable=False, bundlePath="/missing.simruntime"),
        ]
        self.assertIsNone(matching_runtime(others))
        self.assertEqual(matching_runtime([*others, desired]), desired["bundlePath"])


class PackagingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.attachments = []
        for scene in SCENES:
            filename = f"{scene}.png"
            Image.new("RGBA", (12, 26), (0, 100, 200, 255)).save(self.root / filename)
            self.attachments.append({"suggestedHumanReadableName": f"{scene}_0.png",
                                     "exportedFileName": filename,
                                     "isAssociatedWithFailure": False})

    def package(self):
        (self.root / "manifest.json").write_text(json.dumps([{"attachments": self.attachments}]))
        return package_device(self.root, self.root / "output", (12, 26))

    def prepare_devices(self):
        devices = {"phone": ("Phone", (12, 26)), "tablet": ("Tablet", (12, 26))}
        self.enterContext(patch("capture_screenshots.DEVICES", devices))
        self.enterContext(patch("capture_screenshots.run", side_effect=lambda *cmd:
                                "abc123" if "rev-parse" in cmd else ""))
        (self.root / "manifest.json").write_text(json.dumps([{"attachments": self.attachments}]))
        for family in devices:
            directory = self.root / family
            entries = package_device(self.root, directory, (12, 26))
            metadata = dict(capture_metadata("0.3"), device=family, images=entries)
            (directory / "manifest.json").write_text(json.dumps(metadata))

    def test_combines_only_expected_scenes_from_both_devices(self):
        self.prepare_devices()
        (self.root / "phone" / "extra.png").write_bytes(b"unrelated file")
        package_captures(self.root, self.root, "0.3")
        with zipfile.ZipFile(self.root / "turniere-app-store-0.3.zip") as archive:
            expected = {f"{family}/{scene}.png" for family in ("phone", "tablet")
                        for scene in SCENES.values()}
            self.assertEqual(set(archive.namelist()), expected | {"manifest.json"})
            manifest = json.loads(archive.read("manifest.json"))
            self.assertEqual(set(manifest["devices"]), {"phone", "tablet"})
            self.assertEqual(manifest["commit"], "abc123")

    def test_missing_device_fails_packaging(self):
        self.prepare_devices()
        (self.root / "tablet" / "manifest.json").unlink()
        with self.assertRaises(FileNotFoundError):
            package_captures(self.root, self.root, "0.3")

    def test_rejects_mixed_builds_or_incomplete_capture(self):
        self.prepare_devices()
        path = self.root / "tablet" / "manifest.json"
        data = json.loads(path.read_text())
        for key, value in [("commit", "old"), ("version", "0.2"), ("device", "phone"),
                           ("images", data["images"][:-1])]:
            with self.subTest(key=key):
                path.write_text(json.dumps({**data, key: value}))
                with self.assertRaises(ValueError):
                    package_captures(self.root, self.root, "0.3")

    def test_rejects_changed_device_screenshot(self):
        self.prepare_devices()
        (self.root / "tablet/de-DE/01-team.png").write_bytes(b"truncated")
        with self.assertRaisesRegex(ValueError, "checksum"):
            package_captures(self.root, self.root, "0.3")

    def test_localized_opaque_images(self):
        manifest = self.package()
        self.assertEqual(len(manifest), 4)
        for entry in manifest:
            with Image.open(self.root / "output" / entry["file"]) as image:
                self.assertEqual(image.mode, "RGB")
                self.assertEqual(image.size, (12, 26))
            self.assertEqual(len(entry["sha256"]), 64)

    def test_missing_scene_rejected(self):
        self.attachments.pop()
        with self.assertRaisesRegex(ValueError, "Missing screenshots"):
            self.package()

    def test_duplicate_scene_rejected(self):
        self.attachments.append(self.attachments[0])
        with self.assertRaisesRegex(ValueError, "Duplicate or failed"):
            self.package()

    def test_failed_capture_rejected(self):
        self.attachments[0]["isAssociatedWithFailure"] = True
        with self.assertRaisesRegex(ValueError, "Duplicate or failed"):
            self.package()

    def test_wrong_dimensions_rejected(self):
        Image.new("RGB", (13, 26)).save(self.root / self.attachments[0]["exportedFileName"])
        with self.assertRaisesRegex(ValueError, "expected"):
            self.package()


if __name__ == "__main__":
    unittest.main()
