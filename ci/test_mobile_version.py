from pathlib import Path
import tempfile
import unittest

from mobile_version import bump, read_config


class MobileVersionTests(unittest.TestCase):
    def test_only_changed_platforms_advance_then_both_share_one_number(self):
        with tempfile.TemporaryDirectory() as work:
            config = Path(work) / "mobile-version.xcconfig"
            config.write_text("MARKETING_VERSION = 0.3\nANDROID_BUILD = 2\nIOS_BUILD = 7\n")
            for platforms, android, ios in [
                (["android"], "8", "7"),
                (["ios"], "8", "9"),
                (["android", "ios"], "10", "10"),
            ]:
                bump(platforms, config)
                self.assertEqual(read_config(config), {
                    "MARKETING_VERSION": "0.3", "ANDROID_BUILD": android, "IOS_BUILD": ios
                })

    def test_invalid_or_exhausted_number_cannot_be_allocated(self):
        with tempfile.TemporaryDirectory() as work:
            config = Path(work) / "mobile-version.xcconfig"
            for value in ("0", "7.0", "2100000000"):
                original = f"MARKETING_VERSION = 0.3\nANDROID_BUILD = {value}\nIOS_BUILD = 7\n"
                config.write_text(original)
                with self.assertRaises(ValueError):
                    bump(["ios"], config)
                self.assertEqual(config.read_text(), original)
