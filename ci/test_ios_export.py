import importlib.util
from pathlib import Path
import plistlib
import unittest

ROOT = Path(__file__).resolve().parents[1] / 'ios/TurniereIOS'
spec = importlib.util.spec_from_file_location('export_guard', ROOT / 'Scripts/validate_testflight_export.py')
guard = importlib.util.module_from_spec(spec)
spec.loader.exec_module(guard)


class ExportTests(unittest.TestCase):
    def setUp(self):
        self.info = {'CFBundleShortVersionString': '0.3', 'CFBundleVersion': '7',
                     'CFBundleIdentifier': 're.turnie', 'TurniereEnvironment': 'production',
                     'CFBundleIcons': {'CFBundlePrimaryIcon': {'CFBundleIconName': 'AppIcon'}}}
        self.options = plistlib.loads((ROOT / 'ExportOptions.TestFlight.plist').read_bytes())

    def test_external_testers_can_receive_the_single_build(self):
        guard.validate(self.info, self.options, "0.3", "7")

    def test_internal_only_export_rejected(self):
        with self.assertRaises(ValueError):
            guard.validate(self.info, {'testFlightInternalTestingOnly': True}, '0.3', '7')

    def test_rejects_old_beta_archive_or_unexpected_identity(self):
        for key, value in [('TurniereEnvironment', 'beta'), ('CFBundleIdentifier', 're.turnie.beta'),
                           ('CFBundleIcons', {'CFBundlePrimaryIcon': {'CFBundleIconName': 'AppIconBeta'}})]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                guard.validate({**self.info, key: value}, self.options, "0.3", "7")

    def test_refuses_wrong_platform_number_or_version(self):
        for version, build in [('0.3', '8'), ('0.4', '7')]:
            with self.subTest(version=version, build=build), self.assertRaisesRegex(ValueError, 'Archive version'):
                guard.validate(self.info, self.options, version, build)
